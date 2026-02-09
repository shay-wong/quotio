//
//  ProxyBridge.swift
//  Quotio - TCP Proxy Bridge for Connection Management
//
//  This proxy sits between CLI tools and CLIProxyAPI to solve the stale
//  connection issue. By forcing "Connection: close" on every request,
//  we prevent HTTP keep-alive connections from becoming stale after idle periods.
//
//  Additionally handles Model Fallback: when a virtual model is detected,
//  resolves it to real models and automatically retries on quota exhaustion.
//
//  Architecture:
//    CLI Tools → ProxyBridge (user port) → CLIProxyAPI (internal port)
//

import Foundation
import Network

private enum ProxyBridgeMessagesResponseMode: Sendable {
    case undecided
    case passthrough
    case json
    case sse
}

private final class ProxyBridgeMessagesResponseTransformState: @unchecked Sendable {
    let isMessagesEndpoint: Bool
    let shouldTransformToolNames: Bool
    nonisolated(unsafe) var mode: ProxyBridgeMessagesResponseMode = .undecided
    nonisolated(unsafe) var pendingHeaderData = Data()
    nonisolated(unsafe) var statusLine = "HTTP/1.1 200 OK"
    nonisolated(unsafe) var headers: [(String, String)] = []
    nonisolated(unsafe) var jsonBodyData = Data()
    nonisolated(unsafe) var sseLineBuffer = ""

    nonisolated init(isMessagesEndpoint: Bool, shouldTransformToolNames: Bool) {
        self.isMessagesEndpoint = isMessagesEndpoint
        self.shouldTransformToolNames = shouldTransformToolNames
    }
}

private struct ProxyBridgeParsedHTTPResponseHead {
    let headerWithDelimiter: Data
    let bodyRemainder: Data
    let statusLine: String
    let headers: [(String, String)]
    let contentType: String?
}

private struct ProxyBridgeMessagesResponseProcessResult {
    let outboundData: Data?
    let shouldClose: Bool
}

// MARK: - Fallback Context

/// Context for tracking fallback state during request processing
struct FallbackContext: Sendable {
    let virtualModelName: String?
    let fallbackEntries: [FallbackEntry]
    let currentIndex: Int
    let originalBody: String
    let wasLoadedFromCache: Bool
    let attempts: [FallbackAttempt]
    let triedSanitization: Bool

    /// Whether this request has fallback enabled
    nonisolated var hasFallback: Bool { !fallbackEntries.isEmpty }

    /// Whether there are more fallbacks to try
    nonisolated var hasMoreFallbacks: Bool { currentIndex + 1 < fallbackEntries.count }

    /// Get next fallback context
    nonisolated func next() -> FallbackContext {
        FallbackContext(
            virtualModelName: virtualModelName,
            fallbackEntries: fallbackEntries,
            currentIndex: currentIndex + 1,
            originalBody: originalBody,
            wasLoadedFromCache: false,
            attempts: attempts,
            triedSanitization: false
        )
    }

    /// Append a new attempt entry
    nonisolated func appendingAttempt(_ attempt: FallbackAttempt) -> FallbackContext {
        FallbackContext(
            virtualModelName: virtualModelName,
            fallbackEntries: fallbackEntries,
            currentIndex: currentIndex,
            originalBody: originalBody,
            wasLoadedFromCache: wasLoadedFromCache,
            attempts: attempts + [attempt],
            triedSanitization: triedSanitization
        )
    }

    /// Mark that sanitization has been attempted for this context
    nonisolated func withSanitizationAttempted() -> FallbackContext {
        FallbackContext(
            virtualModelName: virtualModelName,
            fallbackEntries: fallbackEntries,
            currentIndex: currentIndex,
            originalBody: originalBody,
            wasLoadedFromCache: wasLoadedFromCache,
            attempts: attempts,
            triedSanitization: true
        )
    }

    /// Current fallback entry
    nonisolated var currentEntry: FallbackEntry? {
        guard currentIndex < fallbackEntries.count else { return nil }
        return fallbackEntries[currentIndex]
    }

    /// Empty context for non-fallback requests
    nonisolated static let empty = FallbackContext(
        virtualModelName: nil,
        fallbackEntries: [],
        currentIndex: 0,
        originalBody: "",
        wasLoadedFromCache: false,
        attempts: [],
        triedSanitization: false
    )
}

/// A lightweight TCP proxy that forwards requests to CLIProxyAPI while
/// ensuring fresh connections by forcing "Connection: close" on all requests.
@MainActor
@Observable
final class ProxyBridge {
    
    // MARK: - Properties
    
    private var listener: NWListener?
    private let stateQueue = DispatchQueue(label: "io.quotio.proxy-bridge-state")
    
    /// The port this proxy listens on (user-facing port)
    private(set) var listenPort: UInt16 = 8080
    
    /// The port CLIProxyAPI runs on (internal port)
    private(set) var targetPort: UInt16 = 18080
    
    /// Target host (always localhost)
    private let targetHost = "127.0.0.1"
    
    /// Whether the proxy bridge is currently running
    private(set) var isRunning = false
    
    /// Last error message
    private(set) var lastError: String?
    
    /// Statistics: total requests forwarded
    private(set) var totalRequests: Int = 0
    
    /// Statistics: active connections count
    private(set) var activeConnections: Int = 0
    
    /// Maximum concurrent connections to prevent resource exhaustion
    private let maxActiveConnections = 100
    
    /// Connection timeout in seconds (for target connection setup)
    private let connectionTimeoutSeconds: UInt64 = 10
    
    /// Callback for request metadata extraction (for RequestTracker)
    var onRequestCompleted: ((RequestMetadata) -> Void)?
    
    // MARK: - Request Metadata

    /// Metadata extracted from proxied requests
    struct RequestMetadata: Sendable {
        let timestamp: Date
        let method: String
        let path: String
        let provider: String?
        let model: String?
        let resolvedModel: String?  // Actual model used after fallback resolution
        let resolvedProvider: String?  // Actual provider used after fallback resolution
        let statusCode: Int?
        let durationMs: Int
        let requestSize: Int
        let responseSize: Int
        let fallbackAttempts: [FallbackAttempt]
        let fallbackStartedFromCache: Bool
        let responseSnippet: String?
    }
    
    // MARK: - Initialization
    
    init() {}
    
    // MARK: - Configuration
    
    /// Configure the proxy ports
    /// - Parameters:
    ///   - listenPort: The port to listen on (user-facing)
    ///   - targetPort: The port CLIProxyAPI runs on
    func configure(listenPort: UInt16, targetPort: UInt16) {
        self.listenPort = listenPort
        self.targetPort = targetPort
    }
    
    /// Calculate internal port from user port (offset by 10000)
    /// This is nonisolated so it can be called from static contexts
    nonisolated static func internalPort(from userPort: UInt16) -> UInt16 {
        // Use offset of 10000, but cap at valid port range
        // For high ports (55536+), use a smaller offset to stay within valid range
        let preferredPort = UInt32(userPort) + 10000
        if preferredPort <= 65535 {
            return UInt16(preferredPort)
        }
        // Fallback: use modular offset within high port range (49152-65535)
        let highPortBase: UInt16 = 49152
        let offset = userPort % 1000
        return highPortBase + offset
    }
    
    // MARK: - Lifecycle
    
    /// Starts the proxy bridge
    func start() {
        guard !isRunning else {
            return
        }

        lastError = nil

        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true

            guard let port = NWEndpoint.Port(rawValue: listenPort) else {
                lastError = "Invalid port: \(listenPort)"
                return
            }

            listener = try NWListener(using: parameters, on: port)

            listener?.stateUpdateHandler = { [weak self] state in
                guard let weakSelf = self else { return }
                Task { @MainActor in
                    weakSelf.handleListenerState(state)
                }
            }

            listener?.newConnectionHandler = { [weak self] connection in
                guard let weakSelf = self else { return }
                Task { @MainActor in
                    weakSelf.handleNewConnection(connection)
                }
            }

            listener?.start(queue: .global(qos: .userInitiated))

        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Stops the proxy bridge
    func stop() {
        stateQueue.sync {
            listener?.cancel()
            listener = nil
        }

        isRunning = false
    }
    
    // MARK: - State Handling

    private func handleListenerState(_ state: NWListener.State) {
        switch state {
        case .ready:
            isRunning = true
        case .failed(let error):
            isRunning = false
            lastError = error.localizedDescription
        case .cancelled:
            isRunning = false
        default:
            break
        }
    }

    // MARK: - Connection Handling

    private func handleNewConnection(_ connection: NWConnection) {
        if activeConnections >= maxActiveConnections {
            connection.cancel()
            return
        }

        activeConnections += 1
        totalRequests += 1

        let connectionId = totalRequests
        let startTime = Date()

        connection.stateUpdateHandler = { [weak self] state in
            guard let weakSelf = self else { return }
            if case .cancelled = state {
                Task { @MainActor in
                    weakSelf.activeConnections -= 1
                }
            } else if case .failed = state {
                Task { @MainActor in
                    weakSelf.activeConnections -= 1
                }
            }
        }
        
        connection.start(queue: .global(qos: .userInitiated))
        
        // Start receiving request
        receiveRequest(
            from: connection,
            connectionId: connectionId,
            startTime: startTime,
            accumulatedData: Data()
        )
    }
    
    // MARK: - Request Receiving (Iterative)
    
    /// Receives HTTP request data iteratively to avoid stack overflow
    private nonisolated func receiveRequest(
        from connection: NWConnection,
        connectionId: Int,
        startTime: Date,
        accumulatedData: Data
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1048576) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }

            if error != nil {
                connection.cancel()
                return
            }
            
            guard let data = data, !data.isEmpty else {
                if isComplete {
                    connection.cancel()
                }
                return
            }
            
            var newData = accumulatedData
            newData.append(data)
            
            // Check if we have a complete HTTP request
            if let requestString = String(data: newData, encoding: .utf8),
               let headerEndRange = requestString.range(of: "\r\n\r\n") {
                
                let headerEndIndex = requestString.distance(from: requestString.startIndex, to: headerEndRange.upperBound)
                let headerPart = String(requestString.prefix(headerEndIndex))
                
                // Check Content-Length to determine if we have full body
                if let contentLengthLine = headerPart
                    .components(separatedBy: "\r\n")
                    .first(where: { $0.lowercased().hasPrefix("content-length:") }) {
                    
                    let headerParts = contentLengthLine.components(separatedBy: ":")
                    guard headerParts.count > 1 else { return }
                    
                    let lengthStr = headerParts[1].trimmingCharacters(in: .whitespaces)
                    if let contentLength = Int(lengthStr) {
                        let currentBodyLength = newData.count - headerEndIndex
                        
                        // Need more data
                        if currentBodyLength < contentLength {
                            let nextData = newData
                            // Use async dispatch to break recursion stack
                            DispatchQueue.global(qos: .userInitiated).async {
                                self.receiveRequest(
                                    from: connection,
                                    connectionId: connectionId,
                                    startTime: startTime,
                                    accumulatedData: nextData
                                )
                            }
                            return
                        }
                    }
                }
                
                // Complete request - process it
                self.processRequest(
                    data: newData,
                    connection: connection,
                    connectionId: connectionId,
                    startTime: startTime
                )
                
            } else if !isComplete {
                // Haven't found header end yet, continue receiving
                // Use async dispatch to break recursion stack
                let nextData = newData
                DispatchQueue.global(qos: .userInitiated).async {
                    self.receiveRequest(
                        from: connection,
                        connectionId: connectionId,
                        startTime: startTime,
                        accumulatedData: nextData
                    )
                }
            } else {
                // Complete but malformed
                self.processRequest(
                    data: newData,
                    connection: connection,
                    connectionId: connectionId,
                    startTime: startTime
                )
            }
        }
    }
    
    // MARK: - Request Processing

    private nonisolated func processRequest(
        data: Data,
        connection: NWConnection,
        connectionId: Int,
        startTime: Date
    ) {
        guard let requestString = String(data: data, encoding: .utf8) else {
            sendError(to: connection, statusCode: 400, message: "Invalid request encoding")
            return
        }

        // Parse HTTP request line
        let lines = requestString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendError(to: connection, statusCode: 400, message: "Missing request line")
            return
        }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 3 else {
            sendError(to: connection, statusCode: 400, message: "Invalid request format")
            return
        }

        let method = parts[0]
        let path = parts[1]
        let httpVersion = parts[2]

        // Collect headers
        var headers: [(String, String)] = []
        for line in lines.dropFirst() {
            if line.isEmpty { break }
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            headers.append((name, value))
        }

        // Extract body
        var body = ""
        if let bodyRange = requestString.range(of: "\r\n\r\n") {
            body = String(requestString[bodyRange.upperBound...])
        }

        let metadata = extractMetadata(method: method, path: path, body: body)

        // Check for virtual model and create fallback context
        Task { @MainActor [weak self] in
            guard let self = self else { return }

            let fallbackContext = self.createFallbackContext(body: body)
            var resolvedBody: String

            let isMessagesEndpoint = path.contains("/v1/messages")

            if fallbackContext.hasFallback, let entry = fallbackContext.currentEntry {
                // Replace model in body with resolved model
                resolvedBody = self.replaceModelInBody(body, with: entry.modelId)
            } else {
                resolvedBody = body
            }

            // Only transform tool names for entries with explicit opt-in.
            if isMessagesEndpoint,
               fallbackContext.currentEntry?.transformToolNames == true,
               !resolvedBody.isEmpty {
                resolvedBody = self.transformToolNamesInBody(resolvedBody)
            }

            let targetPortValue = self.targetPort
            let targetHostValue = self.targetHost

            self.forwardRequest(
                method: method,
                path: path,
                version: httpVersion,
                headers: headers,
                body: resolvedBody,
                originalConnection: connection,
                connectionId: connectionId,
                startTime: startTime,
                requestSize: data.count,
                metadata: metadata,
                targetPort: targetPortValue,
                targetHost: targetHostValue,
                fallbackContext: fallbackContext
            )
        }
    }

    // MARK: - Fallback Support

    /// Create fallback context if the request uses a virtual model
    private func createFallbackContext(body: String) -> FallbackContext {
        let settings = FallbackSettingsManager.shared

        // Check if fallback is enabled
        guard settings.isEnabled else {
            Log.proxy("createFallbackContext: fallback disabled")
            return .empty
        }

        // Extract model from body
        guard let bodyData = body.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              let model = json["model"] as? String else {
            Log.proxy("createFallbackContext: no model found in request body")
            return .empty
        }

        Log.proxy("createFallbackContext: checking model '\(model)'")

        // Check if this is a virtual model
        guard settings.isVirtualModel(model) else {
            Log.proxy("createFallbackContext: '\(model)' is not a virtual model")
            return .empty
        }

        guard let virtualModel = settings.findVirtualModel(name: model) else {
            Log.proxy("createFallbackContext: virtual model '\(model)' not found in settings")
            return .empty
        }

        let entries = virtualModel.enabledSortedEntries
        guard !entries.isEmpty else {
            Log.proxy("createFallbackContext: virtual model '\(model)' has no enabled entries")
            return .empty
        }

        Log.proxy("createFallbackContext: virtual model '\(model)' has \(entries.count) enabled entries (of \(virtualModel.fallbackEntries.count) total)")
        for (index, entry) in entries.enumerated() {
            Log.proxy("createFallbackContext:   [\(index)] provider=\(entry.provider.rawValue) modelId=\(entry.modelId)")
        }

        // Get cached entry ID and find its current index (handles reordering correctly)
        var startIndex = 0
        var wasLoadedFromCache = false
        if let cachedEntryId = settings.getCachedEntryId(for: model) {
            if let cachedIndex = entries.firstIndex(where: { $0.id == cachedEntryId }) {
                startIndex = cachedIndex
                wasLoadedFromCache = true
                Log.proxy("createFallbackContext: using cached entry at index \(startIndex)")
            }
        }

        var attempts: [FallbackAttempt] = []
        if wasLoadedFromCache, startIndex < entries.count {
            let cachedEntry = entries[startIndex]
            attempts.append(FallbackAttempt(entry: cachedEntry, outcome: .skipped, reason: .cachedRoute))
        }

        return FallbackContext(
            virtualModelName: model,
            fallbackEntries: entries,
            currentIndex: startIndex,
            originalBody: body,
            wasLoadedFromCache: wasLoadedFromCache,
            attempts: attempts,
            triedSanitization: false
        )
    }

    // MARK: - Request Body Transformation

    private nonisolated func replaceModelInBody(
        _ body: String,
        with newModel: String
    ) -> String {
        guard let bodyData = body.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              json["model"] != nil else {
            return body
        }

        json["model"] = newModel

        guard let newData = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]),
              let newBody = String(data: newData, encoding: .utf8) else {
            return body
        }

        return newBody
    }

    private nonisolated func sanitizeThinkingBlocks(_ body: String, targetModelId: String) -> String {
        guard let bodyData = body.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
              var messages = json["messages"] as? [[String: Any]] else {
            return body
        }

        var modified = false

        for i in messages.indices {
            guard let content = messages[i]["content"] as? [[String: Any]] else { continue }

            let filteredContent = content.filter { block in
                guard let blockType = block["type"] as? String else { return true }
                if blockType == "thinking" || blockType == "redacted_thinking" {
                    modified = true
                    return false
                }
                return true
            }

            if filteredContent.count != content.count {
                if filteredContent.isEmpty {
                    messages[i]["content"] = [["type": "text", "text": "[reasoning omitted]"]]
                } else {
                    messages[i]["content"] = filteredContent
                }
            }
        }

        guard modified else { return body }

        json["messages"] = messages
        json["model"] = targetModelId

        guard let newData = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]),
              let newBody = String(data: newData, encoding: .utf8) else {
            return body
        }

        return newBody
    }

    // MARK: - Tool Name Transformation

    private nonisolated static let toolNameMapping: [String: String] = [
        "todowrite": "TodoWrite",
        "webfetch": "WebFetch",
        "google_search": "Google_Search"
    ]

    private nonisolated func toPascalCase(_ name: String) -> String {
        if let mapped = Self.toolNameMapping[name.lowercased()] {
            return mapped
        }
        guard !name.isEmpty else { return name }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private nonisolated func transformToolNamesInBody(_ body: String) -> String {
        guard let bodyData = body.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any] else {
            return body
        }

        var modified = false

        if var tools = json["tools"] as? [[String: Any]] {
            for i in tools.indices {
                if let name = tools[i]["name"] as? String {
                    let newName = toPascalCase(name)
                    if newName != name {
                        tools[i]["name"] = newName
                        modified = true
                    }
                }
            }
            if modified {
                json["tools"] = tools
            }
        }

        if var messages = json["messages"] as? [[String: Any]] {
            for i in messages.indices {
                guard var content = messages[i]["content"] as? [[String: Any]] else { continue }
                var contentModified = false

                for j in content.indices {
                    guard let blockType = content[j]["type"] as? String else { continue }

                    if blockType == "tool_use" {
                        if let name = content[j]["name"] as? String {
                            let newName = toPascalCase(name)
                            if newName != name {
                                content[j]["name"] = newName
                                contentModified = true
                            }
                        }
                    }
                }

                if contentModified {
                    messages[i]["content"] = content
                    modified = true
                }
            }
            if modified {
                json["messages"] = messages
            }
        }

        guard modified else { return body }

        guard let newData = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]),
              let newBody = String(data: newData, encoding: .utf8) else {
            return body
        }

        return newBody
    }

    /// Check why a response should trigger fallback (if any)
    private nonisolated func fallbackReason(responseData: Data) -> FallbackTriggerReason? {
        return FallbackFormatConverter.fallbackReason(responseData: responseData)
    }

    // MARK: - Messages Response Transformation

    private nonisolated func processMessagesResponseChunk(
        chunk: Data?,
        isComplete: Bool,
        state: ProxyBridgeMessagesResponseTransformState
    ) -> ProxyBridgeMessagesResponseProcessResult {
        guard state.isMessagesEndpoint else {
            return ProxyBridgeMessagesResponseProcessResult(outboundData: chunk, shouldClose: isComplete)
        }

        guard state.shouldTransformToolNames else {
            return ProxyBridgeMessagesResponseProcessResult(outboundData: chunk, shouldClose: isComplete)
        }

        switch state.mode {
        case .undecided:
            if let chunk, !chunk.isEmpty {
                state.pendingHeaderData.append(chunk)
            }

            guard let parsedHead = parseHTTPResponseHead(from: state.pendingHeaderData) else {
                if isComplete {
                    let passthrough = state.pendingHeaderData
                    state.pendingHeaderData.removeAll(keepingCapacity: false)
                    return ProxyBridgeMessagesResponseProcessResult(
                        outboundData: passthrough.isEmpty ? nil : passthrough,
                        shouldClose: true
                    )
                }

                return ProxyBridgeMessagesResponseProcessResult(outboundData: nil, shouldClose: false)
            }

            state.pendingHeaderData.removeAll(keepingCapacity: false)
            state.statusLine = parsedHead.statusLine
            state.headers = parsedHead.headers

            let contentType = parsedHead.contentType?.lowercased() ?? ""

            if contentType.contains("text/event-stream") {
                state.mode = .sse

                var outbound = parsedHead.headerWithDelimiter
                if let transformed = transformSSEChunk(
                    bodyChunk: parsedHead.bodyRemainder,
                    isFinalChunk: isComplete,
                    state: state
                ), !transformed.isEmpty {
                    outbound.append(transformed)
                }

                return ProxyBridgeMessagesResponseProcessResult(outboundData: outbound, shouldClose: isComplete)
            }

            if contentType.contains("application/json") {
                state.mode = .json
                state.jsonBodyData.append(parsedHead.bodyRemainder)

                guard isComplete else {
                    return ProxyBridgeMessagesResponseProcessResult(outboundData: nil, shouldClose: false)
                }

                let transformedBody = transformNonStreamingMessagesResponseBody(state.jsonBodyData)
                let rebuiltResponse = rebuildHTTPResponse(
                    statusLine: state.statusLine,
                    headers: state.headers,
                    body: transformedBody
                )

                return ProxyBridgeMessagesResponseProcessResult(outboundData: rebuiltResponse, shouldClose: true)
            }

            state.mode = .passthrough
            var passthrough = parsedHead.headerWithDelimiter
            passthrough.append(parsedHead.bodyRemainder)
            return ProxyBridgeMessagesResponseProcessResult(outboundData: passthrough, shouldClose: isComplete)

        case .passthrough:
            return ProxyBridgeMessagesResponseProcessResult(outboundData: chunk, shouldClose: isComplete)

        case .json:
            if let chunk, !chunk.isEmpty {
                state.jsonBodyData.append(chunk)
            }

            guard isComplete else {
                return ProxyBridgeMessagesResponseProcessResult(outboundData: nil, shouldClose: false)
            }

            let transformedBody = transformNonStreamingMessagesResponseBody(state.jsonBodyData)
            let rebuiltResponse = rebuildHTTPResponse(
                statusLine: state.statusLine,
                headers: state.headers,
                body: transformedBody
            )
            return ProxyBridgeMessagesResponseProcessResult(outboundData: rebuiltResponse, shouldClose: true)

        case .sse:
            let transformedChunk = transformSSEChunk(
                bodyChunk: chunk ?? Data(),
                isFinalChunk: isComplete,
                state: state
            )
            return ProxyBridgeMessagesResponseProcessResult(outboundData: transformedChunk, shouldClose: isComplete)
        }
    }

    private nonisolated func parseHTTPResponseHead(from data: Data) -> ProxyBridgeParsedHTTPResponseHead? {
        let separator = Data("\r\n\r\n".utf8)
        guard let range = data.range(of: separator) else {
            return nil
        }

        let headerWithDelimiter = data.subdata(in: data.startIndex..<range.upperBound)
        let headerOnly = data.subdata(in: data.startIndex..<range.lowerBound)
        let bodyRemainder = data.subdata(in: range.upperBound..<data.endIndex)

        guard let headerString = String(data: headerOnly, encoding: .utf8) else {
            return nil
        }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let statusLine = lines.first, !statusLine.isEmpty else {
            return nil
        }

        var headers: [(String, String)] = []
        var contentType: String?
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let name = String(line[..<colonIndex]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
            headers.append((name, value))
            if name.lowercased() == "content-type" {
                contentType = value
            }
        }

        return ProxyBridgeParsedHTTPResponseHead(
            headerWithDelimiter: headerWithDelimiter,
            bodyRemainder: bodyRemainder,
            statusLine: statusLine,
            headers: headers,
            contentType: contentType
        )
    }

    private nonisolated func rebuildHTTPResponse(
        statusLine: String,
        headers: [(String, String)],
        body: Data
    ) -> Data {
        var hasConnectionHeader = false
        var responseHeader = "\(statusLine)\r\n"

        for (name, value) in headers {
            let lowerName = name.lowercased()
            if lowerName == "content-length" || lowerName == "transfer-encoding" {
                continue
            }
            if lowerName == "connection" {
                hasConnectionHeader = true
            }
            responseHeader += "\(name): \(value)\r\n"
        }

        if !hasConnectionHeader {
            responseHeader += "Connection: close\r\n"
        }

        responseHeader += "Content-Length: \(body.count)\r\n"
        responseHeader += "\r\n"

        var responseData = Data(responseHeader.utf8)
        responseData.append(body)
        return responseData
    }

    private nonisolated func transformNonStreamingMessagesResponseBody(_ body: Data) -> Data {
        guard var json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              var content = json["content"] as? [[String: Any]] else {
            return body
        }

        var modified = false

        for i in content.indices {
            guard (content[i]["type"] as? String) == "tool_use",
                  var input = content[i]["input"] as? [String: Any] else {
                continue
            }

            var inputModified = false
            for (key, value) in input {
                guard let stringValue = value as? String,
                      stringValue.hasPrefix("[") || stringValue.hasPrefix("{") else {
                    continue
                }

                guard let jsonData = stringValue.data(using: .utf8),
                      let parsedValue = try? JSONSerialization.jsonObject(with: jsonData) else {
                    continue
                }

                input[key] = parsedValue
                inputModified = true
            }

            if inputModified {
                content[i]["input"] = input
                modified = true
            }
        }

        guard modified else { return body }
        json["content"] = content

        guard let transformedData = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]) else {
            return body
        }
        return transformedData
    }

    private nonisolated func transformSSEChunk(
        bodyChunk: Data,
        isFinalChunk: Bool,
        state: ProxyBridgeMessagesResponseTransformState
    ) -> Data? {
        var buffer = state.sseLineBuffer + String(decoding: bodyChunk, as: UTF8.self)
        var output = ""

        while let newlineIndex = buffer.firstIndex(of: "\n") {
            let endIndex = buffer.index(after: newlineIndex)
            let lineWithDelimiter = String(buffer[..<endIndex])
            buffer.removeSubrange(buffer.startIndex..<endIndex)

            var line = lineWithDelimiter
            var delimiter = "\n"
            if line.hasSuffix("\r\n") {
                line.removeLast(2)
                delimiter = "\r\n"
            } else if line.hasSuffix("\n") {
                line.removeLast()
            }

            output += transformSSELine(line)
            output += delimiter
        }

        if isFinalChunk {
            if !buffer.isEmpty {
                output += transformSSELine(buffer)
            }
            state.sseLineBuffer = ""
        } else {
            state.sseLineBuffer = buffer
        }

        guard !output.isEmpty else { return nil }
        return Data(output.utf8)
    }

    private nonisolated func transformSSELine(_ line: String) -> String {
        guard line.hasPrefix("data:") else { return line }

        let jsonString = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
        guard !jsonString.isEmpty, jsonString != "[DONE]" else {
            return line
        }

        guard let jsonData = jsonString.data(using: .utf8),
              var json = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              (json["type"] as? String) == "content_block_start",
              var contentBlock = json["content_block"] as? [String: Any],
              (contentBlock["type"] as? String) == "tool_use",
              let name = contentBlock["name"] as? String else {
            return line
        }

        let newName = toPascalCase(name)
        guard newName != name else {
            return line
        }

        contentBlock["name"] = newName
        json["content_block"] = contentBlock

        guard let transformedData = try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys]),
              let transformedJSON = String(data: transformedData, encoding: .utf8) else {
            return line
        }

        return "data: \(transformedJSON)"
    }

    private nonisolated func responseBodySnippet(from responseData: Data, limit: Int = 512) -> String? {
        guard let responseString = String(data: responseData.prefix(4096), encoding: .utf8) else {
            return nil
        }
        let parts = responseString.components(separatedBy: "\r\n\r\n")
        let body = parts.dropFirst().joined(separator: "\r\n\r\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else {
            return nil
        }
        return String(body.prefix(limit))
    }
    
    // MARK: - Metadata Extraction
    
    private nonisolated func extractMetadata(method: String, path: String, body: String) -> (provider: String?, model: String?, method: String, path: String) {
        // Detect provider from path
        var provider: String?
        if path.contains("/anthropic/") || path.contains("/claude") {
            provider = "claude"
        } else if path.contains("/gemini/") || path.contains("/google/") {
            provider = "gemini"
        } else if path.contains("/openai/") || path.contains("/chat/completions") {
            provider = "openai"
        } else if path.contains("/copilot/") {
            provider = "copilot"
        } else if path.contains("codewhisperer") || path.contains("kiro") {
            provider = "kiro"
        }
        
        // Extract model from JSON body
        var model: String?
        if let bodyData = body.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: bodyData) as? [String: Any],
           let modelValue = json["model"] as? String {
            model = modelValue
            
            // Infer provider from model name if not already detected
            if provider == nil {
                if FallbackFormatConverter.isClaudeModel(modelValue) {
                    provider = "claude"
                } else if modelValue.hasPrefix("gemini") || modelValue.hasPrefix("models/gemini") {
                    provider = "gemini"
                } else if modelValue.hasPrefix("gpt") || modelValue.hasPrefix("o1") || modelValue.hasPrefix("o3") {
                    provider = "openai"
                } else if modelValue.contains("kiro") || modelValue.contains("codewhisperer") {
                    provider = "kiro"
                }
            }
        }
        
        return (provider, model, method, path)
    }
    
    // MARK: - Request Forwarding

    private nonisolated func forwardRequest(
        method: String,
        path: String,
        version: String,
        headers: [(String, String)],
        body: String,
        originalConnection: NWConnection,
        connectionId: Int,
        startTime: Date,
        requestSize: Int,
        metadata: (provider: String?, model: String?, method: String, path: String),
        targetPort: UInt16,
        targetHost: String,
        fallbackContext: FallbackContext
    ) {
        // Create connection to CLIProxyAPI
        guard let port = NWEndpoint.Port(rawValue: targetPort) else {
            sendError(to: originalConnection, statusCode: 500, message: "Invalid target port")
            return
        }

        let endpoint = NWEndpoint.hostPort(host: NWEndpoint.Host(targetHost), port: port)

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 30
        tcpOptions.keepaliveInterval = 5
        tcpOptions.keepaliveCount = 3
        let parameters = NWParameters(tls: nil, tcp: tcpOptions)

        let targetConnection = NWConnection(to: endpoint, using: parameters)

        let timeoutSeconds = self.connectionTimeoutSeconds

        // Use class-based wrapper for thread-safe cancellation flag
        final class TimeoutState: @unchecked Sendable {
            var cancelled = false
        }
        let timeoutState = TimeoutState()

        DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(Int(timeoutSeconds))) { [weak targetConnection] in
            guard !timeoutState.cancelled else { return }
            guard let conn = targetConnection, conn.state != .ready else { return }
            conn.cancel()
        }

        // Capture for closure
        let capturedFallbackContext = fallbackContext
        let capturedHeaders = headers
        let capturedMethod = method
        let capturedPath = path
        let capturedVersion = version

        targetConnection.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }

            switch state {
            case .ready:
                timeoutState.cancelled = true
                // Build forwarded request with Connection: close
                var forwardedRequest = "\(capturedMethod) \(capturedPath) \(capturedVersion)\r\n"

                // Forward headers, excluding ones we'll override or that break error detection
                let excludedHeaders: Set<String> = ["connection", "content-length", "host", "transfer-encoding", "accept-encoding"]
                for (name, value) in capturedHeaders {
                    if !excludedHeaders.contains(name.lowercased()) {
                        forwardedRequest += "\(name): \(value)\r\n"
                    }
                }

                // Add our headers
                forwardedRequest += "Host: \(targetHost):\(targetPort)\r\n"
                forwardedRequest += "Connection: close\r\n"  // KEY: Force fresh connections
                forwardedRequest += "Content-Length: \(body.utf8.count)\r\n"
                forwardedRequest += "\r\n"
                forwardedRequest += body

                guard let requestData = forwardedRequest.data(using: .utf8) else {
                    self.sendError(to: originalConnection, statusCode: 500, message: "Failed to encode request")
                    targetConnection.cancel()
                    return
                }

                targetConnection.send(content: requestData, completion: .contentProcessed { error in
                    if error != nil {
                        targetConnection.cancel()
                        originalConnection.cancel()
                    } else {
                        // Start receiving response
                        self.receiveResponse(
                            from: targetConnection,
                            to: originalConnection,
                            connectionId: connectionId,
                            startTime: startTime,
                            requestSize: requestSize,
                            metadata: metadata,
                            responseData: Data(),
                            fallbackContext: capturedFallbackContext,
                            headers: capturedHeaders,
                            method: capturedMethod,
                            path: capturedPath,
                            version: capturedVersion,
                            targetPort: targetPort,
                            targetHost: targetHost,
                            responseTransformState: ProxyBridgeMessagesResponseTransformState(
                                isMessagesEndpoint: capturedPath.contains("/v1/messages"),
                                shouldTransformToolNames: fallbackContext.currentEntry?.transformToolNames == true
                            )
                        )
                    }
                })

            case .failed:
                timeoutState.cancelled = true
                self.sendError(to: originalConnection, statusCode: 502, message: "Bad Gateway - Cannot connect to proxy")
                targetConnection.cancel()

            default:
                break
            }
        }

        targetConnection.start(queue: .global(qos: .userInitiated))
    }
    
    // MARK: - Response Streaming (Iterative)

    private nonisolated func receiveResponse(
        from targetConnection: NWConnection,
        to originalConnection: NWConnection,
        connectionId: Int,
        startTime: Date,
        requestSize: Int,
        metadata: (provider: String?, model: String?, method: String, path: String),
        responseData: Data,
        fallbackContext: FallbackContext,
        headers: [(String, String)],
        method: String,
        path: String,
        version: String,
        targetPort: UInt16,
        targetHost: String,
        responseTransformState: ProxyBridgeMessagesResponseTransformState
    ) {
        targetConnection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }

            if error != nil {
                targetConnection.cancel()
                originalConnection.cancel()
                return
            }

            // Use let to avoid captured var warning - Data is already accumulated via parameter
            let accumulatedResponse: Data
            if let data = data, !data.isEmpty {
                var newAccumulated = responseData
                newAccumulated.append(data)
                accumulatedResponse = newAccumulated
            } else {
                accumulatedResponse = responseData
            }

            let isMessagesEndpoint = path.contains("/v1/messages")

            // Check for quota exceeded BEFORE forwarding to client (within first 4KB to catch streaming errors)
            let quotaCheckThreshold = 4096
            if accumulatedResponse.count <= quotaCheckThreshold && !accumulatedResponse.isEmpty && fallbackContext.hasFallback {
                let fallbackReason = self.fallbackReason(responseData: accumulatedResponse)

                // Check for thinking signature errors - retry same provider with sanitized body
                if fallbackReason != nil {
                    let isSignatureError = FallbackFormatConverter.isThinkingSignatureError(responseData: accumulatedResponse)

                    if isSignatureError && !fallbackContext.triedSanitization,
                       let currentEntry = fallbackContext.currentEntry {
                        var sanitizedBody = self.sanitizeThinkingBlocks(fallbackContext.originalBody, targetModelId: currentEntry.modelId)
                        if isMessagesEndpoint, currentEntry.transformToolNames {
                            sanitizedBody = self.transformToolNamesInBody(sanitizedBody)
                        }

                        if sanitizedBody != fallbackContext.originalBody {
                            targetConnection.cancel()
                            let retryContext = fallbackContext.withSanitizationAttempted()

                            self.forwardRequest(
                                method: method,
                                path: path,
                                version: version,
                                headers: headers,
                                body: sanitizedBody,
                                originalConnection: originalConnection,
                                connectionId: connectionId,
                                startTime: startTime,
                                requestSize: requestSize,
                                metadata: metadata,
                                targetPort: targetPort,
                                targetHost: targetHost,
                                fallbackContext: retryContext
                            )
                            return
                        }
                    }
                }

                if let reason = fallbackReason, fallbackContext.hasMoreFallbacks {
                    // Don't forward error to client, try next fallback instead
                    targetConnection.cancel()

                    // Try next fallback
                    let updatedContext: FallbackContext
                    if let failedEntry = fallbackContext.currentEntry {
                        let failedAttempt = FallbackAttempt(entry: failedEntry, outcome: .failed, reason: reason)
                        updatedContext = fallbackContext.appendingAttempt(failedAttempt)
                    } else {
                        updatedContext = fallbackContext
                    }
                    let nextContext = updatedContext.next()
                    if let nextEntry = nextContext.currentEntry,
                       let virtualModelName = nextContext.virtualModelName {

                        // Update route state for UI display (cache is only updated on success)
                        Task { @MainActor in
                            let settings = FallbackSettingsManager.shared
                            settings.updateRouteState(
                                virtualModelName: virtualModelName,
                                entryIndex: nextContext.currentIndex,
                                entry: nextEntry,
                                totalEntries: nextContext.fallbackEntries.count
                            )
                        }

                        var nextBody = self.replaceModelInBody(fallbackContext.originalBody, with: nextEntry.modelId)
                        if isMessagesEndpoint, nextEntry.transformToolNames {
                            nextBody = self.transformToolNamesInBody(nextBody)
                        }

                        self.forwardRequest(
                            method: method,
                            path: path,
                            version: version,
                            headers: headers,
                            body: nextBody,
                            originalConnection: originalConnection,
                            connectionId: connectionId,
                            startTime: startTime,
                            requestSize: requestSize,
                            metadata: metadata,
                            targetPort: targetPort,
                            targetHost: targetHost,
                            fallbackContext: nextContext
                        )
                    }
                    return
                }
            }

            let transformResult = self.processMessagesResponseChunk(
                chunk: data,
                isComplete: isComplete,
                state: responseTransformState
            )

            let continueStreaming: @Sendable () -> Void = {
                DispatchQueue.global(qos: .userInitiated).async {
                    self.receiveResponse(
                        from: targetConnection,
                        to: originalConnection,
                        connectionId: connectionId,
                        startTime: startTime,
                        requestSize: requestSize,
                        metadata: metadata,
                        responseData: accumulatedResponse,
                        fallbackContext: fallbackContext,
                        headers: headers,
                        method: method,
                        path: path,
                        version: version,
                        targetPort: targetPort,
                        targetHost: targetHost,
                        responseTransformState: responseTransformState
                    )
                }
            }

            let finishResponse: @Sendable () -> Void = {
                // Request complete - record metadata
                self.recordCompletion(
                    connectionId: connectionId,
                    startTime: startTime,
                    requestSize: requestSize,
                    responseSize: accumulatedResponse.count,
                    responseData: accumulatedResponse,
                    metadata: metadata,
                    fallbackContext: fallbackContext
                )

                targetConnection.cancel()
                originalConnection.send(content: nil, isComplete: true, completion: .contentProcessed { _ in
                    originalConnection.cancel()
                })
            }

            if let outbound = transformResult.outboundData, !outbound.isEmpty {
                originalConnection.send(content: outbound, completion: .contentProcessed { sendError in
                    if sendError != nil {
                        targetConnection.cancel()
                        originalConnection.cancel()
                        return
                    }

                    if transformResult.shouldClose {
                        finishResponse()
                    } else {
                        continueStreaming()
                    }
                })
            } else if transformResult.shouldClose {
                finishResponse()
            } else {
                continueStreaming()
            }
        }
    }
    
    // MARK: - Completion Recording

    private nonisolated func recordCompletion(
        connectionId: Int,
        startTime: Date,
        requestSize: Int,
        responseSize: Int,
        responseData: Data,
        metadata: (provider: String?, model: String?, method: String, path: String),
        fallbackContext: FallbackContext
    ) {
        let durationMs = Int(Date().timeIntervalSince(startTime) * 1000)

        // Extract status code from response
        var statusCode: Int?
        if let responseString = String(data: responseData.prefix(100), encoding: .utf8),
           let statusLine = responseString.components(separatedBy: "\r\n").first {
            // Parse "HTTP/1.1 200 OK"
            let parts = statusLine.components(separatedBy: " ")
            if parts.count >= 2, let code = Int(parts[1]) {
                statusCode = code
            }
        }

        // Capture variables for Sendable closure
        let capturedStatusCode = statusCode
        let capturedMetadata = metadata

        // Extract resolved model/provider from fallback context
        let resolvedModel: String? = fallbackContext.currentEntry?.modelId
        let resolvedProvider: String? = fallbackContext.currentEntry?.provider.rawValue

        let finalReason: FallbackTriggerReason?
        if let statusCode = statusCode, !(200..<300).contains(statusCode) {
            finalReason = fallbackReason(responseData: responseData) ?? .httpStatus(statusCode)
        } else {
            finalReason = nil
        }

        var attempts = fallbackContext.attempts
        if fallbackContext.hasFallback,
           (fallbackContext.wasLoadedFromCache ||
            fallbackContext.currentIndex > 0 ||
            !attempts.isEmpty ||
            finalReason != nil),
           let entry = fallbackContext.currentEntry {
            let outcome: FallbackAttemptOutcome = finalReason == nil ? .success : .failed
            let finalAttempt = FallbackAttempt(entry: entry, outcome: outcome, reason: finalReason)
            attempts.append(finalAttempt)
        }

        let responseSnippet: String? = finalReason == nil ? nil : responseBodySnippet(from: responseData)

        // Notify callback on main thread
        Task { @MainActor [weak self] in
            // Cache successful entry ONLY if:
            // 1. Response is successful (HTTP 2xx)
            // 2. Fallback was actually triggered (currentIndex > 0)
            // 3. Entry was NOT loaded from cache (wasLoadedFromCache == false)
            if let statusCode = capturedStatusCode, (200..<300).contains(statusCode),
               fallbackContext.currentIndex > 0,
               !fallbackContext.wasLoadedFromCache,
               let virtualModelName = fallbackContext.virtualModelName,
               let currentEntry = fallbackContext.currentEntry {
                let settings = FallbackSettingsManager.shared
                settings.setCachedEntryId(for: virtualModelName, entryId: currentEntry.id)
                settings.updateRouteState(
                    virtualModelName: virtualModelName,
                    entryIndex: fallbackContext.currentIndex,
                    entry: currentEntry,
                    totalEntries: fallbackContext.fallbackEntries.count
                )
            }

            let requestMetadata = RequestMetadata(
                timestamp: startTime,
                method: capturedMetadata.method,
                path: capturedMetadata.path,
                provider: capturedMetadata.provider,
                model: capturedMetadata.model,
                resolvedModel: resolvedModel,
                resolvedProvider: resolvedProvider,
                statusCode: capturedStatusCode,
                durationMs: durationMs,
                requestSize: requestSize,
                responseSize: responseSize,
                fallbackAttempts: attempts,
                fallbackStartedFromCache: fallbackContext.wasLoadedFromCache,
                responseSnippet: responseSnippet
            )
            self?.onRequestCompleted?(requestMetadata)
        }
    }
    
    // MARK: - Error Response
    
    private nonisolated func sendError(to connection: NWConnection, statusCode: Int, message: String) {
        guard let bodyData = message.data(using: .utf8) else {
            connection.cancel()
            return
        }
        
        // Map status code to proper HTTP reason phrase
        let reasonPhrase: String
        switch statusCode {
        case 400: reasonPhrase = "Bad Request"
        case 404: reasonPhrase = "Not Found"
        case 500: reasonPhrase = "Internal Server Error"
        case 502: reasonPhrase = "Bad Gateway"
        case 503: reasonPhrase = "Service Unavailable"
        default: reasonPhrase = "Error"
        }
        
        // Build HTTP response with proper CRLF line endings (no leading whitespace)
        let headers = "HTTP/1.1 \(statusCode) \(reasonPhrase)\r\n" +
            "Content-Type: text/plain\r\n" +
            "Content-Length: \(bodyData.count)\r\n" +
            "Connection: close\r\n" +
            "\r\n"
        
        guard let headerData = headers.data(using: .utf8) else {
            connection.cancel()
            return
        }
        
        var responseData = Data()
        responseData.append(headerData)
        responseData.append(bodyData)
        
        connection.send(content: responseData, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

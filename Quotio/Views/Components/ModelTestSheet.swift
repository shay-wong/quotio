//
//  ModelTestSheet.swift
//  Quotio
//

import SwiftUI

struct ModelTestSheet: View {
    @Environment(\.dismiss) private var dismiss

    let providerName: String
    let baseURL: String
    let apiKey: String
    let providerType: CustomProviderType
    let models: [String]
    let headers: [CustomHeader]
    let apiClient: ManagementAPIClient?

    @State private var prompt = "2+2"
    @State private var customTestURL = ""
    @State private var temperature = ""
    @State private var maxTokens = ""
    @State private var stream = false
    @State private var extraHeadersJSON = ""
    @State private var extraBodyJSON = ""
    @State private var isTesting = false
    @State private var results: [ModelTestResult] = []
    @State private var errorMessage: String?
    @State private var selectedDetail: ModelTestResult?
    @State private var showAdvanced = false
    @State private var selectedModels: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            headerView

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    promptSection
                    advancedSection
                    resultsSection
                }
                .padding(20)
            }

            Divider()

            footerView
        }
        .frame(width: 720, height: 700)
        .alert("customProviders.modelTest.errorTitle".localized(), isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("action.ok".localized(), role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
        .sheet(item: $selectedDetail) { detail in
            ModelTestDetailSheet(detail: detail)
        }
        .onAppear {
            if results.isEmpty {
                results = models.map { ModelTestResult.pending(model: $0) }
            }
            if selectedModels.isEmpty {
                selectedModels = Set(models)
            }
            if customTestURL.isEmpty {
                customTestURL = computeDefaultTestURL()
            }
        }
        .onChange(of: models) { _, newValue in
            if results.map(\.model) != newValue {
                results = newValue.map { ModelTestResult.pending(model: $0) }
            }
            selectedModels = Set(newValue)
        }
    }

    private var headerView: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("customProviders.modelTest.title".localized())
                    .font(.headline)
                Text(providerName.isEmpty ? "customProviders.modelTest.unnamed".localized() : providerName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(20)
    }

    private var promptSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("customProviders.modelTest.prompt".localized())
                .font(.subheadline)
                .foregroundStyle(.secondary)

            TextEditor(text: $prompt)
                .font(.body)
                .frame(minHeight: 80)
                .padding(8)
                .background(Color(.controlBackgroundColor))
                .cornerRadius(8)
        }
    }

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showAdvanced.toggle()
                }
            } label: {
                HStack {
                    Text("customProviders.modelTest.advanced".localized())
                    Spacer()
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(showAdvanced ? 90 : 0))
                        .foregroundStyle(.secondary)
                }
                .padding(16)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            
            if showAdvanced {
                VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("customProviders.modelTest.testURL".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        TextField("customProviders.modelTest.testURLHint".localized(), text: $customTestURL)
                            .textFieldStyle(.roundedBorder)
                        
                        Picker("", selection: Binding(
                            get: { detectEndpointType(customTestURL) },
                            set: { applyEndpointType($0) }
                        )) {
                            ForEach(TestEndpointType.allCases, id: \.self) { type in
                                Text(type.label).tag(type)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 160)
                    }
                }

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("customProviders.modelTest.temperature".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("customProviders.modelTest.temperatureHint".localized(), text: $temperature)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 120)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("customProviders.modelTest.maxTokens".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("customProviders.modelTest.maxTokensHint".localized(), text: $maxTokens)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 120)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("customProviders.modelTest.stream".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Toggle("", isOn: $stream)
                            .toggleStyle(.switch)
                            .labelsHidden()
                    }

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("customProviders.modelTest.customHeaders".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $extraHeadersJSON)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 80)
                        .padding(8)
                        .background(Color(.controlBackgroundColor))
                        .cornerRadius(8)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("customProviders.modelTest.customBody".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $extraBodyJSON)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 120)
                        .padding(8)
                        .background(Color(.controlBackgroundColor))
                        .cornerRadius(8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
    }
    .font(.subheadline)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("customProviders.modelTest.results".localized())
                .font(.headline)

            if results.isEmpty {
                Text("customProviders.modelTest.noResults".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    headerRow
                    Divider()
                    ForEach(results) { result in
                        resultRow(result)
                        Divider()
                    }
                }
                .background(Color(.windowBackgroundColor))
                .cornerRadius(8)
            }
        }
    }

    private var selectAllState: ModelSelectionState {
        if selectedModels.isEmpty { return .none }
        if selectedModels.count == models.count { return .all }
        return .partial
    }

    private func toggleSelectAll() {
        switch selectAllState {
        case .all:
            selectedModels.removeAll()
        case .none, .partial:
            selectedModels = Set(models)
        }
    }

    private func selectionBinding(for model: String) -> Binding<Bool> {
        Binding(
            get: { selectedModels.contains(model) },
            set: { isSelected in
                if isSelected {
                    selectedModels.insert(model)
                } else {
                    selectedModels.remove(model)
                }
            }
        )
    }

    private var headerRow: some View {
        HStack {
            Button {
                toggleSelectAll()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: selectAllState.iconName)
                    Text("customProviders.modelTest.selectAll".localized())
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
                .padding(.trailing, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)

            Spacer()
            
            Text("customProviders.modelTest.modelId".localized())
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("customProviders.modelTest.status".localized())
                .frame(width: 100, alignment: .leading)
            Text("customProviders.modelTest.total".localized())
                .frame(width: 100, alignment: .trailing)
            Text("customProviders.modelTest.actions".localized())
                .frame(width: 80, alignment: .trailing)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.controlBackgroundColor))
    }

    private func resultRow(_ result: ModelTestResult) -> some View {
        HStack {
            Toggle("", isOn: selectionBinding(for: result.model))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .frame(width: 24, alignment: .leading)

            Text(result.model)
                .frame(maxWidth: .infinity, alignment: .leading)
                .font(.system(.caption, design: .monospaced))

            Text(result.statusLabel)
                .foregroundStyle(result.statusColor)
                .frame(width: 100, alignment: .leading)

            Text(result.latencyMs == nil ? "-" : "\(result.latencyMs ?? 0)ms")
                .frame(width: 100, alignment: .trailing)
                .font(.system(.caption, design: .monospaced))

            if result.hasDetails {
                Button("customProviders.modelTest.requestDetails".localized()) {
                    selectedDetail = result
                }
                .buttonStyle(.borderless)
                .frame(width: 80, alignment: .trailing)
            } else {
                Text("-")
                    .frame(width: 80, alignment: .trailing)
                    .foregroundStyle(.secondary)
            }
        }
        .font(.caption)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var footerView: some View {
        HStack {
            Button("action.close".localized()) {
                dismiss()
            }
            .keyboardShortcut(.escape)

            Spacer()

            Button {
                startTests()
            } label: {
                if isTesting {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("customProviders.modelTest.start".localized())
                }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(.borderedProminent)
            .disabled(isTesting || models.isEmpty || apiKey.isEmpty || baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(20)
    }

    private func computeDefaultTestURL() -> String {
        let testModel = models.first ?? ""
        let modelLowercased = testModel.lowercased()
        let isClaudeModel = modelLowercased.contains("claude") || modelLowercased.contains("anthropic")
        
        var sanitized = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitized.hasSuffix("/") {
            sanitized = String(sanitized.dropLast())
        }
        
        // Check if baseURL already ends with /v1
        let hasV1Suffix = sanitized.hasSuffix("/v1")
        
        if providerType == .claudeCompatibility || isClaudeModel {
            return hasV1Suffix ? sanitized + "/messages" : sanitized + "/v1/messages"
        } else {
            return hasV1Suffix ? sanitized + "/chat/completions" : sanitized + "/v1/chat/completions"
        }
    }
    
    private func detectEndpointType(_ url: String) -> TestEndpointType {
        let lowercased = url.lowercased()
        if lowercased.contains("/messages") {
            return .messages
        }
        return .chatCompletions
    }
    
    private func applyEndpointType(_ type: TestEndpointType) {
        var sanitized = customTestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        
        for endpoint in TestEndpointType.allCases {
            if let range = sanitized.range(of: endpoint.rawValue, options: .caseInsensitive) {
                sanitized.removeSubrange(range)
                break
            }
        }
        
        if sanitized.hasSuffix("/") {
            sanitized = String(sanitized.dropLast())
        }
        
        customTestURL = sanitized + type.rawValue
    }

    private func startTests() {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else {
            errorMessage = "customProviders.modelTest.errorPrompt".localized()
            return
        }

        if selectedModels.isEmpty {
            errorMessage = "customProviders.modelTest.errorNoSelection".localized()
            return
        }

        let parsedTemperature: Double?
        if temperature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parsedTemperature = nil
        } else if let value = Double(temperature) {
            parsedTemperature = value
        } else {
            errorMessage = "customProviders.modelTest.errorTemperature".localized()
            return
        }

        let parsedMaxTokens: Int?
        if maxTokens.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parsedMaxTokens = nil
        } else if let value = Int(maxTokens) {
            parsedMaxTokens = value
        } else {
            errorMessage = "customProviders.modelTest.errorMaxTokens".localized()
            return
        }

        let extraHeaders: [String: String]
        if extraHeadersJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            extraHeaders = [:]
        } else if let parsed = parseStringMap(extraHeadersJSON) {
            extraHeaders = parsed
        } else {
            errorMessage = "customProviders.modelTest.errorHeaders".localized()
            return
        }

        let extraBody: [String: Any]
        if extraBodyJSON.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            extraBody = [:]
        } else if let parsed = parseAnyMap(extraBodyJSON) {
            extraBody = parsed
        } else {
            errorMessage = "customProviders.modelTest.errorBody".localized()
            return
        }

        isTesting = true
        results = results.map {
            selectedModels.contains($0.model)
                ? ModelTestResult.pending(model: $0.model).loading()
                : $0
        }

        Task {
            let service = ModelTestService(apiClient: apiClient, providerType: providerType)

            let modelsToTest = models.filter { selectedModels.contains($0) }
            for (index, model) in modelsToTest.enumerated() {
                let result = await service.testModel(
                    baseURL: baseURL,
                    apiKey: apiKey,
                    model: model,
                    prompt: trimmedPrompt,
                    temperature: parsedTemperature,
                    maxTokens: parsedMaxTokens,
                    stream: stream,
                    baseHeaders: headers,
                    extraHeaders: extraHeaders,
                    bodyOverrides: extraBody,
                    customTestURL: customTestURL
                )

                await MainActor.run {
                    results = results.map { existing in
                        existing.model == model ? result : existing
                    }
                }

                if index < modelsToTest.count - 1 {
                    try? await Task.sleep(for: .seconds(2))
                }
            }

            await MainActor.run { isTesting = false }
        }
    }

    private func parseStringMap(_ text: String) -> [String: String]? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var result: [String: String] = [:]
        for (key, value) in json {
            if let stringValue = value as? String {
                result[key] = stringValue
            }
        }
        return result
    }

    private func parseAnyMap(_ text: String) -> [String: Any]? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json
    }
}

private struct ModelTestResult: Identifiable {
    let id = UUID()
    let model: String
    let status: ModelTestStatus
    let latencyMs: Int?
    let requestURL: String
    let requestHeaders: [String: String]
    let requestBody: [String: Any]
    let responseHeaders: [String: Any]?
    let responseBody: String?
    let errorKey: String?
    let errorMessage: String?

    var statusLabel: String {
        switch status {
        case .pending: return "customProviders.modelTest.pending".localized()
        case .loading: return "customProviders.modelTest.loading".localized()
        case .success: return "customProviders.modelTest.success".localized()
        case .error: return "customProviders.modelTest.error".localized()
        }
    }

    var statusColor: Color {
        switch status {
        case .pending: return .secondary
        case .loading: return .orange
        case .success: return .green
        case .error: return .red
        }
    }

    var hasDetails: Bool {
        !requestURL.isEmpty
    }

    var requestPayload: [String: Any] {
        [
            "url": requestURL,
            "headers": requestHeaders,
            "body": requestBody
        ]
    }

    var responsePayload: [String: Any] {
        [
            "headers": responseHeaders ?? [:],
            "body": responseBody ?? ""
        ]
    }

    static func pending(model: String) -> ModelTestResult {
        ModelTestResult(
            model: model,
            status: .pending,
            latencyMs: nil,
            requestURL: "",
            requestHeaders: [:],
            requestBody: [:],
            responseHeaders: nil,
            responseBody: nil,
            errorKey: nil,
            errorMessage: nil
        )
    }

    func loading() -> ModelTestResult {
        ModelTestResult(
            model: model,
            status: .loading,
            latencyMs: nil,
            requestURL: requestURL,
            requestHeaders: requestHeaders,
            requestBody: requestBody,
            responseHeaders: responseHeaders,
            responseBody: responseBody,
            errorKey: nil,
            errorMessage: nil
        )
    }
}

private enum ModelTestStatus {
    case pending
    case loading
    case success
    case error
}

private enum TestEndpointType: String, CaseIterable {
    case chatCompletions = "/v1/chat/completions"
    case messages = "/v1/messages"
    case responses = "/v1/responses"
    
    var label: String {
        switch self {
        case .chatCompletions: return "OpenAI Chat"
        case .messages: return "Anthropic Messages"
        case .responses: return "OpenAI Responses"
        }
    }
}

private enum ModelSelectionState {
    case all
    case none
    case partial

    var iconName: String {
        switch self {
        case .all: return "checkmark.square"
        case .none: return "square"
        case .partial: return "minus.square"
        }
    }
}

private struct ModelTestService {
    private let apiClient: ManagementAPIClient?
    private let providerType: CustomProviderType

    init(apiClient: ManagementAPIClient?, providerType: CustomProviderType) {
        self.apiClient = apiClient
        self.providerType = providerType
    }

    func testModel(
        baseURL: String,
        apiKey: String,
        model: String,
        prompt: String,
        temperature: Double?,
        maxTokens: Int?,
        stream: Bool,
        baseHeaders: [CustomHeader],
        extraHeaders: [String: String],
        bodyOverrides: [String: Any],
        customTestURL: String
    ) async -> ModelTestResult {
        Log.model("testModel: starting test for model '\(model)'")
        Log.model("testModel: baseURL=\(baseURL), apiKey=\(apiKey.prefix(8))..., providerType=\(providerType)")
        
        let start = Date()
        do {
            guard let target = buildRequestTarget(baseURL: baseURL, model: model, apiKey: apiKey, customURL: customTestURL) else {
                Log.error("testModel: FAILED - invalid URL for model '\(model)'")
                return ModelTestResult(
                    model: model,
                    status: .error,
                    latencyMs: 0,
                    requestURL: "",
                    requestHeaders: [:],
                    requestBody: [:],
                    responseHeaders: nil,
                    responseBody: nil,
                    errorKey: "customProviders.modelTest.errorInvalidURL",
                    errorMessage: nil
                )
            }

            Log.model("testModel: target URL=\(target.url.absoluteString), protocol=\(target.protocolType)")

            var headers: [String: String] = [
                "Content-Type": "application/json",
                "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"
            ]

            for header in baseHeaders {
                let key = header.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let value = header.value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty, !value.isEmpty else { continue }
                headers[key] = value
            }

            for (key, value) in extraHeaders {
                headers[key] = value
            }

            if target.protocolType == .anthropicMessages {
                if headers["x-api-key"] == nil, !apiKey.isEmpty {
                    headers["x-api-key"] = apiKey
                }
                if headers["anthropic-version"] == nil {
                    headers["anthropic-version"] = "2023-06-01"
                }
                Log.model("testModel: using Anthropic protocol (x-api-key + anthropic-version)")
            } else if !apiKey.isEmpty {
                headers["Authorization"] = "Bearer \(apiKey)"
                Log.model("testModel: using OpenAI protocol (Authorization: Bearer)")
            }

            if stream {
                headers["Accept"] = "text/event-stream"
            }

            var body: [String: Any] = buildBody(
                protocolType: target.protocolType,
                model: model,
                prompt: prompt,
                stream: stream,
                maxTokens: maxTokens
            )

            if let temperature {
                body["temperature"] = temperature
            }
            for (key, value) in bodyOverrides {
                body[key] = value
            }

            let requestURL = target.url.absoluteString
            let requestHeaders = headers
            let requestBody = body

            let bodyData = try JSONSerialization.data(withJSONObject: body)
            let responseText: String
            var responseHeaders: [String: Any]? = nil

            if let apiClient {
                Log.model("testModel: using ManagementAPIClient.apiCall()")
                let request = APICallRequest(
                    authIndex: nil,
                    method: "POST",
                    url: requestURL,
                    header: headers,
                    data: String(data: bodyData, encoding: .utf8)
                )
                let response = try await apiClient.apiCall(request)
                responseHeaders = mapResponseHeaders(response.header)
                Log.model("testModel: apiCall response statusCode=\(response.statusCode)")
                guard (200...299).contains(response.statusCode) else {
                    Log.error("testModel: FAILED - HTTP \(response.statusCode)")
                    return ModelTestResult(
                        model: model,
                        status: .error,
                        latencyMs: Int(Date().timeIntervalSince(start) * 1000),
                        requestURL: requestURL,
                        requestHeaders: requestHeaders,
                        requestBody: requestBody,
                        responseHeaders: responseHeaders,
                        responseBody: response.body,
                        errorKey: nil,
                        errorMessage: "HTTP \(response.statusCode)"
                    )
                }
                responseText = response.body ?? ""
            } else {
                Log.model("testModel: using direct URLSession (no apiClient)")
                var request = URLRequest(url: target.url)
                request.httpMethod = "POST"
                request.httpBody = bodyData
                for (key, value) in headers {
                    request.setValue(value, forHTTPHeaderField: key)
                }
                let (data, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    Log.error("testModel: FAILED - invalid response type")
                    return ModelTestResult(
                        model: model,
                        status: .error,
                        latencyMs: Int(Date().timeIntervalSince(start) * 1000),
                        requestURL: requestURL,
                        requestHeaders: requestHeaders,
                        requestBody: requestBody,
                        responseHeaders: nil,
                        responseBody: nil,
                        errorKey: "customProviders.modelTest.errorResponse",
                        errorMessage: nil
                    )
                }
                Log.model("testModel: URLSession response statusCode=\(http.statusCode)")
                guard (200...299).contains(http.statusCode) else {
                    Log.error("testModel: FAILED - HTTP \(http.statusCode)")
                    return ModelTestResult(
                        model: model,
                        status: .error,
                        latencyMs: Int(Date().timeIntervalSince(start) * 1000),
                        requestURL: requestURL,
                        requestHeaders: requestHeaders,
                        requestBody: requestBody,
                        responseHeaders: httpHeaderMap(http),
                        responseBody: String(data: data, encoding: .utf8),
                        errorKey: nil,
                        errorMessage: "HTTP \(http.statusCode)"
                    )
                }
                responseHeaders = httpHeaderMap(http)
                responseText = String(data: data, encoding: .utf8) ?? ""
            }

            let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
            if isHTMLChallenge(responseText) {
                Log.error("testModel: FAILED - HTML challenge detected")
                return ModelTestResult(
                    model: model,
                    status: .error,
                    latencyMs: latencyMs,
                    requestURL: requestURL,
                    requestHeaders: requestHeaders,
                    requestBody: requestBody,
                    responseHeaders: responseHeaders,
                    responseBody: responseText,
                    errorKey: "customProviders.modelTest.errorChallenge",
                    errorMessage: nil
                )
            }

            Log.model("testModel: SUCCESS for model '\(model)' in \(latencyMs)ms")
            return ModelTestResult(
                model: model,
                status: .success,
                latencyMs: latencyMs,
                requestURL: requestURL,
                requestHeaders: requestHeaders,
                requestBody: requestBody,
                responseHeaders: responseHeaders,
                responseBody: responseText,
                errorKey: nil,
                errorMessage: nil
            )
        } catch {
            let latencyMs = Int(Date().timeIntervalSince(start) * 1000)
            Log.error("testModel: EXCEPTION - \(error.localizedDescription)")
            return ModelTestResult(
                model: model,
                status: .error,
                latencyMs: latencyMs,
                requestURL: "",
                requestHeaders: [:],
                requestBody: [:],
                responseHeaders: nil,
                responseBody: nil,
                errorKey: nil,
                errorMessage: error.localizedDescription
            )
        }
    }

    private func buildRequestTarget(baseURL: String, model: String, apiKey: String, customURL: String) -> ModelTestTarget? {
        let effectiveURL = customURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? baseURL
            : customURL
        let trimmed = effectiveURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let lowercased = trimmed.lowercased()
        if lowercased.hasSuffix("/v1/messages") {
            guard let directURL = URL(string: trimmed) else { return nil }
            return ModelTestTarget(url: directURL, protocolType: .anthropicMessages)
        }

        if lowercased.hasSuffix("/v1/chat/completions") {
            guard let directURL = URL(string: trimmed) else { return nil }
            return ModelTestTarget(url: directURL, protocolType: .openAIChat)
        }

        let protocolType: ModelTestProtocol
        let modelLowercased = model.lowercased()
        let isClaudeModel = modelLowercased.contains("claude") || modelLowercased.contains("anthropic")
        
        if providerType == .claudeCompatibility || isClaudeModel {
            protocolType = .anthropicMessages
        } else {
            protocolType = .openAIChat
        }

        let sanitized = normalizedBaseURL(trimmed)
        let url: URL?
        switch protocolType {
        case .anthropicMessages:
            url = URL(string: sanitized + "/v1/messages")
        case .openAIChat:
            url = URL(string: sanitized + "/v1/chat/completions")
        }

        guard let finalURL = url else { return nil }
        return ModelTestTarget(url: finalURL, protocolType: protocolType)
    }

    private func buildBody(
        protocolType: ModelTestProtocol,
        model: String,
        prompt: String,
        stream: Bool,
        maxTokens: Int?
    ) -> [String: Any] {
        switch protocolType {
        case .anthropicMessages:
            return [
                "model": model,
                "max_tokens": maxTokens ?? 256,
                "messages": [["role": "user", "content": [["type": "text", "text": prompt]]]],
                "stream": stream
            ]
        case .openAIChat:
            var body: [String: Any] = [
                "model": model,
                "messages": [["role": "user", "content": prompt]],
                "stream": stream
            ]
            if let maxTokens {
                body["max_tokens"] = maxTokens
            }
            return body
        }
    }

    private func isHTMLChallenge(_ body: String) -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<html") || trimmed.hasPrefix("<!doctype html") {
            return true
        }
        return trimmed.contains("acw_sc__v2")
    }

    private func httpHeaderMap(_ response: HTTPURLResponse) -> [String: Any] {
        var result: [String: Any] = [:]
        for (key, value) in response.allHeaderFields {
            if let keyString = key as? String {
                result[keyString] = value
            }
        }
        return result
    }

    private func mapResponseHeaders(_ headers: [String: [String]]?) -> [String: Any]? {
        guard let headers else { return nil }
        var mapped: [String: Any] = [:]
        for (key, values) in headers {
            mapped[key] = values
        }
        return mapped
    }

    private func normalizedBaseURL(_ baseURL: String) -> String {
        var normalized = baseURL
        if normalized.hasSuffix("/v1") {
            normalized = String(normalized.dropLast(3))
        }
        if normalized.hasSuffix("/") {
            normalized = String(normalized.dropLast())
        }
        return normalized
    }
}

private enum ModelTestProtocol {
    case anthropicMessages
    case openAIChat
}

private struct ModelTestTarget {
    let url: URL
    let protocolType: ModelTestProtocol
}

private struct ModelTestDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let detail: ModelTestResult
    
    @State private var requestSubTab = 0
    @State private var responseSubTab = 1

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("customProviders.modelTest.detailsTitle".localized())
                    .font(.headline)
                Spacer()
                Button("action.close".localized()) {
                    dismiss()
                }
            }
            .padding(20)

            Divider()

            ScrollView {
                VStack(spacing: 16) {
                    requestSection
                    responseSection
                }
                .padding(16)
            }
        }
        .frame(width: 800, height: 700)
    }
    
    private var requestSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("customProviders.modelTest.request".localized())
                    .font(.subheadline.weight(.medium))
                
                tabButton("customProviders.modelTest.headers".localized(), tag: 0, selection: $requestSubTab)
                tabButton("customProviders.modelTest.query".localized(), tag: 1, selection: $requestSubTab)
                tabButton("customProviders.modelTest.body".localized(), tag: 2, selection: $requestSubTab)
                tabButton("customProviders.modelTest.auth".localized(), tag: 3, selection: $requestSubTab)
                tabButton("customProviders.modelTest.raw".localized(), tag: 4, selection: $requestSubTab)
                
                Spacer()
                
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(curlCommand, forType: .string)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .help("customProviders.modelTest.copyCurl".localized())
            }
            .padding(.bottom, 8)
            
            requestContentView
                .frame(minHeight: 200)
                .background(Color(.controlBackgroundColor).opacity(0.5))
                .cornerRadius(8)
        }
    }
    
    private var requestContentView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch requestSubTab {
                case 0:
                    headersView(headers: requestHeaders)
                case 1:
                    queryParamsView
                case 2:
                    jsonView(content: requestBodyJSON)
                case 3:
                    authView
                default:
                    jsonView(content: requestRawHTTP)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }
    
    private var responseSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("customProviders.modelTest.response".localized())
                    .font(.subheadline.weight(.medium))
                
                tabButton("customProviders.modelTest.headers".localized(), tag: 0, selection: $responseSubTab)
                tabButton("customProviders.modelTest.body".localized(), tag: 1, selection: $responseSubTab)
                tabButton("customProviders.modelTest.raw".localized(), tag: 2, selection: $responseSubTab)
                
                Spacer()
            }
            .padding(.bottom, 8)
            
            responseContentView
                .frame(minHeight: 200)
                .background(Color(.controlBackgroundColor).opacity(0.5))
                .cornerRadius(8)
        }
    }
    
    private var responseContentView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                switch responseSubTab {
                case 0:
                    headersView(headers: responseHeaders)
                case 1:
                    jsonView(content: responseBodyJSON)
                default:
                    jsonView(content: responseRawJSON)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
    }
    
    private func tabButton(_ title: String, tag: Int, selection: Binding<Int>) -> some View {
        Button {
            selection.wrappedValue = tag
        } label: {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selection.wrappedValue == tag ? Color.accentColor.opacity(0.15) : Color.clear)
                .foregroundColor(selection.wrappedValue == tag ? .accentColor : .secondary)
                .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }
    
    private func headersView(headers: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(headers, id: \.0) { key, value in
                HStack(alignment: .top, spacing: 8) {
                    Text(key)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.accentColor)
                        .textSelection(.enabled)
                    Text(":")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    Text(value)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(nil)
                }
            }
            if headers.isEmpty {
                Text("No headers")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var queryParamsView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let urlString = detail.requestPayload["url"] as? String,
               let url = URL(string: urlString),
               let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let items = components.queryItems,
               !items.isEmpty {
                ForEach(items, id: \.name) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text(item.name)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.accentColor)
                            .textSelection(.enabled)
                        Text("=")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                        Text(item.value ?? "")
                            .font(.system(.caption, design: .monospaced))
                            .textSelection(.enabled)
                            .lineLimit(nil)
                    }
                }
            } else {
                Text("No query parameters")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var authView: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let headers = detail.requestPayload["headers"] as? [String: String],
               let auth = headers["Authorization"] {
                HStack(alignment: .top, spacing: 8) {
                    Text("Authorization")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.accentColor)
                        .textSelection(.enabled)
                    Text(":")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                    Text(auth)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .lineLimit(nil)
                }
            } else {
                Text("No Authorization header")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private func jsonView(content: String) -> some View {
        ScrollView(.horizontal, showsIndicators: true) {
            Text(content)
                .font(.system(.caption, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    private var requestHeaders: [(String, String)] {
        guard let headers = detail.requestPayload["headers"] as? [String: String] else { return [] }
        return headers.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
    
    private var requestBodyJSON: String {
        guard let body = detail.requestPayload["body"] else { return "{}" }
        return prettyJSONString(from: body)
    }
    
    private var requestRawHTTP: String {
        guard let urlString = detail.requestPayload["url"] as? String,
              let url = URL(string: urlString),
              let headers = detail.requestPayload["headers"] as? [String: String] else {
            return ""
        }
        
        var lines: [String] = []
        
        let path = url.path.isEmpty ? "/" : url.path
        let query = url.query.map { "?\($0)" } ?? ""
        lines.append("POST \(path)\(query) HTTP/1.1")
        
        if let host = url.host {
            lines.append("Host: \(host)")
        }
        
        for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
            if key.lowercased() != "host" {
               lines.append("\(key): \(value)")
            }
        }
        
        lines.append("")
        
        if let body = detail.requestPayload["body"] {
             lines.append(prettyJSONString(from: body))
        }
        
        return lines.joined(separator: "\n")
    }
    
    private var responseHeaders: [(String, String)] {
        guard let headers = detail.responseHeaders else { return [] }
        return headers.sorted { $0.key < $1.key }.map { ($0.key, String(describing: $0.value)) }
    }
    
    private var responseBodyJSON: String {
        guard let body = detail.responseBody else { return "{}" }
        if let json = parseJSON(body) {
            return prettyJSONString(from: json)
        }
        return body
    }
    
    private var responseRawJSON: String {
        var lines: [String] = []
        
        if let statusCode = detail.responseHeaders?["statusCode"] as? Int {
            lines.append("HTTP/1.1 \(statusCode) OK")
        } else {
            lines.append("HTTP/1.1 200 OK")
        }
        
        if let headers = detail.responseHeaders {
            for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
                if key != "statusCode" {
                    lines.append("\(key): \(value)")
                }
            }
        }
        
        lines.append("")
        
        if let body = detail.responseBody {
            lines.append(body)
        }
        
        return lines.joined(separator: "\n")
    }

    private var curlCommand: String {
        guard let url = detail.requestPayload["url"] as? String,
              let headers = detail.requestPayload["headers"] as? [String: String],
              let body = detail.requestPayload["body"] else {
            return "curl"
        }
        
        var parts = ["curl -X POST"]
        parts.append("'\(url)'")
        
        for (key, value) in headers.sorted(by: { $0.key < $1.key }) {
            let escapedValue = value.replacingOccurrences(of: "'", with: "'\\''")
            parts.append("-H '\(key): \(escapedValue)'")
        }
        
        let jsonBody = prettyJSONString(from: body).replacingOccurrences(of: "'", with: "'\\''")
        parts.append("-d '\(jsonBody)'")
        
        return parts.joined(separator: " \\\n  ")
    }

    private func prettyJSONString(from value: Any) -> String {
        if let stringValue = value as? String {
            if let json = parseJSON(stringValue) {
                return prettyJSONString(from: json)
            }
            return stringValue
        }

        if JSONSerialization.isValidJSONObject(value),
           let data = try? JSONSerialization.data(withJSONObject: value, options: [.prettyPrinted, .sortedKeys]),
           let text = String(data: data, encoding: .utf8) {
            return text
        }
        return "{}"
    }

    private func parseJSON(_ text: String) -> Any? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }
}

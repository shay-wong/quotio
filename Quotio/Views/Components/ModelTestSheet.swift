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

    @State private var prompt = "What is 2 + 2? Answer in one sentence."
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
        DisclosureGroup("customProviders.modelTest.advanced".localized(), isExpanded: $showAdvanced) {
            VStack(alignment: .leading, spacing: 12) {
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

                    Toggle("customProviders.modelTest.stream".localized(), isOn: $stream)
                        .toggleStyle(.switch)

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
            .padding(.top, 8)
        }
        .disclosureGroupStyle(.automatic)
        .font(.subheadline)
        .padding(16)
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
                Image(systemName: selectAllState.iconName)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("customProviders.modelTest.selectAll".localized())
            .frame(width: 24, alignment: .leading)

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

    private func startTests() {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else {
            errorMessage = "customProviders.modelTest.errorPrompt".localized()
            return
        }

        if providerName.lowercased().contains("wong") {
            errorMessage = "customProviders.modelTest.errorProviderNotAllowed".localized()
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
                : ModelTestResult.pending(model: $0.model)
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
                    bodyOverrides: extraBody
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
        bodyOverrides: [String: Any]
    ) async -> ModelTestResult {
        Log.model("testModel: starting test for model '\(model)'")
        Log.model("testModel: baseURL=\(baseURL), apiKey=\(apiKey.prefix(8))..., providerType=\(providerType)")
        
        let start = Date()
        do {
            guard let target = buildRequestTarget(baseURL: baseURL, model: model, apiKey: apiKey) else {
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

    private func buildRequestTarget(baseURL: String, model: String, apiKey: String) -> ModelTestTarget? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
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
        if providerType == .openaiCompatibility {
            protocolType = .openAIChat
        } else if providerType == .claudeCompatibility {
            protocolType = .anthropicMessages
        } else {
            let modelLowercased = model.lowercased()
            protocolType = (modelLowercased.contains("claude") || modelLowercased.contains("anthropic"))
                ? .anthropicMessages
                : .openAIChat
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
                VStack(alignment: .leading, spacing: 16) {
                    Text("customProviders.modelTest.request".localized())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    TextEditor(text: .constant(prettyJSONString(from: requestPayload)))
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 200)
                        .padding(8)
                        .background(Color(.controlBackgroundColor))
                        .cornerRadius(8)
                        .disabled(true)

                    Text("customProviders.modelTest.response".localized())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    TextEditor(text: .constant(prettyJSONString(from: responsePayload)))
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 240)
                        .padding(8)
                        .background(Color(.controlBackgroundColor))
                        .cornerRadius(8)
                        .disabled(true)
                }
                .padding(20)
            }
        }
        .frame(width: 760, height: 700)
    }

    private var requestPayload: [String: Any] {
        detail.requestPayload
    }

    private var responsePayload: [String: Any] {
        var payload: [String: Any] = [
            "headers": detail.responseHeaders ?? [:]
        ]
        if let body = detail.responseBody,
           let json = parseJSON(body) {
            payload["body"] = json
        } else {
            payload["body"] = detail.responseBody ?? ""
        }
        return payload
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

//
//  CustomProviderSheet.swift
//  Quotio - Custom AI provider add/edit modal
//

import SwiftUI

struct CustomProviderSheet: View {
    @Environment(QuotaViewModel.self) private var viewModel
    @Environment(\.dismiss) private var dismiss
    
    let provider: CustomProvider?
    let onSave: (CustomProvider) -> Void
    
    // MARK: - Form State
    
    @State private var name: String = ""
    @State private var providerType: CustomProviderType = .openaiCompatibility
    @State private var baseURL: String = ""
    @State private var prefix: String = ""
    @State private var apiKeys: [CustomAPIKeyEntry] = [CustomAPIKeyEntry(apiKey: "")]
    @State private var models: [ModelMapping] = []
    @State private var headers: [CustomHeader] = []
    @State private var isEnabled: Bool = true
    
    @State private var validationErrors: [String] = []
    @State private var showValidationAlert = false

    // Model Fetching State
    @State private var isFetchingModels = false
    @State private var fetchError: String?
    @State private var showKeyPicker = false
    @State private var selectedKeyIndex = 0
    @State private var customFetchURL: String = ""
    @State private var showTestKeyPicker = false
    @State private var testKeyIndex = 0
    @State private var showTestSheet = false
    @State private var showFetchSelectionSheet = false
    @State private var fetchedModels: [String] = []
    @State private var selectedFetchedModels: Set<String> = []

    private var isEditing: Bool {
        provider != nil
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            
            Divider()
            
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    basicInfoSection
                    apiKeysSection

                    if providerType.supportsCustomHeaders {
                        customHeadersSection
                    }
                    
                    if providerType.supportsModelMapping {
                        modelMappingSection
                    }
                    
                    enabledSection
                }
                .padding(20)
            }
            
            Divider()
            
            footerView
        }
        .frame(width: 600, height: 700)
        .onAppear {
            loadProviderData()
        }
        .alert("customProviders.validationError".localized(), isPresented: $showValidationAlert) {
            Button("action.ok".localized(), role: .cancel) {}
        } message: {
            Text(validationErrors.joined(separator: "\n"))
        }
        .alert("customProviders.fetchError.title".localized(), isPresented: Binding(
            get: { fetchError != nil },
            set: { if !$0 { fetchError = nil } }
        )) {
            Button("action.ok".localized(), role: .cancel) {}
        } message: {
            if let error = fetchError {
                Text(error)
            }
        }
        .confirmationDialog("customProviders.selectApiKey".localized(), isPresented: $showKeyPicker) {
            ForEach(Array(apiKeys.enumerated()), id: \.offset) { index, key in
                if !key.apiKey.isEmpty {
                    Button(String(format: "customProviders.keyIndex".localized(), index + 1)) {
                        Task {
                            await fetchModels(usingKeyIndex: index)
                        }
                    }
                }
            }
            Button("action.cancel".localized(), role: .cancel) {}
        }
        .confirmationDialog("customProviders.selectApiKey".localized(), isPresented: $showTestKeyPicker) {
            ForEach(Array(apiKeys.enumerated()), id: \.offset) { index, key in
                if !key.apiKey.isEmpty {
                    Button(String(format: "customProviders.keyIndex".localized(), index + 1)) {
                        presentTestSheet(usingKeyIndex: index)
                    }
                }
            }
            Button("action.cancel".localized(), role: .cancel) {}
        }
        .sheet(isPresented: $showTestSheet) {
            ModelTestSheet(
                providerName: name.trimmingCharacters(in: .whitespacesAndNewlines),
                baseURL: customFetchURL.isEmpty ? baseURL : customFetchURL,
                apiKey: apiKeys[safe: testKeyIndex]?.apiKey ?? "",
                providerType: providerType,
                models: models.map { $0.name }.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
                headers: headers,
                apiClient: viewModel.apiClient
            )
        }
        .sheet(isPresented: $showFetchSelectionSheet) {
            FetchModelsSelectionSheet(
                models: fetchedModels,
                selectedModels: $selectedFetchedModels
            ) { selected in
                let existingNames = Set(models.map { $0.name })
                let newModels = selected
                    .filter { !existingNames.contains($0) }
                    .map { ModelMapping(name: $0, alias: "") }
                if !newModels.isEmpty {
                    models.append(contentsOf: newModels)
                }
                fetchedModels = []
            }
        }
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        HStack(spacing: 16) {
            Image(providerType.menuBarIconName)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: 24, height: 24)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "customProviders.edit".localized() : "customProviders.add".localized())
                    .font(.headline)
                
                Text(providerType.localizedDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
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
    
    // MARK: - Basic Info Section
    
    private var basicInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("customProviders.basicInfo".localized())
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 8) {
                Text("customProviders.providerName".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                
                TextField("e.g., OpenRouter, Ollama Local", text: $name)
                    .textFieldStyle(.roundedBorder)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("customProviders.providerType".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                
                Picker("Type", selection: $providerType) {
                    ForEach(CustomProviderType.allCases) { type in
                        HStack {
                            Image(type.menuBarIconName)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 16, height: 16)
                            Text(type.localizedDisplayName)
                        }
                        .tag(type)
                    }
                }
                .pickerStyle(.menu)
                .onChange(of: providerType) { _, newType in
                    // Update base URL to default if empty
                    if baseURL.isEmpty, let defaultURL = newType.defaultBaseURL {
                        baseURL = defaultURL
                    }
                }
            }
            
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("customProviders.baseURL".localized())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    
                    if !providerType.requiresBaseURL, let defaultURL = providerType.defaultBaseURL {
                        Text("(default: \(defaultURL))")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                
                TextField(providerType.defaultBaseURL ?? "https://api.example.com", text: $baseURL)
                    .textFieldStyle(.roundedBorder)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                Text("customProviders.prefix".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                TextField("customProviders.prefixPlaceholder".localized(), text: $prefix)
                    .textFieldStyle(.roundedBorder)

                Text("customProviders.prefixHint".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
    
    // MARK: - API Keys Section
    
    private var apiKeysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("customProviders.apiKeys".localized())
                    .font(.headline)
                
                Spacer()
                
                Button {
                    apiKeys.append(CustomAPIKeyEntry(apiKey: ""))
                } label: {
                    Label("customProviders.addKey".localized(), systemImage: "plus.circle")
                        .font(.caption)
                }
                .buttonStyle(.sectionHeader)
            }
            
            ForEach(Array(apiKeys.enumerated()), id: \.offset) { index, _ in
                apiKeyRow(index: index)
            }
        }
        .padding(16)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
    
    private func apiKeyRow(index: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(format: "customProviders.apiKeyIndex".localized(), index + 1))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                if apiKeys.count > 1 {
                    Button {
                        apiKeys.remove(at: index)
                    } label: {
                        Image(systemName: "trash")
                            .foregroundStyle(.red)
                    }
                    .buttonStyle(.rowActionDestructive)
                }
            }
            
            SecureField("customProviders.apiKeys".localized(), text: Binding(
                get: { apiKeys[safe: index]?.apiKey ?? "" },
                set: { if index < apiKeys.count { apiKeys[index].apiKey = $0 } }
            ))
            .textFieldStyle(.roundedBorder)
            
            TextField("customProviders.proxyURL".localized(), text: Binding(
                get: { apiKeys[safe: index]?.proxyURL ?? "" },
                set: { if index < apiKeys.count { apiKeys[index].proxyURL = $0.isEmpty ? nil : $0 } }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption)
        }
        .padding(12)
        .background(Color(.windowBackgroundColor))
        .cornerRadius(6)
    }
    
    // MARK: - Model Mapping Section
    
    private var modelMappingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("customProviders.modelMapping".localized())
                        .font(.headline)
                    
                    Text("customProviders.modelMappingDesc".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Button {
                    startFetchModels()
                } label: {
                    if isFetchingModels {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("customProviders.fetchModels".localized(), systemImage: "arrow.down.circle")
                            .font(.caption)
                    }
                }
                .buttonStyle(.sectionHeader)
                .disabled(isFetchingModels || apiKeys.filter { !$0.apiKey.isEmpty }.isEmpty || (baseURL.isEmpty && customFetchURL.isEmpty))

                Button {
                    startTestModels()
                } label: {
                    Label("customProviders.testModels".localized(), systemImage: "checkmark.seal")
                        .font(.caption)
                }
                .buttonStyle(.sectionHeader)
                .disabled(isFetchingModels || apiKeys.filter { !$0.apiKey.isEmpty }.isEmpty || (baseURL.isEmpty && customFetchURL.isEmpty) || models.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.isEmpty)

                Button {
                    models.append(ModelMapping(name: "", alias: ""))
                } label: {
                    Label("customProviders.addMapping".localized(), systemImage: "plus.circle")
                        .font(.caption)
                }
                .buttonStyle(.sectionHeader)
            }
            
            VStack(alignment: .leading, spacing: 8) {
                TextField("customProviders.customFetchURL".localized(), text: $customFetchURL)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)

                Text("customProviders.customFetchURLHint".localized() + (baseURL.isEmpty ? "(not set)" : baseURL))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
            
            if models.isEmpty {
                Text("customProviders.noMappings".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(models.enumerated()), id: \.offset) { index, _ in
                    modelMappingRow(index: index)
                }
            }
        }
        .padding(16)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
    
    private func modelMappingRow(index: Int) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                TextField("customProviders.upstreamModel".localized(), text: Binding(
                    get: { models[safe: index]?.name ?? "" },
                    set: { if index < models.count { models[index].name = $0 } }
                ))
                .textFieldStyle(.roundedBorder)
                
                Image(systemName: "arrow.right")
                    .foregroundStyle(.secondary)
                
                TextField("customProviders.localAlias".localized(), text: Binding(
                    get: { models[safe: index]?.alias ?? "" },
                    set: { if index < models.count { models[index].alias = $0 } }
                ))
                .textFieldStyle(.roundedBorder)
            
                Button {
                    models.remove(at: index)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.red)
                }
                .buttonStyle(.rowActionDestructive)
            }
            
            HStack(spacing: 8) {
                Text("customProviders.thinkingBudget".localized())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                TextField("customProviders.thinkingBudgetHint".localized(), text: Binding(
                    get: { models[safe: index]?.thinkingBudget ?? "" },
                    set: { if index < models.count { models[index].thinkingBudget = $0.isEmpty ? nil : $0 } }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 200)
                
                Spacer()
            }
            .padding(.leading, 4)
        }
        .padding(.vertical, 4)
    }
    
    // MARK: - Custom Headers Section
    
    private var customHeadersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("customProviders.customHeaders".localized())
                        .font(.headline)
                    
                    Text("customProviders.customHeadersDesc".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Button {
                    headers.append(CustomHeader(key: "", value: ""))
                } label: {
                    Label("customProviders.addHeader".localized(), systemImage: "plus.circle")
                        .font(.caption)
                }
                .buttonStyle(.sectionHeader)
            }
            
            if headers.isEmpty {
                Text("customProviders.noHeaders".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ForEach(Array(headers.enumerated()), id: \.offset) { index, _ in
                    customHeaderRow(index: index)
                }
            }
        }
        .padding(16)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
    
    private func customHeaderRow(index: Int) -> some View {
        HStack(spacing: 12) {
            TextField("customProviders.headerName".localized(), text: Binding(
                get: { headers[safe: index]?.key ?? "" },
                set: { if index < headers.count { headers[index].key = $0 } }
            ))
            .textFieldStyle(.roundedBorder)
            
            Text(":")
                .foregroundStyle(.secondary)
            
            TextField("customProviders.headerValue".localized(), text: Binding(
                get: { headers[safe: index]?.value ?? "" },
                set: { if index < headers.count { headers[index].value = $0 } }
            ))
            .textFieldStyle(.roundedBorder)
            
            Button {
                headers.remove(at: index)
            } label: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
            }
            .buttonStyle(.rowActionDestructive)
        }
    }
    
    // MARK: - Enabled Section
    
    private var enabledSection: some View {
        HStack {
            Toggle("customProviders.enableProvider".localized(), isOn: $isEnabled)
            
            Spacer()
            
            if !isEnabled {
                Text("customProviders.disabledNote".localized())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color(.controlBackgroundColor).opacity(0.5))
        .cornerRadius(8)
    }
    
    // MARK: - Footer
    
    private var footerView: some View {
        HStack {
            Button("action.cancel".localized()) {
                dismiss()
            }
            .keyboardShortcut(.escape)
            
            Spacer()
            
            Button(isEditing ? "customProviders.saveChanges".localized() : "customProviders.addProvider".localized()) {
                saveProvider()
            }
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(.borderedProminent)
        }
        .padding(20)
    }
    
    // MARK: - Actions

    private func startFetchModels() {
        let validKeysIndices = apiKeys.indices.filter { !apiKeys[$0].apiKey.isEmpty }
        let effectiveURL = customFetchURL.isEmpty ? baseURL : customFetchURL

        guard !validKeysIndices.isEmpty, !effectiveURL.isEmpty else { return }

        if validKeysIndices.count > 1 {
            showKeyPicker = true
        } else if let index = validKeysIndices.first {
            Task {
                await fetchModels(usingKeyIndex: index)
            }
        }
    }

    private func startTestModels() {
        let validKeysIndices = apiKeys.indices.filter { !apiKeys[$0].apiKey.isEmpty }
        let effectiveURL = customFetchURL.isEmpty ? baseURL : customFetchURL
        let testModels = models.filter { !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

        guard !validKeysIndices.isEmpty, !effectiveURL.isEmpty, !testModels.isEmpty else { return }

        if validKeysIndices.count > 1 {
            showTestKeyPicker = true
        } else if let index = validKeysIndices.first {
            presentTestSheet(usingKeyIndex: index)
        }
    }

    private func presentTestSheet(usingKeyIndex index: Int) {
        testKeyIndex = index
        showTestSheet = true
    }

    private func fetchModels(usingKeyIndex index: Int) async {
        guard let apiKey = apiKeys[safe: index]?.apiKey else { return }

        let effectiveURL = customFetchURL.isEmpty ? baseURL : customFetchURL

        isFetchingModels = true
        fetchError = nil

        do {
            let service = ModelFetchService()
            var requestHeaders: [String: String] = [:]
            for header in headers {
                let key = header.key.trimmingCharacters(in: .whitespacesAndNewlines)
                let value = header.value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty, !value.isEmpty else { continue }
                requestHeaders[key] = value
            }
            let fetchedModels = try await service.fetchModels(
                baseURL: effectiveURL,
                apiKey: apiKey,
                customHeaders: requestHeaders.isEmpty ? nil : requestHeaders
            )

            let existingNames = Set(models.map { $0.name })
            let newModels = fetchedModels
                .filter { !existingNames.contains($0) }

            if newModels.isEmpty {
                fetchError = "customProviders.fetchModels.noNewModels".localized()
            } else {
                self.fetchedModels = newModels
                selectedFetchedModels = Set(newModels)
                showFetchSelectionSheet = true
            }
        } catch {
            fetchError = error.localizedDescription
        }

        isFetchingModels = false
    }

    private func loadProviderData() {
        guard let provider = provider else { return }
        
        name = provider.name
        providerType = provider.type
        baseURL = provider.baseURL
        prefix = provider.prefix ?? ""
        apiKeys = provider.apiKeys.isEmpty ? [CustomAPIKeyEntry(apiKey: "")] : provider.apiKeys
        models = provider.models
        headers = provider.headers
        isEnabled = provider.isEnabled
        customFetchURL = provider.baseURL
    }
    
    private func saveProvider() {
        // Build provider
        let newProvider = CustomProvider(
            id: provider?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespaces),
            type: providerType,
            baseURL: baseURL.trimmingCharacters(in: .whitespaces),
            prefix: prefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : prefix.trimmingCharacters(in: .whitespacesAndNewlines),
            apiKeys: apiKeys.filter { !$0.apiKey.trimmingCharacters(in: .whitespaces).isEmpty },
            models: models.filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty },
            headers: headers.filter { !$0.key.trimmingCharacters(in: .whitespaces).isEmpty },
            isEnabled: isEnabled,
            createdAt: provider?.createdAt ?? Date(),
            updatedAt: Date()
        )
        
        // Validate
        validationErrors = CustomProviderService.shared.validateProvider(newProvider)
        
        if validationErrors.isEmpty {
            onSave(newProvider)
            dismiss()
        } else {
            showValidationAlert = true
        }
    }
}

// MARK: - Fetch Models Selection Sheet

private struct FetchModelsSelectionSheet: View {
    @Environment(\.dismiss) private var dismiss
    let models: [String]
    @Binding var selectedModels: Set<String>
    let onConfirm: ([String]) -> Void
    
    @State private var searchText = ""

    private var filteredModels: [String] {
        if searchText.isEmpty {
            return models
        }
        return models.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    private var selectionState: ModelSelectionState {
        let visibleSelected = filteredModels.filter { selectedModels.contains($0) }
        if visibleSelected.isEmpty { return .none }
        if visibleSelected.count == filteredModels.count { return .all }
        return .partial
    }
    
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("customProviders.fetchModels.title".localized())
                    .font(.headline)
                Spacer()
                Button("action.close".localized()) {
                    dismiss()
                }
            }
            .padding(20)

            Divider()
            
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("fallback.searchModels".localized(), text: $searchText)
                    .textFieldStyle(.plain)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
            .background(Color(.controlBackgroundColor))
            .cornerRadius(6)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Button {
                            toggleSelection()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: selectionState.iconName)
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
                        
                        if !selectedModels.isEmpty {
                            Text("\(selectedModels.count) " + "fallback.selected".localized())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
            
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(filteredModels, id: \.self) { model in
                            Toggle(isOn: binding(for: model)) {
                                Text(model)
                                    .font(.system(.caption, design: .monospaced))
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                    .padding(10)
                    .background(Color(.controlBackgroundColor))
                    .cornerRadius(8)
                }
                .padding(20)
            }
            
            Divider()

            HStack {
                Button("action.cancel".localized()) {
                    dismiss()
                }
                .keyboardShortcut(.escape)
            
                Spacer()

                Button("customProviders.fetchModels.confirm".localized()) {
                    onConfirm(models.filter { selectedModels.contains($0) })
                    dismiss()
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(selectedModels.isEmpty)
            }
            .padding(20)
        }
        .frame(width: 520, height: 520)
        .onAppear {
            if selectedModels.isEmpty {
                selectedModels = Set(models)
            }
        }
    }

    private func toggleSelection() {
        switch selectionState {
        case .all:
            filteredModels.forEach { selectedModels.remove($0) }
        case .none, .partial:
            filteredModels.forEach { selectedModels.insert($0) }
        }
    }

    private func binding(for model: String) -> Binding<Bool> {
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

// MARK: - Array Safe Subscript Extension

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// MARK: - Preview

#Preview {
    CustomProviderSheet(provider: nil) { provider in
        print("Saved: \(provider.name)")
    }
}

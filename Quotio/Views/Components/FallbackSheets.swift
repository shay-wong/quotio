//
//  FallbackSheets.swift
//  Quotio - Fallback Configuration Sheets
//

import SwiftUI

// MARK: - Virtual Model Sheet

struct VirtualModelSheet: View {
    let virtualModel: VirtualModel?
    let onSave: (String) -> Void
    let onDismiss: () -> Void

    @State private var name: String = ""
    @State private var showValidationError = false

    private var isEditing: Bool {
        virtualModel != nil
    }

    private var isValidName: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 24) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: isEditing ? "pencil.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.blue)

                Text(isEditing ? "fallback.editVirtualModel".localized() : "fallback.createVirtualModel".localized())
                    .font(.title2)
                    .fontWeight(.bold)

                Text("fallback.virtualModelDescription".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            // Name input
            VStack(alignment: .leading, spacing: 6) {
                Text("fallback.modelName".localized())
                    .font(.subheadline)
                    .fontWeight(.medium)

                TextField("fallback.modelNamePlaceholder".localized(), text: $name)
                    .textFieldStyle(.roundedBorder)

                if showValidationError && !isValidName {
                    Text("fallback.nameRequired".localized())
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Text("fallback.modelNameHint".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: 320)

            // Buttons
            HStack(spacing: 16) {
                Button("action.cancel".localized(), role: .cancel) {
                    onDismiss()
                }
                .buttonStyle(.bordered)

                Button {
                    if isValidName {
                        onSave(name.trimmingCharacters(in: .whitespacesAndNewlines))
                        onDismiss()
                    } else {
                        showValidationError = true
                    }
                } label: {
                    Text(isEditing ? "action.save".localized() : "action.create".localized())
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValidName)
            }
        }
        .padding(40)
        .frame(width: 440)
        .onAppear {
            if let model = virtualModel {
                name = model.name
            }
        }
    }
}

// MARK: - Model Selection State

private enum ModelSelectionState {
    case all, none, partial

    var iconName: String {
        switch self {
        case .all: return "checkmark.square"
        case .none: return "square"
        case .partial: return "minus.square"
        }
    }
}

// MARK: - Add Fallback Entry Sheet

struct AddFallbackEntrySheet: View {
    let virtualModelId: UUID
    let virtualModelName: String
    let existingEntries: [FallbackEntry]
    let availableModels: [AvailableModel]
    let onAdd: (AIProvider, String) -> Void
    let onDismiss: () -> Void

    @State private var selectedModelIds: Set<String> = []
    @State private var searchText = ""
    @State private var showValidationError = false
    @State private var cachedFilteredModels: [AvailableModel] = []
    @State private var isLoading = true

    private var virtualModelType: ModelType {
        ModelType.detect(from: virtualModelName)
    }

    private var searchFilteredModels: [AvailableModel] {
        if searchText.isEmpty { return cachedFilteredModels }
        let lowercasedSearch = searchText.lowercased()
        return cachedFilteredModels.filter {
            $0.id.lowercased().contains(lowercasedSearch) ||
            $0.displayName.lowercased().contains(lowercasedSearch) ||
            $0.provider.lowercased().contains(lowercasedSearch)
        }
    }

    private var groupedModels: [(provider: String, models: [AvailableModel])] {
        let grouped = Dictionary(grouping: searchFilteredModels) { $0.provider }
        return grouped.keys.sorted().map { (provider: $0, models: grouped[$0]!) }
    }

    private var selectionState: ModelSelectionState {
        let visibleIds = Set(searchFilteredModels.map { $0.id })
        let selectedVisible = selectedModelIds.intersection(visibleIds)
        if selectedVisible.isEmpty { return .none }
        if selectedVisible.count == visibleIds.count { return .all }
        return .partial
    }

    private func providerFromModel(_ model: AvailableModel) -> AIProvider {
        let providerName = model.provider.lowercased()
        let modelId = model.id.lowercased()

        for provider in AIProvider.allCases {
            let providerKey = provider.rawValue.lowercased()
            if modelId.hasPrefix(providerKey + "-") || modelId.hasPrefix(providerKey + "_") {
                return provider
            }
        }

        for provider in AIProvider.allCases {
            if provider.rawValue.lowercased() == providerName {
                return provider
            }
        }

        if modelId.contains("kiro") {
            return .kiro
        } else if modelId.contains("gemini") {
            return .gemini
        } else if modelId.contains("copilot") {
            return .copilot
        } else if modelId.contains("codex") {
            return .codex
        }

        return .claude
    }

    private var isValidEntry: Bool {
        !selectedModelIds.isEmpty
    }

    private func toggleSelectAll() {
        let visibleIds = Set(searchFilteredModels.map { $0.id })
        switch selectionState {
        case .all:
            selectedModelIds.subtract(visibleIds)
        case .none, .partial:
            selectedModelIds.formUnion(visibleIds)
        }
    }

    private func binding(for modelId: String) -> Binding<Bool> {
        Binding(
            get: { selectedModelIds.contains(modelId) },
            set: { isSelected in
                if isSelected {
                    selectedModelIds.insert(modelId)
                } else {
                    selectedModelIds.remove(modelId)
                }
            }
        )
    }

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 48))
                    .foregroundStyle(.green)

                Text("fallback.addFallbackEntry".localized())
                    .font(.title2)
                    .fontWeight(.bold)

                Text("fallback.addEntryDescription".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("fallback.modelId".localized())
                    .font(.subheadline)
                    .fontWeight(.medium)

                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("fallback.loadingModels".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(height: 280)
                    .frame(maxWidth: .infinity)
                } else if cachedFilteredModels.isEmpty {
                    Text("fallback.noModelsHint".localized())
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            TextField("fallback.searchModels".localized(), text: $searchText)
                                .textFieldStyle(.roundedBorder)
                                .frame(maxWidth: 200)

                            Spacer()

                            Button {
                                toggleSelectAll()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: selectionState.iconName)
                                    Text("fallback.selectAll".localized())
                                        .font(.caption)
                                    if !selectedModelIds.isEmpty {
                                        Text("(\(selectedModelIds.count))")
                                            .font(.caption)
                                    }
                                }
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                                .padding(.trailing, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .focusable(false)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)

                        Divider()

                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                if searchFilteredModels.isEmpty {
                                    Text("fallback.noSearchResults".localized())
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                        .padding(20)
                                        .frame(maxWidth: .infinity)
                                } else {
                                    ForEach(groupedModels, id: \.provider) { group in
                                        Text(group.provider.capitalized)
                                            .font(.caption.bold())
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 10)
                                            .padding(.top, 12)
                                            .padding(.bottom, 4)

                                        ForEach(group.models) { model in
                                            Toggle(isOn: binding(for: model.id)) {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text(model.displayName)
                                                        .font(.subheadline)
                                                    Text(model.id)
                                                        .font(.caption)
                                                        .foregroundStyle(.tertiary)
                                                }
                                            }
                                            .toggleStyle(.checkbox)
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 4)
                                        }
                                    }
                                }
                            }
                        }
                        .frame(height: 280)
                    }
                    .background(Color(.controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .frame(maxWidth: 400)

            HStack(spacing: 16) {
                Button("action.cancel".localized(), role: .cancel) {
                    onDismiss()
                }
                .buttonStyle(.bordered)

                Button {
                    for modelId in selectedModelIds {
                        if let model = cachedFilteredModels.first(where: { $0.id == modelId }) {
                            let provider = providerFromModel(model)
                            onAdd(provider, model.id)
                        }
                    }
                    onDismiss()
                } label: {
                    Label("fallback.addEntries".localized(), systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!isValidEntry || isLoading)
            }
        }
        .padding(40)
        .frame(width: 480)
        .task {
            await loadModels()
        }
    }

    private func loadModels() async {
        let existingIds = Set(existingEntries.map { $0.modelId })
        let modelType = virtualModelType

        cachedFilteredModels = availableModels.filter { model in
            model.provider.lowercased() != "fallback" &&
            !existingIds.contains(model.id) &&
            ModelType.detect(from: model.id) == modelType
        }
        isLoading = false
    }
}

// MARK: - UUID Extension for Sheet Binding

extension UUID: @retroactive Identifiable {
    public var id: UUID { self }
}

// MARK: - Edit Virtual Model Sheet

struct EditVirtualModelSheet: View {
    let virtualModelId: UUID
    let virtualModelName: String
    let availableModels: [AvailableModel]
    let getEntries: () -> [FallbackEntry]
    let onAddEntry: (AIProvider, String) -> Void
    let onDeleteEntries: (Set<UUID>) -> Void
    let onMoveEntry: (IndexSet, Int) -> Void
    let onDismiss: () -> Void

    @State private var selectedEntryIds: Set<UUID> = []
    @State private var showAddSheet = false

    private var entries: [FallbackEntry] {
        getEntries().sorted { $0.priority < $1.priority }
    }

    private var selectionState: ModelSelectionState {
        if selectedEntryIds.isEmpty { return .none }
        if selectedEntryIds.count == entries.count { return .all }
        return .partial
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 48))
                    .foregroundStyle(.blue)

                Text("fallback.editGroupTitle".localized())
                    .font(.title2)
                    .fontWeight(.bold)

                Text(virtualModelName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 20)

            Divider()

            // Entry list
            VStack(spacing: 0) {
                // Header with select-all and count
                HStack {
                    Button {
                        toggleSelectAll()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: selectionState.iconName)
                            Text("fallback.selectAll".localized())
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

                    if !selectedEntryIds.isEmpty {
                        Button(role: .destructive) {
                            onDeleteEntries(selectedEntryIds)
                            selectedEntryIds.removeAll()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                Text("\(selectedEntryIds.count)")
                            }
                            .font(.caption)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                Divider()

                if entries.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray")
                            .font(.system(size: 32))
                            .foregroundStyle(.tertiary)
                        Text("fallback.noEntries".localized())
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                } else {
                    List {
                        Section {
                            ForEach(entries) { entry in
                                HStack(spacing: 12) {
                                    Button {
                                        toggleEntry(entry.id)
                                    } label: {
                                        Image(systemName: selectedEntryIds.contains(entry.id) ? "checkmark.square.fill" : "square")
                                            .foregroundStyle(selectedEntryIds.contains(entry.id) ? .blue : .secondary)
                                            .padding(10)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .padding(-10)

                                    Text("\(entry.priority)")
                                        .font(.caption.bold())
                                        .frame(width: 20, height: 20)
                                        .background(entry.provider.color.opacity(0.2))
                                        .foregroundStyle(entry.provider.color)
                                        .clipShape(Circle())

                                    ProviderIcon(provider: entry.provider, size: 24)

                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(entry.provider.displayName)
                                            .font(.subheadline)
                                            .fontWeight(.medium)
                                        Text(entry.modelId)
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                            .lineLimit(1)
                                    }

                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .onMove { source, destination in
                                onMoveEntry(source, destination)
                            }
                        }
                    }
                    .frame(height: 240)
                }
            }
            .background(Color(.controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()

            // Buttons
            HStack(spacing: 12) {
                Button {
                    showAddSheet = true
                } label: {
                    Label("fallback.addEntry".localized(), systemImage: "plus")
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("action.close".localized(), role: .cancel) {
                    onDismiss()
                }
                .buttonStyle(.bordered)
            }
            .padding(20)
        }
        .frame(width: 520, height: 520)
        .sheet(isPresented: $showAddSheet) {
            AddFallbackEntrySheet(
                virtualModelId: virtualModelId,
                virtualModelName: virtualModelName,
                existingEntries: getEntries(),
                availableModels: availableModels,
                onAdd: { provider, modelName in
                    onAddEntry(provider, modelName)
                },
                onDismiss: {
                    showAddSheet = false
                }
            )
        }
    }

    private func toggleSelectAll() {
        switch selectionState {
        case .all:
            selectedEntryIds.removeAll()
        case .none, .partial:
            selectedEntryIds = Set(entries.map { $0.id })
        }
    }

    private func toggleEntry(_ entryId: UUID) {
        if selectedEntryIds.contains(entryId) {
            selectedEntryIds.remove(entryId)
        } else {
            selectedEntryIds.insert(entryId)
        }
    }

    private func binding(for entryId: UUID) -> Binding<Bool> {
        Binding(
            get: { selectedEntryIds.contains(entryId) },
            set: { isSelected in
                if isSelected {
                    selectedEntryIds.insert(entryId)
                } else {
                    selectedEntryIds.remove(entryId)
                }
            }
        )
    }
}

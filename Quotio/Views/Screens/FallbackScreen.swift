//
//  FallbackScreen.swift
//  Quotio - Model Fallback Configuration
//

import SwiftUI

struct FallbackScreen: View {
    @Environment(QuotaViewModel.self) private var viewModel
    @State private var fallbackSettings = FallbackSettingsManager.shared
    @State private var showAddVirtualModelSheet = false
    @State private var editingVirtualModel: VirtualModel?
    @State private var editingGroupModel: VirtualModel?
    @State private var showAddEntrySheet = false
    @State private var addingEntryToModelId: UUID?
    @State private var showReconfigureAlert = false
    @State private var showDuplicateNameAlert = false
    @State private var showBackupAlert = false
    @State private var showImportSheet = false
    @State private var showExportSheet = false
    @State private var importText = ""
    @State private var importError: String?
    @State private var previousFallbackEnabled: Bool?

    /// Check if Bridge Mode is enabled
    private var isBridgeModeEnabled: Bool {
        viewModel.proxyManager.useBridgeMode
    }

    /// Get available models from AgentSetupViewModel
    private var availableModels: [AvailableModel] {
        viewModel.agentSetupViewModel.availableModels
    }

    var body: some View {
        List {
            // Section 1: Global Settings
            globalSettingsSection

            // Section 2: Active Route Status (only show when there are active routes)
            if fallbackSettings.isEnabled && !fallbackSettings.activeRouteStates.isEmpty {
                activeRouteStatusSection
            }

            // Section 3: Virtual Models
            virtualModelsSection
        }
        .navigationTitle("fallback.title".localized())
        .toolbar {
            toolbarContent
        }
        .sheet(isPresented: $showAddVirtualModelSheet) {
            VirtualModelSheet(
                virtualModel: nil,
                onSave: { name in
                    if fallbackSettings.addVirtualModel(name: name) == nil {
                        showDuplicateNameAlert = true
                    }
                },
                onDismiss: {
                    showAddVirtualModelSheet = false
                }
            )
        }
        .sheet(item: $editingVirtualModel) { model in
            VirtualModelSheet(
                virtualModel: model,
                onSave: { name in
                    if !fallbackSettings.renameVirtualModel(id: model.id, newName: name) {
                        showDuplicateNameAlert = true
                    }
                },
                onDismiss: {
                    editingVirtualModel = nil
                }
            )
        }
        .sheet(item: $addingEntryToModelId) { modelId in
            addFallbackEntrySheet(for: modelId)
        }
        .sheet(item: $editingGroupModel) { model in
            editVirtualModelSheet(for: model)
        }
        .task {
            await loadModelsIfNeeded()
        }
        // Alert when Fallback toggle changes
        .alert("fallback.reconfigureRequired".localized(), isPresented: $showReconfigureAlert) {
            Button("action.ok".localized(), role: .cancel) {}
        } message: {
            Text("fallback.reconfigureMessage".localized())
        }
        // Alert when duplicate virtual model name
        .alert("fallback.duplicateName".localized(), isPresented: $showDuplicateNameAlert) {
            Button("action.ok".localized(), role: .cancel) {}
        } message: {
            Text("fallback.duplicateNameMessage".localized())
        }
        // Alert when backup was created due to decode failure
        .alert("fallback.backupCreated".localized(), isPresented: $showBackupAlert) {
            Button("action.ok".localized(), role: .cancel) {
                fallbackSettings.backupAlertMessage = nil
            }
        } message: {
            if let path = fallbackSettings.backupAlertMessage {
                Text("fallback.backupCreatedMessage".localized(path))
            }
        }
        .onAppear {
            if fallbackSettings.backupAlertMessage != nil {
                showBackupAlert = true
            }
        }
        // Import sheet
        .sheet(isPresented: $showImportSheet) {
            ImportExportSheet(
                mode: .import,
                text: $importText,
                error: $importError,
                onImport: {
                    if fallbackSettings.importConfiguration(from: importText) {
                        showImportSheet = false
                        importText = ""
                        importError = nil
                    } else {
                        importError = "fallback.importError".localized()
                    }
                },
                onDismiss: {
                    showImportSheet = false
                    importText = ""
                    importError = nil
                }
            )
        }
        // Export sheet
        .sheet(isPresented: $showExportSheet) {
            ImportExportSheet(
                mode: .export,
                text: .constant(fallbackSettings.exportConfiguration() ?? ""),
                error: .constant(nil),
                onImport: {},
                onDismiss: {
                    showExportSheet = false
                }
            )
        }
    }

    // MARK: - Load Models

    private func loadModelsIfNeeded() async {
        // Load models using AgentSetupViewModel if not already loaded
        let agentVM = viewModel.agentSetupViewModel
        if agentVM.availableModels.isEmpty {
            guard viewModel.proxyManager.proxyStatus.running else { return }
            await agentVM.loadModels(forceRefresh: false)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            HStack(spacing: 4) {
                Menu {
                    Button {
                        showImportSheet = true
                    } label: {
                        Label("fallback.import".localized(), systemImage: "square.and.arrow.down")
                    }

                    Button {
                        showExportSheet = true
                    } label: {
                        Label("fallback.export".localized(), systemImage: "square.and.arrow.up")
                    }
                    .disabled(fallbackSettings.virtualModels.isEmpty)
                } label: {
                    Image(systemName: "square.and.arrow.up.on.square")
                }
                .menuStyle(.automatic)
                .menuIndicator(.hidden)

                Button {
                    Task {
                        await viewModel.agentSetupViewModel.loadModels(forceRefresh: true)
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .opacity(viewModel.agentSetupViewModel.isFetchingModels ? 0 : 1)
                        .overlay {
                            if viewModel.agentSetupViewModel.isFetchingModels {
                                ProgressView()
                                    .scaleEffect(0.7)
                            }
                        }
                }
                .help("fallback.refreshModels".localized())
                .disabled(!viewModel.proxyManager.proxyStatus.running || viewModel.agentSetupViewModel.isFetchingModels)

                Button {
                    showAddVirtualModelSheet = true
                } label: {
                    Image(systemName: "plus")
                }
                .help("fallback.addVirtualModel".localized())
                .disabled(!fallbackSettings.isEnabled)
            }
        }
    }

    // MARK: - Global Settings Section

    @ViewBuilder
    private var globalSettingsSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { fallbackSettings.configuration.isEnabled },
                set: { newValue in
                    // Only allow enabling if Bridge Mode is enabled
                    guard isBridgeModeEnabled || !newValue else { return }

                    let oldValue = fallbackSettings.configuration.isEnabled
                    fallbackSettings.configuration.isEnabled = newValue
                    // Show reconfigure alert when toggle changes
                    if oldValue != newValue {
                        showReconfigureAlert = true
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("fallback.enableFallback".localized())
                            .fontWeight(.medium)
                        ExperimentalBadge()
                    }
                    Text("fallback.enableDescription".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            .disabled(!isBridgeModeEnabled)

            // Bridge Mode warning - show when Bridge Mode is disabled
            if !isBridgeModeEnabled {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("fallback.bridgeModeRequired".localized())
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Text("fallback.bridgeModeRequiredDesc".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        } header: {
            Label("fallback.settings".localized(), systemImage: "gearshape")
        }
    }

    // MARK: - Active Route Status Section

    @ViewBuilder
    private var activeRouteStatusSection: some View {
        Section {
            ForEach(fallbackSettings.activeRouteStates, id: \.virtualModelName) { state in
                HStack(spacing: 12) {
                    // Provider icon
                    ProviderIcon(provider: state.currentEntry.provider, size: 20)

                    VStack(alignment: .leading, spacing: 2) {
                        // Virtual model name
                        Text(state.virtualModelName)
                            .font(.subheadline)
                            .fontWeight(.medium)

                        // Current route
                        HStack(spacing: 4) {
                            Text(state.displayString)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            Text("(\(state.progressString))")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }

                    Spacer()

                    // Status indicator
                    HStack(spacing: 4) {
                        Circle()
                            .fill(.orange)
                            .frame(width: 6, height: 6)
                        Text("fallback.routeActive".localized())
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                .padding(.vertical, 4)
            }

            // Clear all button
            Button(role: .destructive) {
                fallbackSettings.clearAllRouteStates()
            } label: {
                Label("fallback.clearRouteStates".localized(), systemImage: "arrow.counterclockwise")
                    .font(.subheadline)
            }
        } header: {
            HStack {
                Label("fallback.activeRoutes".localized(), systemImage: "arrow.triangle.swap")
                Spacer()
                Text("\(fallbackSettings.activeRouteStates.count)")
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.2))
                    .clipShape(Capsule())
            }
        } footer: {
            Text("fallback.activeRoutesFooter".localized())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    // MARK: - Virtual Models Section

    @ViewBuilder
    private var virtualModelsSection: some View {
        Section {
            if fallbackSettings.virtualModels.isEmpty {
                VirtualModelsEmptyState(
                    isEnabled: fallbackSettings.isEnabled,
                    onAdd: {
                        showAddVirtualModelSheet = true
                    }
                )
            } else {
                ForEach(fallbackSettings.virtualModels) { model in
                    VirtualModelRow(
                        model: model,
                        isGlobalEnabled: fallbackSettings.isEnabled,
                        onToggle: {
                            fallbackSettings.toggleVirtualModel(id: model.id)
                        },
                        onEnableAllEntries: {
                            fallbackSettings.enableAllEntries(in: model.id)
                        },
                        onEdit: {
                            editingVirtualModel = model
                        },
                        onEditGroup: {
                            editingGroupModel = model
                        },
                        onDelete: {
                            fallbackSettings.removeVirtualModel(id: model.id)
                        },
                        onAddEntry: {
                            addingEntryToModelId = model.id
                        },
                        onToggleEntry: { entryId in
                            fallbackSettings.toggleFallbackEntry(in: model.id, entryId: entryId)
                        },
                        onToggleEntryTransformToolNames: { entryId in
                            fallbackSettings.toggleFallbackEntryTransformToolNames(in: model.id, entryId: entryId)
                        },
                        onDeleteEntry: { entryId in
                            fallbackSettings.removeFallbackEntry(from: model.id, entryId: entryId)
                        },
                        onMoveEntry: { source, destination in
                            fallbackSettings.moveFallbackEntry(in: model.id, from: source, to: destination)
                        }
                    )
                }
                .onMove { source, destination in
                    fallbackSettings.moveVirtualModel(from: source, to: destination)
                }
            }
        } header: {
            HStack {
                Label("fallback.virtualModels".localized(), systemImage: "arrow.triangle.branch")

                if !fallbackSettings.virtualModels.isEmpty {
                    Spacer()
                    Text("\(fallbackSettings.virtualModels.count)")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.secondary.opacity(0.2))
                        .clipShape(Capsule())
                }
            }
        } footer: {
            Text("fallback.virtualModelsFooter".localized())
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Virtual Models Empty State

struct VirtualModelsEmptyState: View {
    let isEnabled: Bool
    let onAdd: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "arrow.triangle.branch")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)

            VStack(spacing: 4) {
                Text("fallback.noVirtualModels".localized())
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Text("fallback.noVirtualModelsDescription".localized())
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }

            if isEnabled {
                Button {
                    onAdd()
                } label: {
                    Label("fallback.createFirst".localized(), systemImage: "plus.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            } else {
                Text("fallback.enableFirst".localized())
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }
}

// MARK: - Virtual Model Row

struct VirtualModelRow: View {
    let model: VirtualModel
    let isGlobalEnabled: Bool
    let onToggle: () -> Void
    let onEnableAllEntries: () -> Void
    let onEdit: () -> Void
    let onEditGroup: () -> Void
    let onDelete: () -> Void
    let onAddEntry: () -> Void
    let onToggleEntry: (UUID) -> Void
    let onToggleEntryTransformToolNames: (UUID) -> Void
    let onDeleteEntry: (UUID) -> Void
    let onMoveEntry: (IndexSet, Int) -> Void

    @State private var isExpanded = true
    @State private var showDeleteConfirmation = false

    private var isEffectivelyEnabled: Bool {
        isGlobalEnabled && model.isEffectivelyEnabled
    }

    private var showAllEntriesDisabledBadge: Bool {
        !model.fallbackEntries.isEmpty && !model.hasEnabledEntries
    }

    private var toggleIconName: String {
        if showAllEntriesDisabledBadge {
            return "circle"
        }
        return model.isEnabled ? "checkmark.circle.fill" : "circle"
    }

    private var toggleIconColor: Color {
        if showAllEntriesDisabledBadge {
            return .orange // Warning color when all entries disabled
        }
        return isEffectivelyEnabled && isGlobalEnabled ? .green : .secondary
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            // Fallback entries list
            ForEach(model.sortedEntries) { entry in
                FallbackEntryRow(
                    entry: entry,
                    isEnabled: isGlobalEnabled && model.isEnabled,
                    onToggle: {
                        onToggleEntry(entry.id)
                    },
                    onToggleTransformToolNames: {
                        onToggleEntryTransformToolNames(entry.id)
                    },
                    onDelete: {
                        onDeleteEntry(entry.id)
                    }
                )
            }
            .onMove { source, destination in
                onMoveEntry(source, destination)
            }

            // Add entry button
            Button {
                onAddEntry()
            } label: {
                Label("fallback.addEntry".localized(), systemImage: "plus.circle")
                    .font(.subheadline)
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.plain)
            .disabled(!isGlobalEnabled)
            .padding(.leading, 4)
            .padding(.vertical, 4)
        } label: {
            HStack(spacing: 12) {
                // Model name
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(model.name)
                            .fontWeight(.medium)
                            .foregroundStyle(isEffectivelyEnabled ? .primary : .secondary)

                        if !model.isEnabled {
                            Text("fallback.disabled".localized())
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.2))
                                .foregroundStyle(.secondary)
                                .clipShape(Capsule())
                        } else if showAllEntriesDisabledBadge {
                            Text("fallback.allEntriesDisabled".localized())
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.orange.opacity(0.2))
                                .foregroundStyle(.orange)
                                .clipShape(Capsule())
                        }
                    }

                    Text("\(model.fallbackEntries.count) " + "fallback.entries".localized())
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                Spacer()

                // Toggle button
                Button {
                    if showAllEntriesDisabledBadge {
                        onEnableAllEntries()
                    } else {
                        onToggle()
                    }
                } label: {
                    Image(systemName: toggleIconName)
                        .foregroundStyle(toggleIconColor)
                }
                .buttonStyle(.plain)
                .disabled(!isGlobalEnabled)
            }
            .contextMenu {
                Button {
                    onEdit()
                } label: {
                    Label("action.rename".localized(), systemImage: "pencil")
                }

                Button {
                    onEditGroup()
                } label: {
                    Label("fallback.editGroup".localized(), systemImage: "square.and.pencil")
                }

                Button {
                    onToggle()
                } label: {
                    Label(model.isEnabled ? "fallback.disable".localized() : "fallback.enable".localized(),
                          systemImage: model.isEnabled ? "xmark.circle" : "checkmark.circle")
                }

                Divider()

                Button(role: .destructive) {
                    showDeleteConfirmation = true
                } label: {
                    Label("action.delete".localized(), systemImage: "trash")
                }
            }
        }
        .confirmationDialog("fallback.deleteConfirm".localized(), isPresented: $showDeleteConfirmation) {
            Button("action.delete".localized(), role: .destructive) {
                onDelete()
            }
            Button("action.cancel".localized(), role: .cancel) {}
        } message: {
            Text("fallback.deleteMessage".localized())
        }
    }
}

// MARK: - Fallback Entry Row

struct FallbackEntryRow: View {
    let entry: FallbackEntry
    let isEnabled: Bool
    let onToggle: () -> Void
    let onToggleTransformToolNames: () -> Void
    let onDelete: () -> Void

    @State private var showDeleteConfirmation = false

    private var isEntryEffectivelyEnabled: Bool {
        isEnabled && entry.isEnabled
    }

    var body: some View {
        HStack(spacing: 12) {
            // Priority badge
            Text("\(entry.priority)")
                .font(.caption.bold())
                .frame(width: 20, height: 20)
                .background(isEntryEffectivelyEnabled ? entry.provider.color.opacity(0.2) : Color.secondary.opacity(0.1))
                .foregroundStyle(isEntryEffectivelyEnabled ? entry.provider.color : .secondary)
                .clipShape(Circle())

            // Provider icon
            ProviderIcon(provider: entry.provider, size: 24)
                .opacity(isEntryEffectivelyEnabled ? 1 : 0.5)

            // Entry info
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(entry.provider.displayName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(isEntryEffectivelyEnabled ? .primary : .secondary)

                    if !entry.isEnabled {
                        Text("fallback.disabled".localized())
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2))
                            .foregroundStyle(.secondary)
                            .clipShape(Capsule())
                    }

                    if entry.transformToolNames {
                        Text("fallback.transformToolNames".localized())
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.2))
                            .foregroundStyle(.blue)
                            .clipShape(Capsule())
                            .help("fallback.transformToolNamesHelp".localized())
                    }
                }

                Text(entry.modelId)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }

            Spacer()

            // Toggle button
            Button {
                onToggle()
            } label: {
                Image(systemName: entry.isEnabled ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(entry.isEnabled && isEnabled ? .green : .secondary)
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)

            // Transform Tool Names toggle button
            Button {
                onToggleTransformToolNames()
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .foregroundStyle(entry.transformToolNames ? .blue : .secondary)
            }
            .buttonStyle(.plain)
            .help("fallback.transformToolNamesHelp".localized())

            // Delete button
            Button {
                showDeleteConfirmation = true
            } label: {
                Image(systemName: "minus.circle.fill")
                    .foregroundStyle(.red.opacity(0.7))
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 4)
        .padding(.leading, 8)
        .contextMenu {
            Button {
                onToggle()
            } label: {
                Label(entry.isEnabled ? "fallback.disableEntry".localized() : "fallback.enableEntry".localized(),
                      systemImage: entry.isEnabled ? "xmark.circle" : "checkmark.circle")
            }

            Button {
                onToggleTransformToolNames()
            } label: {
                Label(
                    entry.transformToolNames ? "fallback.disableTransformToolNames".localized() : "fallback.enableTransformToolNames".localized(),
                    systemImage: "arrow.left.arrow.right"
                )
            }

            Divider()

            Button(role: .destructive) {
                showDeleteConfirmation = true
            } label: {
                Label("action.delete".localized(), systemImage: "trash")
            }
        }
        .confirmationDialog("fallback.deleteEntryConfirm".localized(), isPresented: $showDeleteConfirmation) {
            Button("action.delete".localized(), role: .destructive) {
                onDelete()
            }
            Button("action.cancel".localized(), role: .cancel) {}
        }
    }
}

// MARK: - Sheet Builder Extensions

extension FallbackScreen {
    /// Builds the AddFallbackEntrySheet for a given model ID
    /// Extracted to reduce body complexity for Swift compiler
    @ViewBuilder
    private func addFallbackEntrySheet(for modelId: UUID) -> some View {
        let virtualModel = fallbackSettings.virtualModels.first(where: { $0.id == modelId })
        AddFallbackEntrySheet(
            virtualModelId: modelId,
            virtualModelName: virtualModel?.name ?? "",
            existingEntries: virtualModel?.fallbackEntries ?? [],
            availableModels: availableModels,
            onAdd: { (provider: AIProvider, modelName: String, transformToolNames: Bool) in
                fallbackSettings.addFallbackEntry(to: modelId, provider: provider, modelName: modelName, transformToolNames: transformToolNames)
            },
            onDismiss: {
                addingEntryToModelId = nil
            }
        )
    }
    
    /// Builds the EditVirtualModelSheet for a given model
    /// Extracted to reduce body complexity for Swift compiler
    @ViewBuilder
    private func editVirtualModelSheet(for model: VirtualModel) -> some View {
        EditVirtualModelSheet(
            virtualModelId: model.id,
            virtualModelName: model.name,
            availableModels: availableModels,
            getEntries: {
                fallbackSettings.virtualModels.first(where: { $0.id == model.id })?.fallbackEntries ?? []
            },
            onAddEntry: { (provider: AIProvider, modelName: String, transformToolNames: Bool) in
                fallbackSettings.addFallbackEntry(to: model.id, provider: provider, modelName: modelName, transformToolNames: transformToolNames)
            },
            onToggleEntry: { entryId in
                fallbackSettings.toggleFallbackEntry(in: model.id, entryId: entryId)
            },
            onToggleEntryTransformToolNames: { entryId in
                fallbackSettings.toggleFallbackEntryTransformToolNames(in: model.id, entryId: entryId)
            },
            onSetEntriesEnabled: { entryIds, enabled in
                fallbackSettings.setFallbackEntriesEnabled(in: model.id, entryIds: entryIds, enabled: enabled)
            },
            onSetEntriesTransformToolNames: { entryIds, enabled in
                fallbackSettings.setFallbackEntriesTransformToolNames(in: model.id, entryIds: entryIds, enabled: enabled)
            },
            onDeleteEntries: { entryIds in
                for entryId in entryIds {
                    fallbackSettings.removeFallbackEntry(from: model.id, entryId: entryId)
                }
            },
            onMoveEntry: { source, destination in
                fallbackSettings.moveFallbackEntry(in: model.id, from: source, to: destination)
            },
            onDismiss: {
                editingGroupModel = nil
            }
        )
    }
}

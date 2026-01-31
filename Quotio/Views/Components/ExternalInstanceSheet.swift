//
//  ExternalInstanceSheet.swift
//  Quotio - External CLIProxyAPI Instance Handling
//

import SwiftUI

enum ExternalInstanceAction: Sendable {
    case takeover
    case trustWithKey(String)
    case useAlternatePort(UInt16)
    case quotaOnlyMode
}

struct ExternalInstanceSheet: View {
    let instance: DiscoveredInstance
    let suggestedAlternatePort: UInt16?
    let onAction: (ExternalInstanceAction) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var isProcessing = false
    @State private var selectedAction: ExternalInstanceAction?
    @State private var showKeyInput = false
    @State private var externalKey = ""
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
                .background(Color(nsColor: .windowBackgroundColor))
            
            Divider()
            
            ScrollView {
                VStack(spacing: 24) {
                    instanceInfoSection
                    actionOptionsSection
                    
                    if showKeyInput {
                        keyInputSection
                    }
                }
                .padding(24)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            footerView
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 500, height: 480)
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.blue.opacity(0.2), .purple.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    )
                
                Image(systemName: "link.badge.plus")
                    .font(.system(size: 22))
                    .foregroundStyle(.blue)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("externalInstance.title".localized())
                    .font(.system(size: 18, weight: .semibold))
                
                Text(String(format: "externalInstance.subtitle".localized(), instance.port))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary.opacity(0.8))
            }
            .buttonStyle(.plain)
            .disabled(isProcessing)
        }
        .padding(20)
    }
    
    // MARK: - Instance Info
    
    private var instanceInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("externalInstance.info".localized(), systemImage: "server.rack")
                .font(.headline)
            
            VStack(spacing: 0) {
                infoRow(label: "externalInstance.port".localized(), value: String(instance.port), systemImage: "network")
                Divider().padding(.leading, 36)
                infoRow(label: "externalInstance.pid".localized(), value: String(instance.pid), systemImage: "number")
                Divider().padding(.leading, 36)
                infoRow(label: "externalInstance.managedBy".localized(), value: instance.managedBy.displayName, systemImage: "gearshape.2")
                
                if let path = instance.executablePath {
                    Divider().padding(.leading, 36)
                    infoRow(label: "externalInstance.path".localized(), value: path, systemImage: "folder")
                }
                
                Divider().padding(.leading, 36)
                
                HStack(spacing: 12) {
                    Image(systemName: instance.isResponding ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(instance.isResponding ? .green : .red)
                        .frame(width: 24)
                    
                    Text(instance.isResponding ? "externalInstance.responding".localized() : "externalInstance.notResponding".localized())
                        .font(.subheadline)
                        .foregroundStyle(instance.isResponding ? .green : .red)
                    
                    Spacer()
                    
                    if !instance.isKeyCompatible {
                        Text("externalInstance.keyMismatch".localized())
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.1))
                            .foregroundStyle(.orange)
                            .clipShape(Capsule())
                    }
                }
                .padding(12)
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }
    
    private func infoRow(label: String, value: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            Spacer()
            
            Text(value)
                .font(.system(.subheadline, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(12)
    }
    
    // MARK: - Action Options
    
    private var actionOptionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("externalInstance.actions".localized(), systemImage: "list.bullet.rectangle")
                .font(.headline)
            
            VStack(spacing: 8) {
                actionButton(
                    title: "externalInstance.action.takeover".localized(),
                    description: "externalInstance.action.takeover.desc".localized(),
                    systemImage: "arrow.triangle.2.circlepath",
                    color: .red
                ) {
                    handleAction(.takeover)
                }
                
                actionButton(
                    title: "externalInstance.action.trust".localized(),
                    description: "externalInstance.action.trust.desc".localized(),
                    systemImage: "key.fill",
                    color: .blue
                ) {
                    withAnimation { showKeyInput.toggle() }
                }
                
                if let altPort = suggestedAlternatePort {
                    actionButton(
                        title: String(format: "externalInstance.action.usePort".localized(), altPort),
                        description: "externalInstance.action.usePort.desc".localized(),
                        systemImage: "arrow.right.circle",
                        color: .purple
                    ) {
                        handleAction(.useAlternatePort(altPort))
                    }
                }
                
                actionButton(
                    title: "externalInstance.action.quotaOnly".localized(),
                    description: "externalInstance.action.quotaOnly.desc".localized(),
                    systemImage: "chart.bar.xaxis",
                    color: .orange
                ) {
                    handleAction(.quotaOnlyMode)
                }
            }
        }
    }
    
    private func actionButton(
        title: String,
        description: String,
        systemImage: String,
        color: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 28)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isProcessing)
    }
    
    // MARK: - Key Input Section
    
    private var keyInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("externalInstance.enterKey".localized(), systemImage: "key.horizontal")
                .font(.headline)
            
            VStack(spacing: 12) {
                SecureField("externalInstance.keyPlaceholder".localized(), text: $externalKey)
                    .textFieldStyle(.roundedBorder)
                
                HStack {
                    Button("action.cancel".localized()) {
                        withAnimation {
                            showKeyInput = false
                            externalKey = ""
                        }
                    }
                    .keyboardShortcut(.cancelAction)
                    
                    Spacer()
                    
                    Button("externalInstance.action.connect".localized()) {
                        handleAction(.trustWithKey(externalKey))
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(externalKey.isEmpty)
                }
            }
            .padding(16)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.blue.opacity(0.3), lineWidth: 1)
            )
        }
    }
    
    // MARK: - Footer
    
    private var footerView: some View {
        HStack {
            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(.caption)
                Text("externalInstance.hint".localized())
                    .font(.caption)
            }
            .foregroundStyle(.secondary)
            
            Spacer()
            
            Button("action.cancel".localized()) {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .disabled(isProcessing)
        }
        .padding(20)
    }
    
    // MARK: - Actions
    
    private func handleAction(_ action: ExternalInstanceAction) {
        selectedAction = action
        isProcessing = true
        
        onAction(action)
        dismiss()
    }
}

#Preview {
    ExternalInstanceSheet(
        instance: DiscoveredInstance(
            port: 8417,
            pid: 12345,
            executablePath: "/opt/homebrew/bin/CLIProxyAPI",
            managedBy: .homebrew,
            isResponding: true,
            isKeyCompatible: false
        ),
        suggestedAlternatePort: 8418,
        onAction: { _ in }
    )
}

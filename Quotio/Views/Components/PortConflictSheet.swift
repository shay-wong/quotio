//
//  PortConflictSheet.swift
//  Quotio - Port Conflict Resolution UI
//

import SwiftUI
import AppKit

struct PortConflictSheet: View {
    let conflict: PortConflict
    let onResolution: (ConflictResolution) -> Void
    
    @Environment(\.dismiss) private var dismiss
    @State private var isProcessing = false
    @State private var selectedResolution: ConflictResolution?
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
                .background(Color(nsColor: .windowBackgroundColor))
            
            Divider()
            
            ScrollView {
                VStack(spacing: 24) {
                    conflictInfoSection
                    resolutionOptionsSection
                }
                .padding(24)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            footerView
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 480, height: 400)
    }
    
    // MARK: - Header
    
    private var headerView: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.orange.opacity(0.2), .red.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    )
                
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.orange)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("conflict.title".localized())
                    .font(.system(size: 18, weight: .semibold))
                
                Text(String(format: "conflict.subtitle".localized(), conflict.port))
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
    
    // MARK: - Conflict Info
    
    private var conflictInfoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("conflict.processInfo".localized(), systemImage: "gearshape.2")
                .font(.headline)
            
            VStack(spacing: 0) {
                infoRow(
                    label: "conflict.processName".localized(),
                    value: conflict.occupyingProcess.name,
                    systemImage: "app"
                )
                
                Divider().padding(.leading, 36)
                
                infoRow(
                    label: "conflict.pid".localized(),
                    value: String(conflict.occupyingProcess.pid),
                    systemImage: "number"
                )
                
                if let path = conflict.occupyingProcess.executablePath {
                    Divider().padding(.leading, 36)
                    
                    infoRow(
                        label: "conflict.path".localized(),
                        value: path,
                        systemImage: "folder"
                    )
                }
                
                if conflict.isCliProxyApiConflict {
                    Divider().padding(.leading, 36)
                    
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(.green)
                            .frame(width: 24)
                        
                        Text("conflict.isCliProxyApi".localized())
                            .font(.subheadline)
                            .foregroundStyle(.green)
                        
                        Spacer()
                        
                        Text(conflict.occupyingProcess.managedBy.displayName)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.1))
                            .clipShape(Capsule())
                    }
                    .padding(12)
                }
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
    
    // MARK: - Resolution Options
    
    private var resolutionOptionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("conflict.resolutions".localized(), systemImage: "wrench.and.screwdriver")
                .font(.headline)
            
            VStack(spacing: 8) {
                ForEach(conflict.suggestedResolutions, id: \.self) { resolution in
                    resolutionButton(resolution)
                }
            }
        }
    }
    
    private func resolutionButton(_ resolution: ConflictResolution) -> some View {
        Button {
            handleResolution(resolution)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: resolution.systemImage)
                    .font(.title3)
                    .foregroundStyle(colorForResolution(resolution))
                    .frame(width: 28)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text(resolution.displayText)
                        .font(.subheadline)
                        .fontWeight(.medium)
                    
                    Text(descriptionForResolution(resolution))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                if isProcessing && selectedResolution == resolution {
                    ProgressView()
                        .scaleEffect(0.7)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(12)
            .background(Color(nsColor: .windowBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(
                        selectedResolution == resolution ? colorForResolution(resolution).opacity(0.5) : Color.primary.opacity(0.08),
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(isProcessing)
    }
    
    private func colorForResolution(_ resolution: ConflictResolution) -> Color {
        switch resolution {
        case .killProcess: return .red
        case .useAlternatePort: return .blue
        case .attachToExisting: return .green
        case .quotaOnlyMode: return .orange
        }
    }
    
    private func descriptionForResolution(_ resolution: ConflictResolution) -> String {
        switch resolution {
        case .killProcess:
            return "conflict.resolution.kill.desc".localized()
        case .useAlternatePort(let port):
            return String(format: "conflict.resolution.usePort.desc".localized(), port)
        case .attachToExisting:
            return "conflict.resolution.attach.desc".localized()
        case .quotaOnlyMode:
            return "conflict.resolution.quotaOnly.desc".localized()
        }
    }
    
    // MARK: - Footer
    
    private var footerView: some View {
        HStack {
            if conflict.isCliProxyApiConflict {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .font(.caption)
                    Text("conflict.hint.cliProxy".localized())
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
            }
            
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
    
    private func handleResolution(_ resolution: ConflictResolution) {
        selectedResolution = resolution
        isProcessing = true
        
        onResolution(resolution)
        dismiss()
    }
}

#Preview {
    PortConflictSheet(
        conflict: PortConflict(
            port: 8317,
            occupyingProcess: PortOccupyingProcess(
                pid: 12345,
                name: "CLIProxyAPI",
                executablePath: "/opt/homebrew/bin/CLIProxyAPI"
            ),
            suggestedResolutions: [
                .attachToExisting,
                .killProcess(pid: 12345, processName: "CLIProxyAPI"),
                .useAlternatePort(suggestedPort: 8318),
                .quotaOnlyMode
            ]
        ),
        onResolution: { _ in }
    )
}

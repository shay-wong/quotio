import SwiftUI
import UniformTypeIdentifiers

struct AntigravityImportSheet: View {
    @Environment(QuotaViewModel.self) private var viewModel
    let onDismiss: () -> Void
    
    @State private var inputText = ""
    @State private var isImporting = false
    @State private var importSummary: ImportSummary?
    @State private var errorMessage: String?
    @FocusState private var isTextEditorFocused: Bool
    
    private let importService = AntigravityTokenImportService()
    
    var body: some View {
        VStack(spacing: 24) {
            headerSection
            
            if let summary = importSummary {
                resultsSection(summary)
            } else {
                inputSection
            }
            
            actionsSection
        }
        .padding(32)
        .frame(width: 560)
        .onAppear {
            isTextEditorFocused = true
        }
    }
    
    private var headerSection: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.1))
                    .frame(width: 80, height: 80)
                
                Image(systemName: "arrow.down.doc")
                    .font(.system(size: 40))
                    .foregroundStyle(.orange)
            }
            
            VStack(spacing: 4) {
                Text("antigravity.import.title".localized())
                    .font(.title2)
                    .fontWeight(.bold)
                
                Text("antigravity.import.description".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }
    
    private var inputSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("JSON / Text")
                    .font(.subheadline)
                    .fontWeight(.bold)
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                Button {
                    importFromFile()
                } label: {
                    Label("fallback.browseFile".localized(), systemImage: "doc.badge.plus")
                        .font(.caption)
                        .fontWeight(.medium)
                }
                .buttonStyle(.link)
                .disabled(isImporting)
            }
            
            ZStack {
                TextEditor(text: $inputText)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 220)
                    .scrollContentBackground(.hidden)
                    .padding(12)
                    .focused($isTextEditorFocused)
                    .disabled(isImporting)
                
                if isImporting {
                    ProgressView("antigravity.import.importing".localized())
                        .controlSize(.large)
                        .padding()
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .background(Color(.controlBackgroundColor))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
            )
            
            if let error = errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(error)
                }
                .font(.caption)
                .foregroundStyle(.red)
                .padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private func resultsSection(_ summary: ImportSummary) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                StatBadge(
                    count: summary.imported,
                    label: "antigravity.import.result.imported".localized(),
                    color: .green,
                    icon: "checkmark.circle.fill"
                )
                
                StatBadge(
                    count: summary.failed,
                    label: "antigravity.import.result.failed".localized(),
                    color: .red,
                    icon: "xmark.circle.fill"
                )
                
                StatBadge(
                    count: summary.duplicates,
                    label: "antigravity.import.result.duplicates".localized(),
                    color: .orange,
                    icon: "arrow.triangle.2.circlepath.circle.fill"
                )
            }
            .padding(.bottom, 8)
            
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(summary.results, id: \.email) { result in
                        HStack(alignment: .firstTextBaseline) {
                            Image(systemName: result.statusIcon)
                                .foregroundStyle(result.statusColor)
                                .font(.caption)
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.email)
                                    .font(.system(.body, design: .monospaced))
                                    .fontWeight(.medium)
                                
                                if let message = result.error {
                                    Text(message.localized())
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            
                            Spacer()
                            
                            Text(result.statusLabel)
                                .font(.caption)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(result.statusColor.opacity(0.1))
                                .foregroundStyle(result.statusColor)
                                .clipShape(Capsule())
                        }
                        .padding(12)
                        .background(Color(.controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.secondary.opacity(0.1), lineWidth: 1)
            )
        }
    }
    
    private var actionsSection: some View {
        HStack(spacing: 12) {
            if importSummary == nil {
                Button("action.cancel".localized()) {
                    onDismiss()
                }
                .buttonStyle(.bordered)
                .disabled(isImporting)
                
                Spacer()
                
                Button("antigravity.import.action".localized()) {
                    Task {
                        await performImport()
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting)
            } else {
                Spacer()
                
                Button("action.done".localized()) {
                    onDismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
    
    private func performImport() async {
        isImporting = true
        errorMessage = nil
        
        defer { isImporting = false }
        
        let existingEmails = Set(viewModel.authFiles
            .filter { $0.providerType == .antigravity }
            .compactMap { $0.email })
            
        let summary = await importService.importTokens(from: inputText, existingEmails: existingEmails)
        importSummary = summary
        
        if summary.imported > 0 {
            await viewModel.refreshAllQuotas()
        }
    }
    
    private func importFromFile() {
        let openPanel = NSOpenPanel()
        openPanel.allowedContentTypes = [.json, .plainText]
        openPanel.allowsMultipleSelection = false
        openPanel.canChooseDirectories = false
        openPanel.canChooseFiles = true
        openPanel.title = "fallback.browseFile".localized()
        
        if openPanel.runModal() == .OK, let url = openPanel.url {
            do {
                let content = try String(contentsOf: url, encoding: .utf8)
                inputText = content
                errorMessage = nil
            } catch {
                errorMessage = "fallback.importError".localized()
            }
        }
    }
}

private struct StatBadge: View {
    let count: Int
    let label: String
    let color: Color
    let icon: String
    
    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                Text("\(count)")
                    .font(.title2)
                    .fontWeight(.bold)
            }
            .foregroundStyle(color)
            
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(color.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private extension TokenImportResult {
    var statusIcon: String {
        if success { return "checkmark.circle.fill" }
        if let error = error, error.contains("antigravity.import.error.duplicate") {
            return "arrow.triangle.2.circlepath.circle.fill"
        }
        return "exclamationmark.triangle.fill"
    }
    
    var statusColor: Color {
        if success { return .green }
        if let error = error, error.contains("antigravity.import.error.duplicate") {
            return .orange
        }
        return .red
    }
    
    var statusLabel: String {
        if success { return "Success" }
        if let error = error, error.contains("antigravity.import.error.duplicate") {
            return "Duplicate"
        }
        return "Failed"
    }
}

extension TokenImportResult: Identifiable {
    var id: String { email }
}

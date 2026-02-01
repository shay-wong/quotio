//
//  StatsRequestLogs.swift
//  Quotio
//

import SwiftUI

struct StatsRequestLogs: View {
    let logs: [RequestLog]
    @State private var selectedLog: RequestLog?
    
    var body: some View {
        GroupBox {
            if logs.isEmpty {
                emptyState
            } else {
                logsList
            }
        } label: {
            HStack {
                Text("stats.recentRequests".localized())
                    .font(.headline)
                Spacer()
                Text("\(logs.count) " + "stats.requests".localized())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noRequests".localized(),
            systemImage: "arrow.left.arrow.right",
            description: Text("stats.noRequestsDescription".localized())
        )
        .frame(height: 150)
    }
    
    private var logsList: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(logs) { log in
                    StatsLogRow(log: log, isSelected: selectedLog?.id == log.id)
                        .onTapGesture {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                selectedLog = selectedLog?.id == log.id ? nil : log
                            }
                        }
                }
            }
        }
        .frame(maxHeight: 300)
    }
}

private struct StatsLogRow: View {
    let log: RequestLog
    let isSelected: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            mainRow
            if isSelected {
                detailsRow
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor.opacity(0.1) : Color.clear)
        .contentShape(Rectangle())
    }
    
    private var mainRow: some View {
        HStack(spacing: 8) {
            statusIndicator
            timestampView
            providerView
            modelView
            Spacer()
            tokensView
            durationView
        }
    }
    
    private var statusIndicator: some View {
        Circle()
            .fill(log.isSuccess ? Color.green : Color.red)
            .frame(width: 6, height: 6)
    }
    
    private var timestampView: some View {
        Text(log.timestamp, style: .time)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
    }
    
    @ViewBuilder
    private var providerView: some View {
        if let provider = log.resolvedProvider ?? log.provider {
            let displayName = AIProvider(rawValue: provider)?.displayName ?? provider
            let color = AIProvider(rawValue: provider)?.color ?? .gray
            
            Text(displayName)
                .font(.caption2.weight(.medium))
                .foregroundStyle(color)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(color.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
    }
    
    @ViewBuilder
    private var modelView: some View {
        if let model = log.resolvedModel ?? log.model {
            Text(model)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
    
    @ViewBuilder
    private var tokensView: some View {
        if let tokens = log.totalTokens, tokens > 0 {
            Text("\(tokens.formattedCompact) tokens")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
    
    @ViewBuilder
    private var durationView: some View {
        Text("\(log.durationMs)ms")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.tertiary)
    }
    
    private var detailsRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            if log.hasFallbackRoute {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.caption2)
                    Text("stats.fallbackUsed".localized())
                        .font(.caption2)
                }
                .foregroundStyle(.orange)
            }
            
            if let error = log.errorMessage {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
            
            HStack(spacing: 12) {
                if let input = log.inputTokens {
                    Label("\(input)", systemImage: "arrow.up")
                        .font(.caption2)
                        .foregroundStyle(.blue)
                }
                if let output = log.outputTokens {
                    Label("\(output)", systemImage: "arrow.down")
                        .font(.caption2)
                        .foregroundStyle(.green)
                }
                if log.requestSize > 0 {
                    Label(ByteCountFormatter.string(fromByteCount: Int64(log.requestSize), countStyle: .file), systemImage: "doc.text")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.leading, 14)
        .padding(.top, 4)
    }
}

#Preview {
    StatsRequestLogs(logs: [])
        .frame(width: 600, height: 400)
        .padding()
}

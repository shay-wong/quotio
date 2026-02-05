//
//  FailureAnalysisView.swift
//  Quotio
//
//  Created on 2026-02-06.
//

import SwiftUI

struct FailureAnalysisView: View {
    let data: [FailureStatsItem]
    @State private var expandedItemId: String?
    
    var body: some View {
        GroupBox {
            if data.isEmpty {
                emptyState
            } else {
                tableContent
            }
        } label: {
            StatsTableHeader(
                title: "stats.failureAnalysis".localized(),
                subtitle: "Error tracking by channel"
            )
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noFailures".localized(),
            systemImage: "checkmark.circle",
            description: Text("stats.noFailuresDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var tableContent: some View {
        VStack(spacing: 0) {
            // Column Headers
            HStack(spacing: 12) {
                Text("") // Chevron
                    .frame(width: 20)
                
                Text("Channel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 100, alignment: .leading)
                
                Text("Main Models")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Text("Failures")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 60, alignment: .trailing)
                
                Text("Last")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 60, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
            
            Divider()
            
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(data) { item in
                        FailureStatsRow(
                            item: item,
                            isExpanded: Binding(
                                get: { expandedItemId == item.id },
                                set: { isExpanded in
                                    withAnimation(.snappy) {
                                        expandedItemId = isExpanded ? item.id : nil
                                    }
                                }
                            )
                        )
                        Divider()
                    }
                }
            }
            .frame(height: 300)
        }
        .padding(.top, 8)
    }
}

private struct FailureStatsRow: View {
    let item: FailureStatsItem
    @Binding var isExpanded: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Main Row
            Button(action: { isExpanded.toggle() }) {
                HStack(spacing: 12) {
                    // Chevron
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 20)
                    
                    // Channel Info
                    HStack(spacing: 8) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 8, height: 8)
                        
                        Text(item.displayName)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.primary)
                    }
                    .frame(width: 100, alignment: .leading)
                    
                    // Main Models Summary (Top 2 + N)
                    modelSummary
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    // Failures Count
                    Text("\(item.failedCount)")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.red)
                        .frame(width: 60, alignment: .trailing)
                    
                    // Last Time
                    if let lastTime = item.lastFailTime {
                        Text(lastTime, style: .relative)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)
                    } else {
                        Text("-")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .trailing)
                    }
                }
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .background(isExpanded ? Color.red.opacity(0.05) : Color.clear)
            
            // Expanded Details
            if isExpanded {
                VStack(spacing: 0) {
                    // Detail Header
                    HStack(spacing: 12) {
                        Text("Model")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 32)
                        
                        Text("Errors")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        
                        Text("Count")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .trailing)
                        
                        Text("Time")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .trailing)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 12)
                    .background(Color.secondary.opacity(0.03))
                    
                    Divider()
                    
                    // Detail Rows
                    ForEach(item.topFailedModels) { detail in
                        HStack(spacing: 12) {
                            Text(detail.model)
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 32)
                            
                            // Most recent error message
                            Text(detail.recentErrors.first ?? "-")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            
                            Text("\(detail.failedCount)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.red)
                                .frame(width: 50, alignment: .trailing)
                            
                            if let lastTime = detail.lastFailTime {
                                Text(lastTime, style: .relative)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 50, alignment: .trailing)
                            } else {
                                Text("-")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 50, alignment: .trailing)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 12)
                        .background(Color.secondary.opacity(0.05))
                    }
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }
    
    private var modelSummary: some View {
        HStack(spacing: 4) {
            let topModels = item.topFailedModels.prefix(2)
            ForEach(topModels) { detail in
                Text(detail.model)
                    .font(.caption2)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            
            if item.topFailedModels.count > 2 {
                Text("+\(item.topFailedModels.count - 2)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

#Preview {
    FailureAnalysisView(data: [])
        .frame(width: 600, height: 400)
        .padding()
}

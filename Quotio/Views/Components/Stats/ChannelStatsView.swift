//
//  ChannelStatsView.swift
//  Quotio
//
//  Created on 2026-02-06.
//

import SwiftUI

struct ChannelStatsView: View {
    let data: [ChannelStatsItem]
    @State private var expandedItemId: String?
    
    // Callback for model actions (e.g. disable) - optional to maintain backward compatibility
    var onModelAction: ((String, String) -> Void)? = nil
    
    var body: some View {
        GroupBox {
            if data.isEmpty {
                emptyState
            } else {
                tableContent
            }
        } label: {
            StatsTableHeader(
                title: "stats.channelStats".localized(),
                subtitle: "Request performance by provider"
            )
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noData".localized(),
            systemImage: "server.rack",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var tableContent: some View {
        VStack(spacing: 0) {
            // Column Headers
            HStack(spacing: 12) {
                Text("") // Chevron placeholder
                    .frame(width: 20)
                
                Text("Channel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Text("Requests")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 70, alignment: .trailing)
                
                Text("Rate")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 60, alignment: .trailing)
                
                Text("Recent")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(width: 60, alignment: .center)
                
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
                        ChannelStatsRow(
                            item: item,
                            isExpanded: Binding(
                                get: { expandedItemId == item.id },
                                set: { isExpanded in
                                    withAnimation(.snappy) {
                                        expandedItemId = isExpanded ? item.id : nil
                                    }
                                }
                            ),
                            onModelAction: onModelAction
                        )
                        Divider()
                    }
                }
            }
            .frame(height: 300) // Fixed height for scrolling
        }
        .padding(.top, 8)
    }
}

private struct ChannelStatsRow: View {
    let item: ChannelStatsItem
    @Binding var isExpanded: Bool
    var onModelAction: ((String, String) -> Void)?
    
    var body: some View {
        VStack(spacing: 0) {
            // Main Row
            Button(action: { isExpanded.toggle() }) {
                HStack(spacing: 12) {
                    // Expansion Chevron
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
                    .frame(maxWidth: .infinity, alignment: .leading)
                    
                    // Requests
                    Text("\(item.totalRequests)")
                        .font(.system(size: 13, design: .monospaced))
                        .foregroundStyle(.primary)
                        .frame(width: 70, alignment: .trailing)
                    
                    // Success Rate Badge
                    SuccessRateBadge(rate: item.successRate / 100.0) // Convert 0-100 to 0.0-1.0
                        .frame(width: 60, alignment: .trailing)
                    
                    // Status Bars (Approximation based on rate)
                    StatusBarsView(states: generateStatusApproximation(rate: item.successRate), limit: 10)
                        .frame(width: 60, alignment: .center)
                    
                    // Last Time
                    if let lastTime = item.lastRequestTime {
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
            .background(isExpanded ? Color.secondary.opacity(0.05) : Color.clear)
            
            // Expanded Details
            if isExpanded {
                VStack(spacing: 0) {
                    // Detail Header
                    HStack(spacing: 12) {
                        Text("Model Breakdown")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 32) // Indent
                        
                        Text("Reqs")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .trailing)
                        
                        Text("Rate")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .trailing)
                        
                        Text("Status")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .center)
                        
                        Text("Time")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 50, alignment: .trailing)
                        
                        Text("Action")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, alignment: .center)
                    }
                    .padding(.vertical, 6)
                    .padding(.horizontal, 12)
                    .background(Color.secondary.opacity(0.03))
                    
                    Divider()
                    
                    // Detail Rows
                    ForEach(item.modelDetails) { detail in
                        HStack(spacing: 12) {
                            Text(detail.model)
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, 32)
                            
                            Text("\(detail.totalRequests)")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 50, alignment: .trailing)
                            
                            Text(String(format: "%.0f%%", detail.successRate))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(colorForRate(detail.successRate))
                                .frame(width: 50, alignment: .trailing)
                            
                            StatusBarsView(states: generateStatusApproximation(rate: detail.successRate), limit: 8)
                                .frame(width: 50, alignment: .center)
                            
                            if let lastTime = detail.lastRequestTime {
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
                            
                            StatsActionButton(icon: "nosign") {
                                onModelAction?(item.provider, detail.model)
                            }
                            .frame(width: 30, alignment: .center)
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
    
    // Helper to generate fake status bars based on success rate
    // Since we don't have the actual history in the model, we visualize the rate
    private func generateStatusApproximation(rate: Double) -> [Bool] {
        let total = 10
        let successCount = Int((rate / 100.0) * Double(total))
        return Array(repeating: true, count: successCount) + Array(repeating: false, count: total - successCount)
    }
    
    private func colorForRate(_ rate: Double) -> Color {
        if rate >= 95 { return .green }
        if rate >= 80 { return .orange }
        return .red
    }
}

#Preview {
    ChannelStatsView(data: [])
        .frame(width: 600, height: 400)
        .padding()
}

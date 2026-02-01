//
//  ChannelStatsView.swift
//  Quotio
//

import SwiftUI

struct ChannelStatsView: View {
    let data: [ChannelStatsItem]
    
    var body: some View {
        GroupBox {
            if data.isEmpty {
                emptyState
            } else {
                tableContent
            }
        } label: {
            Text("stats.channelStats".localized())
                .font(.headline)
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
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(data) { item in
                    ChannelRow(item: item)
                    if item.id != data.last?.id {
                        Divider()
                    }
                }
            }
        }
        .frame(maxHeight: 250)
    }
}

private struct ChannelRow: View {
    let item: ChannelStatsItem
    @State private var isExpanded = false
    
    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            modelDetailsList
        } label: {
            channelHeader
        }
        .padding(.vertical, 4)
    }
    
    private var channelHeader: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(item.color)
                .frame(width: 8, height: 8)
            
            Text(item.displayName)
                .font(.subheadline.weight(.medium))
                .frame(width: 100, alignment: .leading)
            
            Spacer()
            
            Text("\(item.totalRequests)")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            
            SuccessRateBadge(rate: item.successRate)
            
            if let lastTime = item.lastRequestTime {
                Text(lastTime, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 80, alignment: .trailing)
            }
        }
    }
    
    private var modelDetailsList: some View {
        VStack(spacing: 2) {
            ForEach(item.modelDetails.prefix(5)) { detail in
                ModelDetailRow(detail: detail)
            }
        }
        .padding(.leading, 20)
        .padding(.vertical, 4)
    }
}

private struct ModelDetailRow: View {
    let detail: ChannelModelDetail
    
    var body: some View {
        HStack(spacing: 8) {
            Text(detail.model)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            HStack(spacing: 4) {
                Text("\(detail.totalRequests)")
                    .font(.caption.monospacedDigit())
                
                Text("(\(detail.successfulRequests)/\(detail.failedRequests))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            
            SuccessRateBadge(rate: detail.successRate, compact: true)
        }
        .padding(.vertical, 2)
    }
}

private struct SuccessRateBadge: View {
    let rate: Double
    var compact: Bool = false
    
    var body: some View {
        Text(String(format: compact ? "%.0f%%" : "%.1f%%", rate))
            .font(compact ? .caption2.monospacedDigit() : .caption.monospacedDigit())
            .foregroundStyle(rateColor)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(rateColor.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
    
    private var rateColor: Color {
        if rate >= 95 { return .green }
        if rate >= 80 { return .yellow }
        return .red
    }
}

#Preview {
    ChannelStatsView(data: [])
        .frame(width: 500, height: 400)
        .padding()
}

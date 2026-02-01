//
//  StatsKPICards.swift
//  Quotio - KPI Indicator Cards
//

import SwiftUI

struct StatsKPICards: View {
    let kpi: StatsKPI
    let timeRange: StatsTimeRange
    
    var body: some View {
        HStack(spacing: 16) {
            requestsCard
            tokensCard
            tpmCard
            rpmCard
            rpdCard
        }
    }
    
    private var requestsCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.requests".localized(),
            value: "\(kpi.totalRequests)",
            subtitle: String(format: "stats.kpi.successRate".localized(), kpi.successRate),
            details: [
                ("stats.kpi.success".localized(), "\(kpi.successfulRequests)"),
                ("stats.kpi.failed".localized(), "\(kpi.failedRequests)")
            ],
            color: .blue,
            timeRange: timeRange
        )
    }
    
    private var tokensCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.tokens".localized(),
            value: kpi.totalTokens.formattedCompact,
            subtitle: nil,
            details: [
                ("stats.kpi.input".localized(), kpi.inputTokens.formattedCompact),
                ("stats.kpi.output".localized(), kpi.outputTokens.formattedCompact)
            ],
            color: .green,
            timeRange: timeRange
        )
    }
    
    private var tpmCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.avgTPM".localized(),
            value: String(format: "%.1f", kpi.averageTPM),
            subtitle: "stats.kpi.tokensPerMinute".localized(),
            details: [],
            color: .purple,
            timeRange: timeRange
        )
    }
    
    private var rpmCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.avgRPM".localized(),
            value: String(format: "%.2f", kpi.averageRPM),
            subtitle: "stats.kpi.requestsPerMinute".localized(),
            details: [],
            color: .orange,
            timeRange: timeRange
        )
    }
    
    private var rpdCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.avgRPD".localized(),
            value: String(format: "%.1f", kpi.averageRPD),
            subtitle: "stats.kpi.requestsPerDay".localized(),
            details: [],
            color: .cyan,
            timeRange: timeRange
        )
    }
}

private struct StatsKPICardItem: View {
    let title: String
    let value: String
    let subtitle: String?
    let details: [(String, String)]
    let color: Color
    let timeRange: StatsTimeRange
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Accent Bar
            Rectangle()
                .fill(color)
                .frame(height: 3)
            
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Spacer()
                    
                    Text(timeRange.displayName)
                        .font(.system(size: 10))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(color.opacity(0.1))
                        .foregroundStyle(color)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }
                
                Text(value)
                    .font(.title.bold())
                    .foregroundStyle(color)
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                
                if !details.isEmpty {
                    Divider()
                        .padding(.vertical, 4)
                    ForEach(details, id: \.0) { label, value in
                        HStack {
                            Text(label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(value)
                                .font(.caption2.monospacedDigit())
                        }
                    }
                }
                
                Spacer(minLength: 0)
            }
            .padding(16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RadialGradient(
                colors: [color.opacity(0.2), color.opacity(0.05)],
                center: .topLeading,
                startRadius: 0,
                endRadius: 200
            )
        )
        .background(Color(nsColor: .controlBackgroundColor)) // Fallback/Base background
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
        )
    }
}

#Preview {
    StatsKPICards(kpi: .empty, timeRange: .last7Days)
        .padding()
}

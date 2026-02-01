//
//  StatsKPICards.swift
//  Quotio - KPI Indicator Cards
//

import SwiftUI

struct StatsKPICards: View {
    let kpi: StatsKPI
    let timeRange: StatsTimeRange
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 16) {
                requestsCard
                tokensCard
                tpmCard
                rpmCard
                rpdCard
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
        }
        .scrollClipDisabled()
    }
    
    private var requestsCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.requests".localized(),
            value: "\(kpi.totalRequests)",
            subtitle: String(format: "stats.kpi.successRate".localized(), kpi.successRate),
            details: [
                (label: "stats.kpi.success".localized(), value: "\(kpi.successfulRequests)", color: Color.green),
                (label: "stats.kpi.failed".localized(), value: "\(kpi.failedRequests)", color: Color.red),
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
                (label: "stats.kpi.input".localized(), value: kpi.inputTokens.formattedCompact, color: nil),
                (label: "stats.kpi.output".localized(), value: kpi.outputTokens.formattedCompact, color: nil),
            ],
            color: .green,
            timeRange: timeRange
        )
    }
    
    private var tpmCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.avgTPM".localized(),
            value: kpi.averageTPM.formattedCompact,
            subtitle: "stats.kpi.tokensPerMinute".localized(),
            details: [
                (label: "stats.kpi.totalTokens".localized(), value: kpi.totalTokens.formattedCompact, color: nil),
            ],
            color: .purple,
            timeRange: timeRange
        )
    }
    
    private var rpmCard: some View {
        StatsKPICardItem(
            title: "stats.kpi.avgRPM".localized(),
            value: String(format: "%.2f", kpi.averageRPM),
            subtitle: "stats.kpi.requestsPerMinute".localized(),
            details: [
                (label: "stats.kpi.totalRequests".localized(), value: "\(kpi.totalRequests)", color: nil),
            ],
            color: .orange,
            timeRange: timeRange
        )
    }
    
    private var rpdCard: some View {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        formatter.minimumIntegerDigits = 1
        return StatsKPICardItem(
            title: "stats.kpi.avgRPD".localized(),
            value: formatter.string(from: NSNumber(value: kpi.averageRPD)) ?? "\(kpi.averageRPD)",
            subtitle: "stats.kpi.requestsPerDay".localized(),
            details: [
                (label: "stats.kpi.totalRequests".localized(), value: "\(kpi.totalRequests)", color: nil),
            ],
            color: .cyan,
            timeRange: timeRange
        )
    }
}

private struct StatsKPICardItem: View {
    let title: String
    let value: String
    let subtitle: String?
    let details: [(label: String, value: String, color: Color?)]
    let color: Color
    let timeRange: StatsTimeRange
    
    @State private var isHovered = false
    
    private var gradientColors: [Color] {
        [color, color.opacity(0.25), .clear]
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            LinearGradient(
                colors: gradientColors,
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(height: 3)
            
            VStack(alignment: .leading, spacing: 4) {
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
                
                Spacer(minLength: 0)
                
                if !details.isEmpty {
                    ForEach(details, id: \.label) { detail in
                        HStack {
                            Text(detail.label)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(detail.value)
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(detail.color ?? .primary)
                        }
                    }
                }
            }
            .padding(16)
        }
        .frame(width: 270, height: 140)
        .background(
            RadialGradient(
                colors: [color.opacity(0.15), color.opacity(0.03), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 350
            )
        )
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.5)
        )
        .offset(y: isHovered ? -2 : 0)
        .shadow(color: isHovered ? color.opacity(0.2) : .clear, radius: 8, x: 0, y: 4)
        .animation(.easeInOut(duration: 0.15), value: isHovered)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}

#Preview {
    StatsKPICards(kpi: .empty, timeRange: .last7Days)
        .padding()
}

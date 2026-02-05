//
//  DailyTrendChart.swift
//  Quotio - Daily Trend Combined Chart
//

import SwiftUI
import Charts

struct DailyTrendChart: View {
    let data: [DailyTrendItem]
    
    @State private var hiddenSeries: Set<String> = []
    
    // Scale factor for tokens to match requests magnitude (thousands)
    private let tokenScale: Double = 1000
    
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("stats.dailyUsageTrend".localized())
                        .font(.headline)
                    Text("stats.dailyUsageTrend.subtitle".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                if data.isEmpty {
                    emptyState
                } else {
                    chartContent
                    legendView
                }
                
                Spacer(minLength: 0)
            }
            .padding(16)
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noData".localized(),
            systemImage: "chart.bar",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var chartContent: some View {
        // ZStack to overlay two charts for dual Y-axis effect
        // Bottom: Stacked Bars (Tokens) - Right Axis
        // Top: Line (Requests) - Left Axis
        ZStack {
            // Chart 1: Tokens (Stacked Bars)
            Chart {
                if !hiddenSeries.contains("input") {
                    ForEach(data) { item in
                        BarMark(
                            x: .value("Date", item.dateString),
                            y: .value("Tokens", Double(item.inputTokens) / tokenScale)
                        )
                        .foregroundStyle(by: .value("Type", "stats.legend.inputTokens".localized()))
                        .position(by: .value("Type", "stats.legend.inputTokens".localized())) // Stacked
                    }
                }
                
                if !hiddenSeries.contains("output") {
                    ForEach(data) { item in
                        BarMark(
                            x: .value("Date", item.dateString),
                            y: .value("Tokens", Double(item.outputTokens) / tokenScale)
                        )
                        .foregroundStyle(by: .value("Type", "stats.legend.outputTokens".localized()))
                        .position(by: .value("Type", "stats.legend.outputTokens".localized())) // Stacked
                    }
                }
                
                if !hiddenSeries.contains("reasoning") {
                    ForEach(data) { item in
                        BarMark(
                            x: .value("Date", item.dateString),
                            y: .value("Tokens", Double(item.reasoningTokens) / tokenScale)
                        )
                        .foregroundStyle(by: .value("Type", "Reasoning"))
                        .position(by: .value("Type", "Reasoning")) // Stacked
                    }
                }
                
                if !hiddenSeries.contains("cached") {
                    ForEach(data) { item in
                        BarMark(
                            x: .value("Date", item.dateString),
                            y: .value("Tokens", Double(item.cachedTokens) / tokenScale)
                        )
                        .foregroundStyle(by: .value("Type", "Cached"))
                        .position(by: .value("Type", "Cached")) // Stacked
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing) { value in
                    AxisGridLine()
                    AxisTick()
                    if let doubleValue = value.as(Double.self) {
                        AxisValueLabel {
                            Text("\(Int(doubleValue))K")
                        }
                    }
                }
            }
            .chartLegend(.hidden)
            .chartForegroundStyleScale([
                "stats.legend.inputTokens".localized(): Color.green.opacity(0.7),
                "stats.legend.outputTokens".localized(): Color.orange.opacity(0.7),
                "Reasoning": Color.purple.opacity(0.7),
                "Cached": Color.gray.opacity(0.5)
            ])
            
            // Chart 2: Requests (Line)
            if !hiddenSeries.contains("requests") {
                Chart {
                    ForEach(data) { item in
                        LineMark(
                            x: .value("Date", item.dateString),
                            y: .value("Requests", item.requestCount)
                        )
                        .foregroundStyle(by: .value("Type", "stats.legend.requests".localized()))
                        .interpolationMethod(.catmullRom)
                        
                        PointMark(
                            x: .value("Date", item.dateString),
                            y: .value("Requests", item.requestCount)
                        )
                        .foregroundStyle(by: .value("Type", "stats.legend.requests".localized()))
                        .symbolSize(30)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisTick()
                        AxisValueLabel()
                    }
                }
                .chartLegend(.hidden)
                .chartForegroundStyleScale([
                    "stats.legend.requests".localized(): Color(hex: "#4ef0c3") ?? .cyan
                ])
            }
        }
        .frame(height: 200)
    }
    
    private var legendView: some View {
        HStack(spacing: 16) {
            LegendToggleButton(
                label: "stats.legend.requests".localized(),
                color: Color(hex: "#4ef0c3") ?? .cyan,
                isHidden: hiddenSeries.contains("requests"),
                markerShape: .circle
            ) {
                toggleSeries("requests")
            }
            
            LegendToggleButton(
                label: "stats.legend.inputTokens".localized(),
                color: Color.green.opacity(0.7),
                isHidden: hiddenSeries.contains("input"),
                markerShape: .rectangle
            ) {
                toggleSeries("input")
            }
            
            LegendToggleButton(
                label: "stats.legend.outputTokens".localized(),
                color: Color.orange.opacity(0.7),
                isHidden: hiddenSeries.contains("output"),
                markerShape: .rectangle
            ) {
                toggleSeries("output")
            }
            
            LegendToggleButton(
                label: "Reasoning", // TODO: Localize
                color: Color.purple.opacity(0.7),
                isHidden: hiddenSeries.contains("reasoning"),
                markerShape: .rectangle
            ) {
                toggleSeries("reasoning")
            }
            
            LegendToggleButton(
                label: "Cached", // TODO: Localize
                color: Color.gray.opacity(0.5),
                isHidden: hiddenSeries.contains("cached"),
                markerShape: .rectangle
            ) {
                toggleSeries("cached")
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    private func toggleSeries(_ series: String) {
        withAnimation(.easeInOut(duration: 0.2)) {
            if hiddenSeries.contains(series) {
                hiddenSeries.remove(series)
            } else {
                hiddenSeries.insert(series)
            }
        }
    }
}

#Preview {
    DailyTrendChart(data: [
        DailyTrendItem(date: Date(), requestCount: 150, inputTokens: 50000, outputTokens: 20000, reasoningTokens: 5000, cachedTokens: 10000),
        DailyTrendItem(date: Date().addingTimeInterval(86400), requestCount: 200, inputTokens: 70000, outputTokens: 30000, reasoningTokens: 8000, cachedTokens: 15000)
    ])
    .frame(width: 600, height: 400)
    .padding()
}

private struct LegendToggleButton: View {
    enum MarkerShape {
        case circle
        case rectangle
    }
    
    let label: String
    let color: Color
    let isHidden: Bool
    let markerShape: MarkerShape
    let action: () -> Void
    
    init(label: String, color: Color, isHidden: Bool, markerShape: MarkerShape = .rectangle, action: @escaping () -> Void) {
        self.label = label
        self.color = color
        self.isHidden = isHidden
        self.markerShape = markerShape
        self.action = action
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Group {
                    switch markerShape {
                    case .circle:
                        Circle()
                            .fill(isHidden ? Color.gray.opacity(0.3) : color)
                            .frame(width: 8, height: 8)
                    case .rectangle:
                        RoundedRectangle(cornerRadius: 2)
                            .fill(isHidden ? Color.gray.opacity(0.3) : color)
                            .frame(width: 12, height: 8)
                    }
                }
                
                Text(label)
                    .font(.caption)
                    .foregroundStyle(isHidden ? .secondary : .primary)
                    .strikethrough(isHidden)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isHidden ? Color.clear : color.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }
}

//
//  DailyTrendChart.swift
//  Quotio - Daily Trend Combined Chart
//

import SwiftUI
import Charts

struct DailyTrendChart: View {
    let data: [DailyTrendItem]
    
    @State private var hiddenSeries: Set<String> = []
    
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
            }
            .padding(4)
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
        Chart {
            if !hiddenSeries.contains("input") {
                ForEach(data) { item in
                    BarMark(
                        x: .value("Date", item.dateString),
                        y: .value("Input", Double(item.inputTokens) / 1000)
                    )
                    .foregroundStyle(by: .value("Type", "stats.legend.inputTokens".localized()))
                }
            }
            
            if !hiddenSeries.contains("output") {
                ForEach(data) { item in
                    BarMark(
                        x: .value("Date", item.dateString),
                        y: .value("Output", Double(item.outputTokens) / 1000)
                    )
                    .foregroundStyle(by: .value("Type", "stats.legend.outputTokens".localized()))
                }
            }
            
            if !hiddenSeries.contains("requests") {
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
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel()
            }
        }
        .chartLegend(.hidden)
        .chartForegroundStyleScale([
            "stats.legend.inputTokens".localized(): Color.green.opacity(0.7),
            "stats.legend.outputTokens".localized(): Color.orange.opacity(0.7),
            "stats.legend.requests".localized(): Color.blue
        ])
        .frame(height: 200)
    }
    
    private var legendView: some View {
        HStack(spacing: 16) {
            LegendToggleButton(
                label: "stats.legend.inputTokens".localized(),
                color: Color.green.opacity(0.7),
                isHidden: hiddenSeries.contains("input")
            ) {
                toggleSeries("input")
            }
            
            LegendToggleButton(
                label: "stats.legend.outputTokens".localized(),
                color: Color.orange.opacity(0.7),
                isHidden: hiddenSeries.contains("output")
            ) {
                toggleSeries("output")
            }
            
            LegendToggleButton(
                label: "stats.legend.requests".localized(),
                color: Color.blue,
                isHidden: hiddenSeries.contains("requests")
            ) {
                toggleSeries("requests")
            }
            
            Spacer()
        }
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
    DailyTrendChart(data: [])
        .frame(width: 500, height: 300)
        .padding()
}

private struct LegendToggleButton: View {
    let label: String
    let color: Color
    let isHidden: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Circle()
                    .fill(isHidden ? Color.gray.opacity(0.3) : color)
                    .frame(width: 8, height: 8)
                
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

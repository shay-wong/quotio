//
//  DailyTrendChart.swift
//  Quotio - Daily Trend Combined Chart
//

import SwiftUI
import Charts

struct DailyTrendChart: View {
    let data: [DailyTrendItem]
    
    @State private var hiddenSeries: Set<String> = []
    
    private struct ChartScaling {
        let tokenMax: Double
        let requestMax: Double
        let requestMultiplier: Double
        
        init(data: [DailyTrendItem]) {
            let maxInput = data.map { Double($0.inputTokens) }.max() ?? 0
            let maxOutput = data.map { Double($0.outputTokens) }.max() ?? 0
            
            self.tokenMax = max(maxInput, maxOutput) / 1000.0
            self.requestMax = Double(data.map { $0.requestCount }.max() ?? 0)
            
            let safeTokenMax = tokenMax == 0 ? 1.0 : tokenMax
            let safeRequestMax = requestMax == 0 ? 1.0 : requestMax
            
            self.requestMultiplier = safeTokenMax / safeRequestMax
        }
    }
    
    private var scaling: ChartScaling {
        ChartScaling(data: data)
    }
    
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
            systemImage: "chart.line.uptrend.xyaxis",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var chartContent: some View {
        let scale = scaling
        
        return Chart {
            if !hiddenSeries.contains("input") {
                ForEach(data) { item in
                    LineMark(
                        x: .value("Date", item.dateString),
                        y: .value("Input", Double(item.inputTokens) / 1000.0)
                    )
                    .foregroundStyle(Color.green.opacity(0.7))
                    .interpolationMethod(.catmullRom)
                    
                    PointMark(
                        x: .value("Date", item.dateString),
                        y: .value("Input", Double(item.inputTokens) / 1000.0)
                    )
                    .foregroundStyle(Color.green.opacity(0.7))
                }
            }
            
            if !hiddenSeries.contains("output") {
                ForEach(data) { item in
                    LineMark(
                        x: .value("Date", item.dateString),
                        y: .value("Output", Double(item.outputTokens) / 1000.0)
                    )
                    .foregroundStyle(Color.orange.opacity(0.7))
                    .interpolationMethod(.catmullRom)
                    
                    PointMark(
                        x: .value("Date", item.dateString),
                        y: .value("Output", Double(item.outputTokens) / 1000.0)
                    )
                    .foregroundStyle(Color.orange.opacity(0.7))
                }
            }
            
            if !hiddenSeries.contains("requests") {
                ForEach(data) { item in
                    LineMark(
                        x: .value("Date", item.dateString),
                        y: .value("Requests", Double(item.requestCount) * scale.requestMultiplier)
                    )
                    .foregroundStyle(Color.blue)
                    .interpolationMethod(.catmullRom)
                    
                    PointMark(
                        x: .value("Date", item.dateString),
                        y: .value("Requests", Double(item.requestCount) * scale.requestMultiplier)
                    )
                    .foregroundStyle(Color.blue)
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine()
                AxisTick()
                if let doubleValue = value.as(Double.self) {
                    AxisValueLabel {
                        Text("\(doubleValue, specifier: "%.1f")K")
                    }
                }
            }
            
            if !hiddenSeries.contains("requests") {
                AxisMarks(position: .trailing, values: .automatic) { value in
                    AxisTick()
                    if let doubleValue = value.as(Double.self) {
                        let originalValue = doubleValue / scale.requestMultiplier
                        AxisValueLabel {
                            Text("\(Int(originalValue))")
                        }
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 200)
    }
    
    private var legendView: some View {
        HStack(spacing: 16) {
            Spacer()
            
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
        DailyTrendItem(date: Date(), requestCount: 150, inputTokens: 1500, outputTokens: 800),
        DailyTrendItem(date: Date().addingTimeInterval(86400), requestCount: 220, inputTokens: 2200, outputTokens: 1200),
        DailyTrendItem(date: Date().addingTimeInterval(172800), requestCount: 180, inputTokens: 1800, outputTokens: 900),
        DailyTrendItem(date: Date().addingTimeInterval(259200), requestCount: 300, inputTokens: 3000, outputTokens: 1500)
    ])
    .frame(width: 600, height: 350)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

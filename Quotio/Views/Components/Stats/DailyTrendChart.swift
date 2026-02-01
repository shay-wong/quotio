//
//  DailyTrendChart.swift
//  Quotio - Daily Trend Combined Chart
//

import SwiftUI
import Charts

struct DailyTrendChart: View {
    let data: [DailyTrendItem]
    
    var body: some View {
        GroupBox {
            if data.isEmpty {
                emptyState
            } else {
                chartContent
            }
        } label: {
            Text("stats.dailyTrend".localized())
                .font(.headline)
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
            ForEach(data) { item in
                BarMark(
                    x: .value("Date", item.dateString),
                    y: .value("Input", Double(item.inputTokens) / 1000)
                )
                .foregroundStyle(by: .value("Type", "stats.legend.inputTokens".localized()))
                // .position(by: .value("Type", "Input")) // Removed to enable stacking
                
                BarMark(
                    x: .value("Date", item.dateString),
                    y: .value("Output", Double(item.outputTokens) / 1000)
                )
                .foregroundStyle(by: .value("Type", "stats.legend.outputTokens".localized()))
                // .position(by: .value("Type", "Output")) // Removed to enable stacking
            }
            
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
            AxisMarks(position: .leading) { _ in
                AxisGridLine()
                AxisTick()
                AxisValueLabel()
            }
        }
        .chartLegend(position: .top, alignment: .leading)
        .chartForegroundStyleScale([
            "stats.legend.inputTokens".localized(): Color.green.opacity(0.7), // Green for Input (Web UI match)
            "stats.legend.outputTokens".localized(): Color.orange.opacity(0.7), // Orange for Output (Web UI match)
            "stats.legend.requests".localized(): Color.blue // Blue for Requests (Web UI match)
        ])
        .frame(height: 220)
    }
}

#Preview {
    DailyTrendChart(data: [])
        .frame(width: 500, height: 300)
        .padding()
}

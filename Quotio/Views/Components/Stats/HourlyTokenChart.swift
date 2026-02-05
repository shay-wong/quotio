//
//  HourlyTokenChart.swift
//  Quotio
//

import SwiftUI
import Charts

struct HourlyTokenChart: View {
    let data: [HourlyStatsItem]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stats.hourlyTokens".localized())
                .font(.headline)
            
            if data.isEmpty || data.allSatisfy({ $0.totalTokens == 0 }) {
                emptyState
            } else {
                chartContent
            }
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noData".localized(),
            systemImage: "chart.xyaxis.line",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 180)
    }
    
    private var chartContent: some View {
        Chart {
            ForEach(data) { item in
                AreaMark(
                    x: .value("Hour", item.hourString),
                    y: .value("Input", Double(item.inputTokens) / 1000)
                )
                .foregroundStyle(
                    .linearGradient(
                        colors: [.blue.opacity(0.6), .blue.opacity(0.1)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)
                
                LineMark(
                    x: .value("Hour", item.hourString),
                    y: .value("Input", Double(item.inputTokens) / 1000)
                )
                .foregroundStyle(.blue)
                .interpolationMethod(.catmullRom)
            }
            
            ForEach(data) { item in
                AreaMark(
                    x: .value("Hour", item.hourString),
                    y: .value("Output", Double(item.outputTokens) / 1000)
                )
                .foregroundStyle(
                    .linearGradient(
                        colors: [.green.opacity(0.6), .green.opacity(0.1)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.catmullRom)
                
                LineMark(
                    x: .value("Hour", item.hourString),
                    y: .value("Output", Double(item.outputTokens) / 1000)
                )
                .foregroundStyle(.green)
                .interpolationMethod(.catmullRom)
            }
        }
        .chartLegend(position: .bottom, spacing: 8)
        .chartForegroundStyleScale([
            "stats.legend.inputTokens".localized(): Color.blue,
            "stats.legend.outputTokens".localized(): Color.green
        ])
        .frame(height: 180)
    }
}

#Preview {
    HourlyTokenChart(data: [])
        .frame(width: 500, height: 300)
        .padding()
}

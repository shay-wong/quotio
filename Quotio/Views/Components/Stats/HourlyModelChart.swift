//
//  HourlyModelChart.swift
//  Quotio
//

import SwiftUI
import Charts

struct HourlyModelChart: View {
    let data: [HourlyStatsItem]
    let topModels: [String]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("stats.hourlyModel".localized())
                .font(.headline)
            
            if data.isEmpty || data.allSatisfy({ $0.requestCount == 0 }) {
                emptyState
            } else {
                chartContent
            }
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noData".localized(),
            systemImage: "chart.bar.xaxis",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 180)
    }
    
    private var chartContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(data) { hourItem in
                    ForEach(Array(topModels.prefix(6).enumerated()), id: \.element) { index, model in
                        let count = hourItem.modelBreakdown[model] ?? 0
                        BarMark(
                            x: .value("Hour", hourItem.hourString),
                            y: .value("Requests", count)
                        )
                        .foregroundStyle(colorForModel(at: index))
                    }
                }
                
                ForEach(data) { hourItem in
                    LineMark(
                        x: .value("Hour", hourItem.hourString),
                        y: .value("Rate", hourItem.successRate)
                    )
                    .foregroundStyle(.orange)
                    .interpolationMethod(.catmullRom)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }
            }
            .chartYScale(domain: 0...100)
            .chartLegend(position: .bottom, spacing: 8)
            .frame(height: 180)
            
            legendView
        }
    }
    
    private func colorForModel(at index: Int) -> Color {
        let colors = ModelDistributionItem.colorPalette
        return colors[index % colors.count]
    }
    
    private var legendView: some View {
        HStack(spacing: 12) {
            ForEach(Array(topModels.prefix(6).enumerated()), id: \.element) { index, model in
                HStack(spacing: 4) {
                    Circle()
                        .fill(colorForModel(at: index))
                        .frame(width: 8, height: 8)
                    Text(model)
                        .font(.caption2)
                        .lineLimit(1)
                }
            }
        }
    }
}

#Preview {
    HourlyModelChart(data: [], topModels: [])
        .frame(width: 500, height: 300)
        .padding()
}

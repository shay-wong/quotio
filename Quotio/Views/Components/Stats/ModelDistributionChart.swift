//
//  ModelDistributionChart.swift
//  Quotio - Model Distribution Pie Chart
//

import SwiftUI
import Charts

struct ModelDistributionChart: View {
    let data: [ModelDistributionItem]
    let metric: ModelDistributionItem.DistributionMetric
    let onMetricChange: (ModelDistributionItem.DistributionMetric) -> Void
    
    @State private var selectedItem: ModelDistributionItem?
    
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("stats.modelDistribution".localized())
                        .font(.headline)
                    Text("stats.modelDistribution.subtitle".localized())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                header
                
                if data.isEmpty {
                    emptyState
                } else {
                    chartContent
                }
            }
            .padding(4)
        }
    }
    
    private var header: some View {
        HStack {
            Spacer()
            Picker("", selection: Binding(
                get: { metric },
                set: { onMetricChange($0) }
            )) {
                ForEach(ModelDistributionItem.DistributionMetric.allCases) { m in
                    Text(m.displayName).tag(m)
                }
            }
            .pickerStyle(.menu)
            .frame(width: 120)
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noData".localized(),
            systemImage: "chart.pie",
            description: Text("stats.noDataDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var chartContent: some View {
        HStack(spacing: 16) {
            Chart(data) { item in
                SectorMark(
                    angle: .value("Value", metric == .requests ? item.requestCount : item.tokenCount),
                    innerRadius: .ratio(0.65),
                    angularInset: 1.5
                )
                .foregroundStyle(item.color)
                .opacity(selectedItem == nil || selectedItem?.id == item.id ? 1 : 0.3)
            }
            .chartLegend(.hidden)
            .aspectRatio(1, contentMode: .fit)
            .frame(minWidth: 120, maxWidth: 180)
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    selectedItem = nil
                }
            }
            
            VStack(alignment: .leading, spacing: 4) {
                ForEach(data) { item in
                    LegendRow(
                        item: item,
                        metric: metric,
                        isSelected: selectedItem?.id == item.id
                    )
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedItem = selectedItem?.id == item.id ? nil : item
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct LegendRow: View {
    let item: ModelDistributionItem
    let metric: ModelDistributionItem.DistributionMetric
    let isSelected: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(item.color)
                .frame(width: 8, height: 8)
            
            Text(item.model)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
            
            Spacer()
            
            Text(valueText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .background(isSelected ? item.color.opacity(0.1) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }
    
    private var valueText: String {
        switch metric {
        case .requests:
            return "\(item.requestCount) (\(String(format: "%.1f%%", item.percentage)))"
        case .tokens:
            return "\(item.tokenCount.formattedCompact) (\(String(format: "%.1f%%", item.percentage)))"
        }
    }
}

#Preview {
    ModelDistributionChart(
        data: [],
        metric: .requests,
        onMetricChange: { _ in }
    )
    .frame(width: 400, height: 300)
    .padding()
}

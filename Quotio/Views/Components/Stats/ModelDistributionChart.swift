import SwiftUI
import Charts

struct ModelDistributionChart: View {
    let data: [ModelDistributionItem]
    let metric: ModelDistributionItem.DistributionMetric
    let timeRange: StatsTimeRange
    let onMetricChange: (ModelDistributionItem.DistributionMetric) -> Void
    
    @State private var selectedItem: ModelDistributionItem?
    @State private var hoveredItem: ModelDistributionItem?
    @State private var hoveredLocation: CGPoint = .zero
    @State private var chartFrame: CGRect = .zero
    @Namespace private var pickerAnimation
    
    private var activeItem: ModelDistributionItem? {
        selectedItem ?? hoveredItem
    }
    
    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 16) {
                // Header: Title+Subtitle block aligned with Tab picker
                HStack(alignment: .top) {
                    // Left: Title + Subtitle as a single block
                    VStack(alignment: .leading, spacing: 4) {
                        Text("stats.modelDistribution".localized())
                            .font(.headline)
                        
                        Text(subtitleText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                    
                    // Right: Tab picker aligned with title block
                    metricPicker
                }
                
                if data.isEmpty {
                    emptyState
                } else {
                    chartContent
                }
            }
            .padding(16)
        }
    }
    
    private var subtitleText: String {
        let metricName = metric == .requests
            ? "stats.metric.requests".localized()
            : "stats.metric.tokens".localized()
            
        return "stats.modelDistribution.subtitle".localized(
            timeRange.days,
            metricName
        )
    }
    
    private var metricPicker: some View {
        HStack(spacing: 0) {
            ForEach(ModelDistributionItem.DistributionMetric.allCases) { m in
                Text(m.displayName)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .foregroundStyle(metric == m ? .white : .secondary)
                    .background {
                        if metric == m {
                            Capsule()
                                .fill(Color.accentColor)
                                .matchedGeometryEffect(id: "pickerBackground", in: pickerAnimation)
                        }
                    }
                    .contentShape(Capsule())
                    .onTapGesture {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            onMetricChange(m)
                        }
                    }
            }
        }
        .background(Color.secondary.opacity(0.15))
        .clipShape(Capsule())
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
        HStack(spacing: 20) {
            pieChartView
            legendView
        }
    }
    
    private var pieChartView: some View {
        let totalValue = data.reduce(0) { sum, item in
            sum + (metric == .requests ? Double(item.requestCount) : Double(item.tokenCount))
        }
        
        return Chart(data) { item in
            let rawValue = metric == .requests ? Double(item.requestCount) : Double(item.tokenCount)
            let minShare = totalValue * 0.0083
            let displayValue = max(rawValue, minShare)
            
            SectorMark(
                angle: .value("Value", displayValue),
                innerRadius: .ratio(0.65),
                angularInset: 1.5
            )
            .foregroundStyle(item.color)
            .opacity(activeItem == nil || activeItem?.id == item.id ? 1 : 0.5)
        }
        .chartBackground { chartProxy in
            GeometryReader { geometry in
                if let plotFrame = chartProxy.plotFrame {
                    let frame = geometry[plotFrame]
                    
                    if activeItem == nil {
                        Text(metric == .requests
                            ? "stats.requestShare".localized()
                            : "stats.tokenShare".localized())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .position(x: frame.midX, y: frame.midY)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                handleHover(at: value.location, in: geometry, proxy: proxy)
                            }
                            .onEnded { _ in
                                withAnimation(.easeOut(duration: 0.15)) {
                                    hoveredItem = nil
                                }
                            }
                    )
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            handleHover(at: location, in: geometry, proxy: proxy)
                        case .ended:
                            withAnimation(.easeOut(duration: 0.15)) {
                                hoveredItem = nil
                            }
                        }
                    }
            }
        }
        .chartLegend(.hidden)
        .aspectRatio(1, contentMode: .fit)
        .frame(minWidth: 140, maxWidth: 200)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: metric)
        .animation(.easeInOut(duration: 0.2), value: activeItem?.id)
        .background(
            GeometryReader { geo in
                Color.clear.onAppear {
                    chartFrame = geo.frame(in: .local)
                }
                .onChange(of: geo.size) { _, _ in
                    chartFrame = geo.frame(in: .local)
                }
            }
        )
        .overlay {
            if let active = activeItem {
                tooltipView(for: active)
                    .position(tooltipPosition(for: active))
                    .transition(.opacity.combined(with: .scale(scale: 0.9)))
                    .allowsHitTesting(false)
            }
        }
    }
    
    private var legendView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(data) { item in
                LegendRow(
                    item: item,
                    metric: metric,
                    isSelected: selectedItem?.id == item.id,
                    isHovered: hoveredItem?.id == item.id
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        selectedItem = selectedItem?.id == item.id ? nil : item
                    }
                }
                .onHover { isHovering in
                    withAnimation(.easeInOut(duration: 0.15)) {
                        hoveredItem = isHovering ? item : nil
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    private func handleHover(at location: CGPoint, in geometry: GeometryProxy, proxy: ChartProxy) {
        // Find which item is at this angle
        guard let plotFrame = proxy.plotFrame else { return }
        let frame = geometry[plotFrame]
        let center = CGPoint(x: frame.midX, y: frame.midY)
        
        // Calculate angle from center
        let dx = location.x - center.x
        let dy = location.y - center.y
        let distance = sqrt(dx * dx + dy * dy)
        
        // Check if within donut ring (between inner radius and outer radius)
        let outerRadius = min(frame.width, frame.height) / 2
        let innerRadius = outerRadius * 0.65
        
        guard distance >= innerRadius && distance <= outerRadius else {
            withAnimation(.easeOut(duration: 0.15)) {
                hoveredItem = nil
            }
            return
        }
        
        // Calculate angle (0 at top, clockwise)
        var angle = atan2(dx, -dy) // -dy because y is inverted
        if angle < 0 { angle += 2 * .pi }
        let degrees = angle * 180 / .pi
        
        // Find which sector this angle belongs to
        let totalValue = data.reduce(0.0) { sum, item in
            sum + (metric == .requests ? Double(item.requestCount) : Double(item.tokenCount))
        }
        
        var cumulativeAngle: Double = 0
        for item in data {
            let rawValue = metric == .requests ? Double(item.requestCount) : Double(item.tokenCount)
            let minShare = totalValue * 0.0083
            let displayValue = max(rawValue, minShare)
            let adjustedTotal = data.reduce(0.0) { sum, i in
                let rv = metric == .requests ? Double(i.requestCount) : Double(i.tokenCount)
                return sum + max(rv, totalValue * 0.0083)
            }
            let sectorAngle = (displayValue / adjustedTotal) * 360
            
            if degrees >= cumulativeAngle && degrees < cumulativeAngle + sectorAngle {
                if hoveredItem?.id != item.id {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        hoveredItem = item
                        hoveredLocation = location
                    }
                }
                return
            }
            cumulativeAngle += sectorAngle
        }
    }
    
    private func tooltipPosition(for item: ModelDistributionItem) -> CGPoint {
        let totalValue = data.reduce(0.0) { sum, i in
            sum + (metric == .requests ? Double(i.requestCount) : Double(i.tokenCount))
        }
        
        var cumulativeAngle: Double = 0
        var sectorMidAngle: Double = 0
        
        for i in data {
            let rawValue = metric == .requests ? Double(i.requestCount) : Double(i.tokenCount)
            let minShare = totalValue * 0.0083
            let displayValue = max(rawValue, minShare)
            let adjustedTotal = data.reduce(0.0) { sum, item in
                let rv = metric == .requests ? Double(item.requestCount) : Double(item.tokenCount)
                return sum + max(rv, totalValue * 0.0083)
            }
            let sectorAngle = (displayValue / adjustedTotal) * 360
            
            if i.id == item.id {
                sectorMidAngle = cumulativeAngle + sectorAngle / 2
                break
            }
            cumulativeAngle += sectorAngle
        }
        
        let radians = (sectorMidAngle - 90) * .pi / 180
        
        let chartSize = min(chartFrame.width, chartFrame.height)
        let radius = chartSize / 2 * 0.5
        
        var x = chartFrame.width / 2 + CGFloat(cos(radians)) * radius
        var y = chartFrame.height / 2 + CGFloat(sin(radians)) * radius
        
        let tooltipWidth: CGFloat = 160
        let tooltipHeight: CGFloat = 70
        let padding: CGFloat = 8
        
        let minX = tooltipWidth / 2 + padding
        let maxX = chartFrame.width - tooltipWidth / 2 - padding
        let minY = tooltipHeight / 2 + padding
        let maxY = chartFrame.height - tooltipHeight / 2 - padding
        
        x = max(minX, min(maxX, x))
        y = max(minY, min(maxY, y))
        
        return CGPoint(x: x, y: y)
    }
    
    private func tooltipView(for item: ModelDistributionItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric == .requests
                ? "stats.requestShare".localized()
                : "stats.tokenShare".localized())
                .font(.caption2)
                .foregroundStyle(.secondary)
            
            Text(item.model)
                .font(.caption)
                .fontWeight(.bold)
                .lineLimit(1)
            
            HStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(item.color)
                    .frame(width: 10, height: 10)
                
                Text(tooltipValueText(for: item))
                    .font(.caption.monospacedDigit())
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .shadow(color: .black.opacity(0.15), radius: 4, x: 0, y: 2)
    }
    
    private func tooltipValueText(for item: ModelDistributionItem) -> String {
        switch metric {
        case .requests:
            return "\(item.requestCount) \("stats.metric.requests".localized()) (\(String(format: "%.1f%%", item.percentage)))"
        case .tokens:
            return "\(item.tokenCount.formattedCompact) (\(String(format: "%.1f%%", item.percentage)))"
        }
    }
}

private struct LegendRow: View {
    let item: ModelDistributionItem
    let metric: ModelDistributionItem.DistributionMetric
    let isSelected: Bool
    let isHovered: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(item.color)
                .frame(width: 8, height: 8)
            
            widthStableModelText
            
            Spacer()
            
            widthStableValueText
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background(
            RoundedRectangle(cornerRadius: 4)
                .fill(item.color.opacity(isSelected || isHovered ? 0.15 : 0))
        )
        .scaleEffect(isHovered ? 1.02 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.8), value: isHovered)
    }
    
    /// ZStack with hidden bold text reserves max width to prevent layout jitter on fontWeight change
    private var widthStableModelText: some View {
        ZStack(alignment: .leading) {
            Text(item.model)
                .font(.caption)
                .fontWeight(.semibold)
                .opacity(0)
            
            Text(item.model)
                .font(.caption)
                .fontWeight(isSelected || isHovered ? .semibold : .regular)
        }
        .lineLimit(1)
        .truncationMode(.middle)
    }
    
    private var widthStableValueText: some View {
        ZStack(alignment: .trailing) {
            Text(valueText)
                .font(.caption.monospacedDigit())
                .opacity(0)
            
            Text(valueText)
                .font(.caption.monospacedDigit())
                .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
        }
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
        timeRange: .last7Days,
        onMetricChange: { _ in }
    )
    .frame(width: 400, height: 300)
    .padding()
}

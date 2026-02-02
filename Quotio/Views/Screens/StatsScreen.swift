//
//  StatsScreen.swift
//  Quotio - Statistics Dashboard Screen
//

import SwiftUI
import Charts

struct StatsScreen: View {
    @Environment(QuotaViewModel.self) private var quotaViewModel
    @State private var viewModel = StatsViewModel()
    
    private enum Spacing {
        static let section: CGFloat = 24
        static let item: CGFloat = 16
        static let cardPadding: CGFloat = 16
    }
    
    // MARK: - Computed KPI from API UsageStats
    // Use API data (quotaViewModel.usageStats) as primary source instead of local RequestTracker
    private var kpiFromUsageStats: StatsKPI {
        if let usage = quotaViewModel.usageStats?.usage {
            // Debug logging for usage data
            print("[StatsScreen] Usage data received:")
            print("  - totalRequests: \(usage.totalRequests ?? -1)")
            print("  - successCount: \(usage.successCount ?? -1)")
            print("  - failureCount: \(usage.failureCount ?? -1)")
            print("  - totalTokens: \(usage.totalTokens ?? -1)")
            print("  - inputTokens (aggregated): \(usage.inputTokens)")
            print("  - outputTokens (aggregated): \(usage.outputTokens)")
            
            // Calculate time-based metrics from API data
            let totalRequests = usage.totalRequests ?? 0
            let successCount = usage.successCount ?? 0
            let failureCount = usage.failureCount ?? 0
            let totalTokens = usage.totalTokens ?? 0
            let inputTokens = usage.inputTokens
            let outputTokens = usage.outputTokens
            
            // Calculate rates
            let successRate = totalRequests > 0 
                ? Double(successCount) / Double(totalRequests) * 100 
                : 0
            
            // Calculate per-minute averages based on ACTUAL data time span
            // Fixes issue where short data ranges (e.g. 1 hour of usage) were divided by full selected range (e.g. 7 days)
            let timeSpanMinutes = usage.actualTimeSpanMinutes
            let timeSpanDays = max(timeSpanMinutes / (60 * 24), 1)
            
            let avgTPM = timeSpanMinutes > 0 ? Double(totalTokens) / timeSpanMinutes : 0
            let avgRPM = timeSpanMinutes > 0 ? Double(totalRequests) / timeSpanMinutes : 0
            let avgRPD = timeSpanDays > 0 ? Double(totalRequests) / timeSpanDays : 0
            
            return StatsKPI(
                totalRequests: totalRequests,
                successfulRequests: successCount,
                failedRequests: failureCount,
                successRate: successRate,
                totalTokens: totalTokens,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                averageTPM: avgTPM,
                averageRPM: avgRPM,
                averageRPD: avgRPD
            )
        } else {
            print("[StatsScreen] No usage data available, using fallback")
            // Fallback to local StatsViewModel if API data not available
            return viewModel.kpi
        }
    }
    
    // MARK: - Model Distribution from API
    // Use API data for model distribution chart to match KPI cards data source
    private var modelDistributionFromAPI: [ModelDistributionItem] {
        guard let apis = quotaViewModel.usageStats?.usage?.apis else {
            return viewModel.modelDistribution
        }
        
        // Aggregate models across all API endpoints
        var modelStats: [String: (requests: Int, tokens: Int)] = [:]
        for (_, apiUsage) in apis {
            let models = apiUsage.models
            for (modelName, usage) in models {
                let existing = modelStats[modelName] ?? (0, 0)
                modelStats[modelName] = (
                    existing.requests + (usage.totalRequests ?? 0),
                    existing.tokens + (usage.totalTokens ?? 0)
                )
            }
        }
        
        return ModelDistributionItem.calculateFromAPIStats(
            modelStats: modelStats,
            by: viewModel.distributionMetric
        )
    }
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.section) {
                headerSection
                
                StatsKPICards(
                    kpi: kpiFromUsageStats,
                    timeRange: viewModel.timeRange
                )
                
                chartsGrid
                
                hourlyChartsSection
                
                statsTablesSection
                
                StatsRequestLogs(logs: viewModel.recentLogs)
            }
            .padding()
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                timeRangePicker
            }
            ToolbarItem(placement: .automatic) {
                refreshButton
            }
        }
        .task {
            await viewModel.refresh()
        }
    }
    
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("stats.title".localized())
                .font(.title.bold())
            Text("stats.subtitle".localized())
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
    
    private var timeRangePicker: some View {
        Picker("stats.timeRange".localized(), selection: Binding(
            get: { viewModel.timeRange },
            set: { viewModel.setTimeRange($0) }
        )) {
            ForEach(StatsTimeRange.allCases) { range in
                Text(range.displayName).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 200)
    }
    
    private var refreshButton: some View {
        Button {
            Task {
                // Refresh both local state and API data
                await viewModel.refresh()
                await quotaViewModel.refreshData()
            }
        } label: {
            Image(systemName: "arrow.clockwise")
        }
        .disabled(viewModel.isLoading)
    }
    
    private var chartsGrid: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: Spacing.item) {
                ModelDistributionChart(
                    data: modelDistributionFromAPI,
                    metric: viewModel.distributionMetric,
                    timeRange: viewModel.timeRange,
                    onMetricChange: { viewModel.setDistributionMetric($0) }
                )
                .frame(width: (geometry.size.width - Spacing.item) * 0.35)
                
                DailyTrendChart(data: viewModel.dailyTrend)
                    .frame(width: (geometry.size.width - Spacing.item) * 0.65)
            }
        }
        .frame(minHeight: 280)
    }
    
    private var hourlyChartsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("stats.hourlyAnalysis".localized())
                    .font(.headline)
                Spacer()
                hourlyRangePicker
            }
            
            HStack(alignment: .top, spacing: Spacing.item) {
                HourlyModelChart(
                    data: viewModel.hourlyStats,
                    topModels: viewModel.topModels
                )
                .frame(minWidth: 0, maxWidth: .infinity)
                
                HourlyTokenChart(data: viewModel.hourlyStats)
                    .frame(minWidth: 0, maxWidth: .infinity)
            }
            .frame(minHeight: 240)
        }
    }
    
    private var hourlyRangePicker: some View {
        Picker("", selection: Binding(
            get: { viewModel.hourlyRange },
            set: { viewModel.setHourlyRange($0) }
        )) {
            ForEach(StatsHourlyRange.allCases) { range in
                Text(range.displayName).tag(range)
            }
        }
        .pickerStyle(.segmented)
        .frame(width: 150)
    }
    
    private var statsTablesSection: some View {
        HStack(alignment: .top, spacing: Spacing.item) {
            ChannelStatsView(data: viewModel.channelStats)
                .frame(minWidth: 0, maxWidth: .infinity)
            
            FailureAnalysisView(data: viewModel.failureStats)
                .frame(minWidth: 0, maxWidth: .infinity)
        }
        .frame(minHeight: 300)
    }
}

#Preview {
    StatsScreen()
        .environment(QuotaViewModel())
        .frame(width: 1000, height: 800)
}

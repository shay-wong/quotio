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
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.section) {
                headerSection
                
                StatsKPICards(kpi: viewModel.kpi, timeRange: viewModel.timeRange)
                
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
            Task { await viewModel.refresh() }
        } label: {
            Image(systemName: "arrow.clockwise")
        }
        .disabled(viewModel.isLoading)
    }
    
    private var chartsGrid: some View {
        GeometryReader { geometry in
            HStack(alignment: .top, spacing: Spacing.item) {
                ModelDistributionChart(
                    data: viewModel.modelDistribution,
                    metric: viewModel.distributionMetric,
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

//
//  StatsViewModel.swift
//  Quotio - Statistics View Model
//

import Foundation
import SwiftUI

@MainActor
@Observable
final class StatsViewModel {
    
    // MARK: - Dependencies
    
    private let requestTracker: RequestTracker
    
    // MARK: - State
    
    var isLoading = false
    var timeRange: StatsTimeRange = .week
    var hourlyRange: StatsHourlyRange = .twentyFourHours
    var distributionMetric: ModelDistributionItem.DistributionMetric = .requests
    
    // MARK: - Computed Statistics
    
    var kpi: StatsKPI {
        StatsKPI.calculate(from: filteredLogs, timeRange: timeRange)
    }
    
    var modelDistribution: [ModelDistributionItem] {
        ModelDistributionItem.calculate(from: filteredLogs, by: distributionMetric)
    }
    
    var dailyTrend: [DailyTrendItem] {
        DailyTrendItem.calculate(from: filteredLogs, timeRange: timeRange)
    }
    
    var hourlyStats: [HourlyStatsItem] {
        HourlyStatsItem.calculate(from: requestTracker.requestHistory, hourlyRange: hourlyRange)
    }
    
    var channelStats: [ChannelStatsItem] {
        ChannelStatsItem.calculate(from: filteredLogs)
    }
    
    var failureStats: [FailureStatsItem] {
        FailureStatsItem.calculate(from: filteredLogs)
    }
    
    var recentLogs: [RequestLog] {
        Array(filteredLogs.prefix(50))
    }
    
    var topModels: [String] {
        let modelCounts = filteredLogs.reduce(into: [String: Int]()) { result, log in
            guard let model = log.model else { return }
            result[model, default: 0] += 1
        }
        return modelCounts.sorted { $0.value > $1.value }
            .prefix(6)
            .map { $0.key }
    }
    
    // MARK: - Private
    
    private var filteredLogs: [RequestLog] {
        let cutoff = timeRange.startDate
        return requestTracker.requestHistory.filter { $0.timestamp >= cutoff }
    }
    
    // MARK: - Initialization
    
    init(requestTracker: RequestTracker = .shared) {
        self.requestTracker = requestTracker
    }
    
    // MARK: - Actions
    
    func refresh() async {
        isLoading = true
        defer { isLoading = false }
        
        try? await Task.sleep(for: .milliseconds(100))
    }
    
    func setTimeRange(_ range: StatsTimeRange) {
        withAnimation(.easeInOut(duration: 0.2)) {
            timeRange = range
        }
    }
    
    func setHourlyRange(_ range: StatsHourlyRange) {
        withAnimation(.easeInOut(duration: 0.2)) {
            hourlyRange = range
        }
    }
    
    func setDistributionMetric(_ metric: ModelDistributionItem.DistributionMetric) {
        withAnimation(.easeInOut(duration: 0.2)) {
            distributionMetric = metric
        }
    }
}

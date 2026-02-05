//
//  StatsModels.swift
//  Quotio - Statistics Data Models
//
//  Data models for the Statistics dashboard, including time-based aggregations,
//  channel statistics, and failure analysis.
//

import Foundation
import SwiftUI

// MARK: - Time Range Selection

/// Time range options for statistics filtering
enum StatsTimeRange: String, CaseIterable, Identifiable {
    case day = "24h"
    case week = "7d"
    case twoWeeks = "14d"
    case month = "30d"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .day: return "stats.timeRange.24h".localized()
        case .week: return "stats.timeRange.7d".localized()
        case .twoWeeks: return "stats.timeRange.14d".localized()
        case .month: return "stats.timeRange.30d".localized()
        }
    }
    
    /// Number of days for this range
    var days: Int {
        switch self {
        case .day: return 1
        case .week: return 7
        case .twoWeeks: return 14
        case .month: return 30
        }
    }
    
    /// Start date for this range
    var startDate: Date {
        Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
    }
    
    static var last7Days: StatsTimeRange { .week }
}

// MARK: - Hourly Time Range

/// Hourly range options for detailed charts
enum StatsHourlyRange: String, CaseIterable, Identifiable {
    case sixHours = "6h"
    case twelveHours = "12h"
    case twentyFourHours = "24h"
    
    var id: String { rawValue }
    
    var displayName: String {
        switch self {
        case .sixHours: return "6h"
        case .twelveHours: return "12h"
        case .twentyFourHours: return "24h"
        }
    }
    
    var hours: Int {
        switch self {
        case .sixHours: return 6
        case .twelveHours: return 12
        case .twentyFourHours: return 24
        }
    }
}

// MARK: - KPI Statistics

/// Key Performance Indicators for dashboard cards
struct StatsKPI: Sendable {
    // Request metrics
    let totalRequests: Int
    let successfulRequests: Int
    let failedRequests: Int
    let successRate: Double
    
    // Token metrics
    let totalTokens: Int
    let inputTokens: Int
    let outputTokens: Int
    
    // Rate metrics (per minute/day averages)
    let averageTPM: Double  // Tokens Per Minute
    let averageRPM: Double  // Requests Per Minute
    let averageRPD: Double  // Requests Per Day
    
    /// Create KPI from request logs
    static func calculate(from logs: [RequestLog], timeRange: StatsTimeRange) -> StatsKPI {
        let totalRequests = logs.count
        let successfulRequests = logs.filter { $0.isSuccess }.count
        let failedRequests = totalRequests - successfulRequests
        let successRate = totalRequests > 0 ? Double(successfulRequests) / Double(totalRequests) * 100 : 0
        
        let totalInput = logs.reduce(0) { $0 + ($1.inputTokens ?? 0) }
        let totalOutput = logs.reduce(0) { $0 + ($1.outputTokens ?? 0) }
        let totalTokens = totalInput + totalOutput
        
        // Calculate per-minute averages for rate metrics
        let minutesInRange = Double(timeRange.days * 24 * 60)
        let averageTPM = minutesInRange > 0 ? Double(totalTokens) / minutesInRange : 0
        let averageRPM = minutesInRange > 0 ? Double(totalRequests) / minutesInRange : 0
        let averageRPD = Double(totalRequests) / Double(max(timeRange.days, 1))
        
        return StatsKPI(
            totalRequests: totalRequests,
            successfulRequests: successfulRequests,
            failedRequests: failedRequests,
            successRate: successRate,
            totalTokens: totalTokens,
            inputTokens: totalInput,
            outputTokens: totalOutput,
            averageTPM: averageTPM,
            averageRPM: averageRPM,
            averageRPD: averageRPD
        )
    }
    
    static var empty: StatsKPI {
        StatsKPI(
            totalRequests: 0,
            successfulRequests: 0,
            failedRequests: 0,
            successRate: 0,
            totalTokens: 0,
            inputTokens: 0,
            outputTokens: 0,
            averageTPM: 0,
            averageRPM: 0,
            averageRPD: 0
        )
    }
}

// MARK: - Model Distribution

/// Data point for model distribution pie chart
struct ModelDistributionItem: Identifiable, Sendable {
    let id: String
    let model: String
    let requestCount: Int
    let tokenCount: Int
    let percentage: Double
    let color: Color
    
    init(model: String, requestCount: Int, tokenCount: Int, percentage: Double, colorIndex: Int) {
        self.id = model
        self.model = model
        self.requestCount = requestCount
        self.tokenCount = tokenCount
        self.percentage = percentage
        self.color = Self.colorPalette[colorIndex % Self.colorPalette.count]
    }
    
    /// Color palette for chart segments (matches Web version)
    static let colorPalette: [Color] = [
        Color(hex: "4285F4") ?? .blue,       // Blue
        Color(hex: "34A853") ?? .green,      // Green
        Color(hex: "FBBC05") ?? .yellow,     // Yellow
        Color(hex: "EA4335") ?? .red,        // Red
        Color(hex: "9C27B0") ?? .purple,     // Purple
        Color(hex: "00ACC1") ?? .cyan,       // Cyan
        Color(hex: "FF7043") ?? .orange,     // Orange
        Color(hex: "8BC34A") ?? .green,      // Light Green
        Color(hex: "E91E63") ?? .pink,       // Pink
        Color(hex: "3F51B5") ?? .indigo      // Indigo
    ]
    
    /// Calculate distribution from logs (top 10 models)
    static func calculate(from logs: [RequestLog], by metric: DistributionMetric) -> [ModelDistributionItem] {
        var modelData: [String: (requests: Int, tokens: Int)] = [:]
        
        for log in logs {
            guard let model = log.model else { continue }
            var data = modelData[model] ?? (0, 0)
            data.requests += 1
            data.tokens += log.totalTokens ?? 0
            modelData[model] = data
        }
        
        // Sort by metric and take top 10
        let sortedModels = modelData.sorted { first, second in
            switch metric {
            case .requests:
                return first.value.requests > second.value.requests
            case .tokens:
                return first.value.tokens > second.value.tokens
            }
        }.prefix(10)
        
        // Calculate total for percentage
        let total: Double
        switch metric {
        case .requests:
            total = Double(sortedModels.reduce(0) { $0 + $1.value.requests })
        case .tokens:
            total = Double(sortedModels.reduce(0) { $0 + $1.value.tokens })
        }
        
        return sortedModels.enumerated().map { index, pair in
            let percentage: Double
            switch metric {
            case .requests:
                percentage = total > 0 ? Double(pair.value.requests) / total * 100 : 0
            case .tokens:
                percentage = total > 0 ? Double(pair.value.tokens) / total * 100 : 0
            }
            
            return ModelDistributionItem(
                model: pair.key,
                requestCount: pair.value.requests,
                tokenCount: pair.value.tokens,
                percentage: percentage,
                colorIndex: index
            )
        }
    }
    
    /// Calculate distribution from API usage stats (top 10 models)
    /// Used when API data is available, providing consistent data with KPI cards
    /// - Parameters:
    ///   - modelStats: Dictionary of model name to (requests, tokens) tuple from API
    ///   - metric: Sort and calculate percentage by requests or tokens
    static func calculateFromAPIStats(
        modelStats: [String: (requests: Int, tokens: Int)],
        by metric: DistributionMetric
    ) -> [ModelDistributionItem] {
        // Sort by metric and take top 10
        let sortedModels: [(key: String, value: (requests: Int, tokens: Int))]
        switch metric {
        case .requests:
            sortedModels = Array(modelStats.sorted { $0.value.requests > $1.value.requests }.prefix(10))
        case .tokens:
            sortedModels = Array(modelStats.sorted { $0.value.tokens > $1.value.tokens }.prefix(10))
        }
        
        // Calculate total for percentage (from top 10 only, matching existing behavior)
        let total: Double
        switch metric {
        case .requests:
            total = Double(sortedModels.reduce(0) { $0 + $1.value.requests })
        case .tokens:
            total = Double(sortedModels.reduce(0) { $0 + $1.value.tokens })
        }
        
        return sortedModels.enumerated().map { index, pair in
            let percentage: Double
            switch metric {
            case .requests:
                percentage = total > 0 ? Double(pair.value.requests) / total * 100 : 0
            case .tokens:
                percentage = total > 0 ? Double(pair.value.tokens) / total * 100 : 0
            }
            
            return ModelDistributionItem(
                model: pair.key,
                requestCount: pair.value.requests,
                tokenCount: pair.value.tokens,
                percentage: percentage,
                colorIndex: index
            )
        }
    }
    
    enum DistributionMetric: String, CaseIterable, Identifiable {
        case requests
        case tokens
        
        var id: String { rawValue }
        
        var displayName: String {
            switch self {
            case .requests: return "stats.distribution.requests".localized()
            case .tokens: return "stats.distribution.tokens".localized()
            }
        }
    }
}

// MARK: - Daily Trend

/// Data point for daily trend chart
struct DailyTrendItem: Identifiable, Sendable {
    let id: String
    let date: Date
    let dateString: String
    let requestCount: Int
    let inputTokens: Int
    let outputTokens: Int
    let reasoningTokens: Int
    let cachedTokens: Int
    
    var totalTokens: Int { inputTokens + outputTokens + reasoningTokens + cachedTokens }
    
    /// Static date formatter for consistency
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM/dd"
        return formatter
    }()
    
    init(date: Date, requestCount: Int, inputTokens: Int, outputTokens: Int, reasoningTokens: Int = 0, cachedTokens: Int = 0) {
        self.date = date
        self.dateString = Self.dateFormatter.string(from: date)
        self.id = self.dateString
        self.requestCount = requestCount
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.reasoningTokens = reasoningTokens
        self.cachedTokens = cachedTokens
    }
    
    /// Calculate daily trends from logs
    static func calculate(from logs: [RequestLog], timeRange: StatsTimeRange) -> [DailyTrendItem] {
        let calendar = Calendar.current
        var dailyData: [String: (date: Date, requests: Int, input: Int, output: Int, reasoning: Int, cached: Int)] = [:]
        
        // Initialize all days in range with zero values
        for dayOffset in 0..<timeRange.days {
            if let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) {
                let key = dateFormatter.string(from: date)
                let startOfDay = calendar.startOfDay(for: date)
                dailyData[key] = (startOfDay, 0, 0, 0, 0, 0)
            }
        }
        
        // Aggregate logs by day
        for log in logs {
            let key = dateFormatter.string(from: log.timestamp)
            if var data = dailyData[key] {
                data.requests += 1
                data.input += log.inputTokens ?? 0
                data.output += log.outputTokens ?? 0
                // Logs don't currently track detailed token types
                dailyData[key] = data
            }
        }
        
        // Sort by date and return
        return dailyData.values
            .sorted { $0.date < $1.date }
            .map { DailyTrendItem(
                date: $0.date,
                requestCount: $0.requests,
                inputTokens: $0.input,
                outputTokens: $0.output,
                reasoningTokens: $0.reasoning,
                cachedTokens: $0.cached
            ) }
    }
    
    /// Calculate daily trends from API UsageStats
    static func calculateFromAPIStats(usage: UsageData, timeRange: StatsTimeRange) -> [DailyTrendItem] {
        let calendar = Calendar.current
        var dailyData: [String: (date: Date, requests: Int, input: Int, output: Int, reasoning: Int, cached: Int)] = [:]
        
        // Initialize all days in range with zero values
        for dayOffset in 0..<timeRange.days {
            if let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) {
                let key = dateFormatter.string(from: date)
                let startOfDay = calendar.startOfDay(for: date)
                dailyData[key] = (startOfDay, 0, 0, 0, 0, 0)
            }
        }
        
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let fallbackFormatter = ISO8601DateFormatter()
        fallbackFormatter.formatOptions = [.withInternetDateTime]
        
        // Aggregate usage data
        guard let apis = usage.apis else { return [] }
        
        for (_, apiUsage) in apis {
            for (_, modelUsage) in apiUsage.models {
                for detail in modelUsage.details {
                    guard let date = isoFormatter.date(from: detail.timestamp) ?? fallbackFormatter.date(from: detail.timestamp) else {
                        continue
                    }
                    
                    let key = dateFormatter.string(from: date)
                    
                    // Only count if within range and initialized (skip if outside range)
                    if var data = dailyData[key] {
                        data.requests += 1
                        data.input += detail.tokens.inputTokens ?? 0
                        data.output += detail.tokens.outputTokens ?? 0
                        data.reasoning += detail.tokens.reasoningTokens ?? 0
                        data.cached += detail.tokens.cachedTokens ?? 0
                        dailyData[key] = data
                    }
                }
            }
        }
        
        // Sort by date and return
        return dailyData.values
            .sorted { $0.date < $1.date }
            .map { DailyTrendItem(
                date: $0.date,
                requestCount: $0.requests,
                inputTokens: $0.input,
                outputTokens: $0.output,
                reasoningTokens: $0.reasoning,
                cachedTokens: $0.cached
            ) }
    }
}

// MARK: - Hourly Stats

/// Data point for hourly charts
struct HourlyStatsItem: Identifiable, Sendable {
    let id: String
    let hour: Date
    let hourString: String
    let requestCount: Int
    let successCount: Int
    let failedCount: Int
    let inputTokens: Int
    let outputTokens: Int
    let modelBreakdown: [String: Int]
    
    var totalTokens: Int { inputTokens + outputTokens }
    var successRate: Double {
        requestCount > 0 ? Double(successCount) / Double(requestCount) * 100 : 0
    }
    
    private static let hourFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:00"
        return formatter
    }()
    
    init(hour: Date, requestCount: Int, successCount: Int, failedCount: Int,
         inputTokens: Int, outputTokens: Int, modelBreakdown: [String: Int]) {
        self.hour = hour
        self.hourString = Self.hourFormatter.string(from: hour)
        self.id = self.hourString
        self.requestCount = requestCount
        self.successCount = successCount
        self.failedCount = failedCount
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.modelBreakdown = modelBreakdown
    }
    
    /// Calculate hourly stats from logs
    static func calculate(from logs: [RequestLog], hourlyRange: StatsHourlyRange) -> [HourlyStatsItem] {
        let calendar = Calendar.current
        let now = Date()
        var hourlyData: [String: (hour: Date, requests: Int, success: Int, failed: Int, input: Int, output: Int, models: [String: Int])] = [:]
        
        // Initialize all hours in range
        for hourOffset in 0..<hourlyRange.hours {
            if let hour = calendar.date(byAdding: .hour, value: -hourOffset, to: now) {
                let startOfHour = calendar.date(bySetting: .minute, value: 0, of: hour) ?? hour
                let key = hourFormatter.string(from: startOfHour)
                hourlyData[key] = (startOfHour, 0, 0, 0, 0, 0, [:])
            }
        }
        
        // Filter logs within range
        let cutoff = calendar.date(byAdding: .hour, value: -hourlyRange.hours, to: now) ?? now
        let filteredLogs = logs.filter { $0.timestamp >= cutoff }
        
        // Aggregate logs by hour
        for log in filteredLogs {
            let startOfHour = calendar.date(bySetting: .minute, value: 0, of: log.timestamp) ?? log.timestamp
            let key = hourFormatter.string(from: startOfHour)
            
            if var data = hourlyData[key] {
                data.requests += 1
                if log.isSuccess {
                    data.success += 1
                } else {
                    data.failed += 1
                }
                data.input += log.inputTokens ?? 0
                data.output += log.outputTokens ?? 0
                
                if let model = log.model {
                    data.models[model, default: 0] += 1
                }
                hourlyData[key] = data
            }
        }
        
        // Sort by hour and return
        return hourlyData.values
            .sorted { $0.hour < $1.hour }
            .map {
                HourlyStatsItem(
                    hour: $0.hour,
                    requestCount: $0.requests,
                    successCount: $0.success,
                    failedCount: $0.failed,
                    inputTokens: $0.input,
                    outputTokens: $0.output,
                    modelBreakdown: $0.models
                )
            }
    }
}

// MARK: - Channel Stats

/// Statistics for a provider channel (expandable row)
struct ChannelStatsItem: Identifiable, Sendable {
    let id: String
    let provider: String
    let displayName: String
    let totalRequests: Int
    let successfulRequests: Int
    let failedRequests: Int
    let successRate: Double
    let lastRequestTime: Date?
    let modelDetails: [ChannelModelDetail]
    
    /// Color for the provider
    var color: Color {
        AIProvider(rawValue: provider)?.color ?? .gray
    }
    
    /// Calculate channel stats from logs
    static func calculate(from logs: [RequestLog]) -> [ChannelStatsItem] {
        var channelData: [String: (requests: Int, success: Int, failed: Int, lastTime: Date?, models: [String: (requests: Int, success: Int, failed: Int, lastTime: Date?)])] = [:]
        
        for log in logs {
            guard let provider = log.resolvedProvider ?? log.provider else { continue }
            
            var data = channelData[provider] ?? (0, 0, 0, nil, [:])
            data.requests += 1
            if log.isSuccess {
                data.success += 1
            } else {
                data.failed += 1
            }
            
            if data.lastTime == nil || (data.lastTime != nil && log.timestamp > data.lastTime!) {
                data.lastTime = log.timestamp
            }
            
            // Track by model
            if let model = log.resolvedModel ?? log.model {
                var modelData = data.models[model] ?? (0, 0, 0, nil)
                modelData.requests += 1
                if log.isSuccess {
                    modelData.success += 1
                } else {
                    modelData.failed += 1
                }
                if modelData.lastTime == nil || (modelData.lastTime != nil && log.timestamp > modelData.lastTime!) {
                    modelData.lastTime = log.timestamp
                }
                data.models[model] = modelData
            }
            
            channelData[provider] = data
        }
        
        return channelData.map { provider, data in
            let modelDetails = data.models.map { model, modelData in
                ChannelModelDetail(
                    model: model,
                    totalRequests: modelData.requests,
                    successfulRequests: modelData.success,
                    failedRequests: modelData.failed,
                    successRate: modelData.requests > 0 ? Double(modelData.success) / Double(modelData.requests) * 100 : 0,
                    lastRequestTime: modelData.lastTime
                )
            }.sorted { $0.totalRequests > $1.totalRequests }
            
            return ChannelStatsItem(
                id: provider,
                provider: provider,
                displayName: AIProvider(rawValue: provider)?.displayName ?? provider,
                totalRequests: data.requests,
                successfulRequests: data.success,
                failedRequests: data.failed,
                successRate: data.requests > 0 ? Double(data.success) / Double(data.requests) * 100 : 0,
                lastRequestTime: data.lastTime,
                modelDetails: modelDetails
            )
        }.sorted { $0.totalRequests > $1.totalRequests }
    }
}

/// Detail row for a model within a channel
struct ChannelModelDetail: Identifiable, Sendable {
    let id: String
    let model: String
    let totalRequests: Int
    let successfulRequests: Int
    let failedRequests: Int
    let successRate: Double
    let lastRequestTime: Date?
    
    init(model: String, totalRequests: Int, successfulRequests: Int, failedRequests: Int, successRate: Double, lastRequestTime: Date?) {
        self.id = model
        self.model = model
        self.totalRequests = totalRequests
        self.successfulRequests = successfulRequests
        self.failedRequests = failedRequests
        self.successRate = successRate
        self.lastRequestTime = lastRequestTime
    }
}

// MARK: - Failure Analysis

/// Failure statistics for analysis view
struct FailureStatsItem: Identifiable, Sendable {
    let id: String
    let provider: String
    let displayName: String
    let failedCount: Int
    let lastFailTime: Date?
    let topFailedModels: [FailedModelDetail]
    
    /// Color for the provider
    var color: Color {
        AIProvider(rawValue: provider)?.color ?? .gray
    }
    
    /// Calculate failure stats from logs
    static func calculate(from logs: [RequestLog]) -> [FailureStatsItem] {
        let failedLogs = logs.filter { !$0.isSuccess }
        
        var failureData: [String: (count: Int, lastTime: Date?, models: [String: (count: Int, lastTime: Date?, errors: [String])])] = [:]
        
        for log in failedLogs {
            guard let provider = log.resolvedProvider ?? log.provider else { continue }
            
            var data = failureData[provider] ?? (0, nil, [:])
            data.count += 1
            
            if data.lastTime == nil || (data.lastTime != nil && log.timestamp > data.lastTime!) {
                data.lastTime = log.timestamp
            }
            
            // Track by model
            if let model = log.resolvedModel ?? log.model {
                var modelData = data.models[model] ?? (0, nil, [])
                modelData.count += 1
                if modelData.lastTime == nil || (modelData.lastTime != nil && log.timestamp > modelData.lastTime!) {
                    modelData.lastTime = log.timestamp
                }
                if let error = log.errorMessage, !modelData.errors.contains(error) {
                    modelData.errors.append(error)
                }
                data.models[model] = modelData
            }
            
            failureData[provider] = data
        }
        
        return failureData.map { provider, data in
            let topModels = data.models.map { model, modelData in
                FailedModelDetail(
                    model: model,
                    failedCount: modelData.count,
                    lastFailTime: modelData.lastTime,
                    recentErrors: Array(modelData.errors.prefix(3))
                )
            }.sorted { $0.failedCount > $1.failedCount }
            
            return FailureStatsItem(
                id: provider,
                provider: provider,
                displayName: AIProvider(rawValue: provider)?.displayName ?? provider,
                failedCount: data.count,
                lastFailTime: data.lastTime,
                topFailedModels: topModels
            )
        }.sorted { $0.failedCount > $1.failedCount }
    }
}

/// Detail row for a failed model
struct FailedModelDetail: Identifiable, Sendable {
    let id: String
    let model: String
    let failedCount: Int
    let lastFailTime: Date?
    let recentErrors: [String]
    
    init(model: String, failedCount: Int, lastFailTime: Date?, recentErrors: [String]) {
        self.id = model
        self.model = model
        self.failedCount = failedCount
        self.lastFailTime = lastFailTime
        self.recentErrors = recentErrors
    }
}

// MARK: - Stacked Model Data for Charts

/// For stacked bar charts showing multiple models
struct StackedModelDataPoint: Identifiable {
    let id = UUID()
    let timeKey: String
    let model: String
    let value: Int
    let color: Color
}

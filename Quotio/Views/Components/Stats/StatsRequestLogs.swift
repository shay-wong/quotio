//
//  StatsRequestLogs.swift
//  Quotio
//

import SwiftUI
import Combine
import Foundation

struct StatsRequestLogs: View {
    let logs: [RequestLog]
    
    @State private var aggregatedRows: [AggregatedRequestRow] = []
    @State private var currentPage = 1
    @State private var rowsPerPage = 10
    @State private var refreshInterval: TimeInterval = 0
    @State private var lastRefreshTime = Date()
    @State private var sortOrder: [KeyPathComparator<AggregatedRequestRow>] = []
    
    let pageOptions = [10, 20, 50]
    let refreshOptions: [TimeInterval] = [0, 5, 10, 30, 60]
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
            
            VStack(spacing: 0) {
                if aggregatedRows.isEmpty {
                    emptyState
                } else {
                    logsTable
                }
            }
            .frame(minHeight: 300)
            
            footerView
        }
        .padding()
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2)
        .task(id: logs) {
            updateAggregatedRows()
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            handleAutoRefresh()
        }
    }
    
    private var headerView: some View {
        HStack {
            StatsTableHeader(
                title: "stats.logs.title".localized(),
                subtitle: "stats.logs.subtitle".localized()
            )
            
            Spacer()
            
            HStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Picker("", selection: $refreshInterval) {
                    Text("Off").tag(TimeInterval(0))
                    Text("5s").tag(TimeInterval(5))
                    Text("10s").tag(TimeInterval(10))
                    Text("30s").tag(TimeInterval(30))
                    Text("60s").tag(TimeInterval(60))
                }
                .labelsHidden()
                .frame(width: 70)
                .controlSize(.small)
            }
        }
        .padding(.bottom, 12)
    }
    
    private var logsTable: some View {
        Table(paginatedRows, sortOrder: $sortOrder) {
            TableColumn("#", value: \.index) { row in
                Text("\(row.index)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(width: 30, alignment: .leading)
            }
            .width(30)
            
            TableColumn("API", value: \.provider) { row in
                if let provider = AIProvider(rawValue: row.provider) {
                    HStack(spacing: 4) {
                        Image(systemName: provider.menuBarSymbol.isEmpty ? "server.rack" : provider.iconName)
                        Text(provider.displayName)
                    }
                    .font(.caption)
                    .foregroundStyle(provider.color)
                } else {
                    Text(row.provider)
                        .font(.caption)
                }
            }
            .width(min: 80, ideal: 100)
            
            TableColumn("Model", value: \.model) { row in
                Text(row.model)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .width(min: 100, ideal: 150)
            
            TableColumn("Source", value: \.source) { row in
                Text(row.source)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .width(min: 60, ideal: 80)
            
            TableColumn("Status") { row in
                HStack(spacing: 6) {
                    Text(row.successRate >= 0.9 ? "OK" : "Warn")
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(row.successRate >= 0.9 ? Color.green.opacity(0.2) : Color.red.opacity(0.2))
                        .foregroundStyle(row.successRate >= 0.9 ? .green : .red)
                        .clipShape(Capsule())
                    
                    SuccessRateBadge(rate: row.successRate)
                }
            }
            .width(100)
            
            TableColumn("History") { row in
                StatusBarsView(states: row.recentStatus, limit: 10)
            }
            .width(80)
            
            TableColumn("Count", value: \.requestCount) { row in
                Text("\(row.requestCount)")
                    .font(.caption.monospacedDigit())
            }
            .width(50)
            
            TableColumn("Tokens") { row in
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.totalTokens.formattedCompact)
                        .font(.caption.monospacedDigit().bold())
                    
                    HStack(spacing: 4) {
                        Label(row.inputTokens.formattedCompact, systemImage: "arrow.up")
                            .foregroundStyle(.secondary)
                        Label(row.outputTokens.formattedCompact, systemImage: "arrow.down")
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption2)
                    .labelStyle(.iconOnly)
                }
            }
            .width(90)
            
            TableColumn("Time", value: \.averageDuration) { row in
                Text("\(Int(row.averageDuration))ms")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .width(60)
            
            TableColumn("Action") { _ in
                StatsActionButton(icon: "ellipsis") {
                }
            }
            .width(40)
        }
        .tableStyle(.inset)
        .scrollContentBackground(.hidden)
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noRequests".localized(),
            systemImage: "chart.bar.xaxis",
            description: Text("stats.noRequestsDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var footerView: some View {
        HStack {
            HStack(spacing: 8) {
                Text("Rows per page:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                
                Picker("", selection: $rowsPerPage) {
                    ForEach(pageOptions, id: \.self) { count in
                        Text("\(count)").tag(count)
                    }
                }
                .labelsHidden()
                .frame(width: 60)
                .controlSize(.small)
                .onChange(of: rowsPerPage) { _, _ in
                    currentPage = 1
                }
            }
            
            Spacer()
            
            HStack(spacing: 12) {
                Button {
                    if currentPage > 1 { currentPage -= 1 }
                } label: {
                    Image(systemName: "chevron.left")
                }
                .disabled(currentPage <= 1)
                
                Text("Page \(currentPage) of \(totalPages)")
                    .font(.caption)
                    .monospacedDigit()
                
                Button {
                    if currentPage < totalPages { currentPage += 1 }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .disabled(currentPage >= totalPages)
            }
        }
        .padding(.top, 12)
    }
    
    private var totalPages: Int {
        max(1, Int(ceil(Double(aggregatedRows.count) / Double(rowsPerPage))))
    }
    
    private var paginatedRows: [AggregatedRequestRow] {
        let sorted = aggregatedRows.sorted(using: sortOrder)
        let startIndex = (currentPage - 1) * rowsPerPage
        guard startIndex < sorted.count else { return [] }
        let endIndex = min(startIndex + rowsPerPage, sorted.count)
        return Array(sorted[startIndex..<endIndex])
    }
    
    private func updateAggregatedRows() {
        let grouped = Dictionary(grouping: logs) { log in
            GroupKey(
                provider: log.resolvedProvider ?? log.provider ?? "Unknown",
                model: log.resolvedModel ?? log.model ?? "Unknown",
                source: log.endpoint
            )
        }
        
        var rows: [AggregatedRequestRow] = []
        
        for (key, groupLogs) in grouped {
            let totalReqs = groupLogs.count
            let successCount = groupLogs.filter { $0.isSuccess }.count
            let successRate = totalReqs > 0 ? Double(successCount) / Double(totalReqs) : 0
            
            let inputTokens = groupLogs.reduce(0) { $0 + ($1.inputTokens ?? 0) }
            let outputTokens = groupLogs.reduce(0) { $0 + ($1.outputTokens ?? 0) }
            let totalTokens = inputTokens + outputTokens
            
            let totalDuration = groupLogs.reduce(0) { $0 + $1.durationMs }
            let avgDuration = totalReqs > 0 ? Double(totalDuration) / Double(totalReqs) : 0
            
            let sortedLogs = groupLogs.sorted { $0.timestamp > $1.timestamp }
            let recentStatus = sortedLogs.prefix(10).map { $0.isSuccess }
            
            rows.append(AggregatedRequestRow(
                provider: key.provider,
                model: key.model,
                source: key.source,
                requestCount: totalReqs,
                successRate: successRate,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                totalTokens: totalTokens,
                averageDuration: avgDuration,
                recentStatus: Array(recentStatus),
                lastActive: sortedLogs.first?.timestamp ?? Date()
            ))
        }
        
        self.aggregatedRows = rows.sorted { $0.lastActive > $1.lastActive }
            .enumerated()
            .map { index, row in
                var r = row
                r.index = index + 1
                return r
            }
    }
    
    private func handleAutoRefresh() {
        guard refreshInterval > 0 else { return }
        let now = Date()
        if now.timeIntervalSince(lastRefreshTime) >= refreshInterval {
            updateAggregatedRows()
            lastRefreshTime = now
        }
    }
}

struct GroupKey: Hashable {
    let provider: String
    let model: String
    let source: String
}

struct AggregatedRequestRow: Identifiable, Equatable, Sendable {
    let id = UUID()
    var index: Int = 0
    let provider: String
    let model: String
    let source: String
    let requestCount: Int
    let successRate: Double
    let inputTokens: Int
    let outputTokens: Int
    let totalTokens: Int
    let averageDuration: Double
    let recentStatus: [Bool]
    let lastActive: Date
}

#Preview {
    StatsRequestLogs(logs: [])
        .frame(width: 800, height: 600)
}

//
//  FailureAnalysisView.swift
//  Quotio
//

import SwiftUI

struct FailureAnalysisView: View {
    let data: [FailureStatsItem]
    
    var body: some View {
        GroupBox {
            if data.isEmpty {
                emptyState
            } else {
                tableContent
            }
        } label: {
            Text("stats.failureAnalysis".localized())
                .font(.headline)
        }
    }
    
    private var emptyState: some View {
        ContentUnavailableView(
            "stats.noFailures".localized(),
            systemImage: "checkmark.circle",
            description: Text("stats.noFailuresDescription".localized())
        )
        .frame(height: 200)
    }
    
    private var tableContent: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(data) { item in
                    FailureRow(item: item)
                    if item.id != data.last?.id {
                        Divider()
                    }
                }
            }
        }
        .frame(maxHeight: 250)
    }
}

private struct FailureRow: View {
    let item: FailureStatsItem
    @State private var isExpanded = false
    
    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            modelDetailsList
        } label: {
            failureHeader
        }
        .padding(.vertical, 4)
    }
    
    private var failureHeader: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(item.color)
                .frame(width: 8, height: 8)
            
            Text(item.displayName)
                .font(.subheadline.weight(.medium))
                .frame(width: 100, alignment: .leading)
            
            Spacer()
            
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
                Text("\(item.failedCount)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.red)
            }
            
            if let lastTime = item.lastFailTime {
                Text(lastTime, style: .relative)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 80, alignment: .trailing)
            }
        }
    }
    
    private var modelDetailsList: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(item.topFailedModels.prefix(5)) { detail in
                FailedModelRow(detail: detail)
            }
        }
        .padding(.leading, 20)
        .padding(.vertical, 4)
    }
}

private struct FailedModelRow: View {
    let detail: FailedModelDetail
    
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(detail.model)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                
                Spacer()
                
                Text("\(detail.failedCount) " + "stats.failures".localized())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.red)
            }
            
            if !detail.recentErrors.isEmpty {
                Text(detail.recentErrors.first ?? "")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    FailureAnalysisView(data: [])
        .frame(width: 500, height: 400)
        .padding()
}

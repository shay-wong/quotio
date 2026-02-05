//
//  StatsSharedComponents.swift
//  Quotio
//
//  Created on 2026-02-06.
//  Shared interaction components for Stats module
//

import SwiftUI

// MARK: - Status Bars View

/// Displays 12 success/fail status bars
/// - Parameters:
///   - states: Array of 12 boolean values (true = success/green, false = fail/red)
///   - limit: Maximum number of bars to display (default 12)
@MainActor
struct StatusBarsView: View {
    let states: [Bool]
    let limit: Int
    
    init(states: [Bool], limit: Int = 12) {
        self.states = states
        self.limit = limit
    }
    
    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<min(states.count, limit), id: \.self) { index in
                Rectangle()
                    .fill(states[index] ? Color.green : Color.red)
                    .frame(width: 3, height: 12)
            }
        }
    }
}

// MARK: - Success Rate Badge

/// Displays success rate with color-coded badge
/// - Green: > 95%
/// - Yellow/Orange: > 80%
/// - Red: <= 80%
@MainActor
struct SuccessRateBadge: View {
    let rate: Double
    
    private var badgeColor: Color {
        if rate > 0.95 {
            return .green
        } else if rate > 0.80 {
            return .orange
        } else {
            return .red
        }
    }
    
    private var rateText: String {
        String(format: "%.1f%%", rate * 100)
    }
    
    var body: some View {
        Text(rateText)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(badgeColor)
            )
    }
}

// MARK: - Stats Action Button

/// Standard action button for stats tables (copy, disable, etc.)
@MainActor
struct StatsActionButton: View {
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .help(icon == "doc.on.doc" ? "Copy" : "Disable")
    }
}

// MARK: - Stats Table Header

/// Header component for stats table cards
@MainActor
struct StatsTableHeader: View {
    let title: String
    let subtitle: String
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .foregroundColor(.primary)
            
            Text(subtitle)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }
}

// MARK: - Previews

#Preview("Status Bars - Mixed") {
    StatusBarsView(
        states: [true, true, false, true, true, true, false, false, true, true, true, false],
        limit: 12
    )
    .padding()
}

#Preview("Status Bars - All Success") {
    StatusBarsView(
        states: Array(repeating: true, count: 12),
        limit: 12
    )
    .padding()
}

#Preview("Success Rate Badges") {
    VStack(spacing: 12) {
        HStack(spacing: 16) {
            SuccessRateBadge(rate: 0.98)
            Text("High (>95%)")
        }
        
        HStack(spacing: 16) {
            SuccessRateBadge(rate: 0.87)
            Text("Medium (>80%)")
        }
        
        HStack(spacing: 16) {
            SuccessRateBadge(rate: 0.65)
            Text("Low (<=80%)")
        }
    }
    .padding()
}

#Preview("Action Buttons") {
    HStack(spacing: 16) {
        StatsActionButton(icon: "doc.on.doc") {
            print("Copy")
        }
        
        StatsActionButton(icon: "nosign") {
            print("Disable")
        }
    }
    .padding()
}

#Preview("Table Header") {
    StatsTableHeader(
        title: "Top Models",
        subtitle: "Most frequently used models"
    )
    .padding()
    .frame(width: 300)
}

//
//  ConfigSyncSheet.swift
//  Quotio
//
//  Sheet for resolving configuration differences between file and local cache.
//

import SwiftUI

struct ConfigSyncSheet: View {
    @Environment(\.dismiss) var dismiss
    
    // NOTE: Assuming ConfigDifference is defined in CustomProviderService
    // If not, it should be defined as:
    // struct ConfigDifference {
    //     let onlyInConfig: [String]
    //     let onlyInCache: [String]
    //     let different: [String]
    // }
    let difference: CustomProviderService.ConfigDifference
    let onSyncFromConfig: () -> Void
    let onSyncFromCache: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            headerView
                .background(Color(nsColor: .windowBackgroundColor))
            
            Divider()
            
            ScrollView {
                VStack(spacing: 24) {
                    if !difference.onlyInConfig.isEmpty {
                        providerSectionView(
                            title: "configSync.sheet.onlyInConfig".localized(),
                            icon: "doc.text",
                            color: .blue,
                            providers: difference.onlyInConfig
                        )
                    }
                    
                    if !difference.onlyInCache.isEmpty {
                        providerSectionView(
                            title: "configSync.sheet.onlyInCache".localized(),
                            icon: "internaldrive",
                            color: .orange,
                            providers: difference.onlyInCache
                        )
                    }
                    
                    if !difference.different.isEmpty {
                        differenceSectionView(
                            title: "configSync.sheet.different".localized(),
                            icon: "exclamationmark.triangle",
                            color: .yellow,
                            differences: difference.different
                        )
                    }
                    
                    if !difference.fieldDifferences.isEmpty {
                        fieldDifferenceSectionView(
                            title: "configSync.sheet.fieldDifferences".localized(),
                            icon: "slider.horizontal.3",
                            color: .purple,
                            fields: difference.fieldDifferences
                        )
                    }
                }
                .padding(24)
            }
            .background(Color(nsColor: .controlBackgroundColor))
            
            Divider()
            
            footerView
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(width: 500, height: 550)
    }
    
    // MARK: - Components
    
    private var headerView: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [.blue.opacity(0.15), .purple.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 48, height: 48)
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    )
                
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 24))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, .purple],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: .blue.opacity(0.3), radius: 4, x: 0, y: 2)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("configSync.sheet.title".localized())
                    .font(.system(size: 18, weight: .semibold))
                
                Text("configSync.sheet.description".localized())
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
            
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary.opacity(0.8))
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside { NSCursor.pointingHand.push() } else { NSCursor.pop() }
            }
        }
        .padding(20)
    }
    
    private func providerSectionView(title: String, icon: String, color: Color, providers: [CustomProvider]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(color)
            
            VStack(spacing: 8) {
                ForEach(providers) { provider in
                    HStack {
                        Text(provider.name)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Text(provider.type.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
                    )
                }
            }
        }
        .padding(16)
        .background(color.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(color.opacity(0.2), lineWidth: 1)
        )
    }
    
    private func differenceSectionView(title: String, icon: String, color: Color, differences: [(config: CustomProvider, cache: CustomProvider)]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(color)
            
            VStack(spacing: 8) {
                ForEach(differences, id: \.config.id) { diff in
                    HStack {
                        Text(diff.config.name)
                            .font(.system(.body, design: .monospaced))
                        Spacer()
                        Text(diff.config.type.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
                    )
                }
            }
        }
        .padding(16)
        .background(color.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(color.opacity(0.2), lineWidth: 1)
        )
    }
    
    private func fieldDifferenceSectionView(title: String, icon: String, color: Color, fields: [ConfigFieldDifference]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(color)
            
            VStack(spacing: 8) {
                ForEach(fields) { field in
                    fieldDifferenceRow(field)
                }
            }
        }
        .padding(16)
        .background(color.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(color.opacity(0.2), lineWidth: 1)
        )
    }
    
    private func fieldDifferenceRow(_ field: ConfigFieldDifference) -> some View {
        HStack(spacing: 0) {
            Text(field.field.displayName)
                .font(.system(.body, weight: .medium))
                .frame(width: 120, alignment: .leading)
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 2) {
                fieldValueLabel(value: field.appValue, icon: "internaldrive", color: .orange)
                fieldValueLabel(value: field.configValue, icon: "doc.text", color: .blue)
            }
        }
        .padding(12)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 1)
        )
    }
    
    private func fieldValueLabel(value: String?, icon: String, color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundStyle(color)
            Text(value ?? "configSync.sheet.unknown".localized())
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(value != nil ? .primary : .secondary)
        }
    }
    
    private var footerView: some View {
        HStack(spacing: 12) {
            Button {
                onSyncFromCache()
                dismiss()
            } label: {
                Text("configSync.sheet.fromCache".localized())
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            
            Button {
                onSyncFromConfig()
                dismiss()
            } label: {
                Text("configSync.sheet.fromConfig".localized())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(20)
    }
}

#Preview {
    ConfigSyncSheet(
        difference: CustomProviderService.ConfigDifference(
            onlyInConfig: [
                CustomProvider(name: "New Provider", type: .openaiCompatibility)
            ],
            onlyInCache: [
                CustomProvider(name: "Old Provider", type: .claudeCompatibility)
            ],
            different: [
                (config: CustomProvider(name: "Modified Provider", type: .openaiCompatibility),
                 cache: CustomProvider(name: "Modified Provider", type: .openaiCompatibility))
            ],
            fieldDifferences: [
                ConfigFieldDifference(field: .port, appValue: "8080", configValue: "9090"),
                ConfigFieldDifference(field: .strategy, appValue: nil, configValue: "priority")
            ]
        ),
        onSyncFromConfig: {},
        onSyncFromCache: {}
    )
}

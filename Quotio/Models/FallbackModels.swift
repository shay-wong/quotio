//
//  FallbackModels.swift
//  Quotio - Model Fallback Configuration
//

import Foundation
import SwiftUI

// MARK: - Model Type

/// Model type for fallback compatibility checking
/// Only models of the same type can be in a fallback chain
enum ModelType: String, Codable, Sendable, CaseIterable {
    case claude      // claude, opus, sonnet, haiku
    case gpt         // gpt-*, o1-*, o3-*, o4-*
    case gemini      // gemini-*
    case compatible  // glm, qwen, deepseek, and other OpenAI-compatible models

    var displayName: String {
        switch self {
        case .claude: return "Claude"
        case .gpt: return "GPT"
        case .gemini: return "Gemini"
        case .compatible: return "Compatible"
        }
    }

    /// Detect model type from model name
    static func detect(from modelName: String) -> ModelType {
        let lower = modelName.lowercased()

        // Claude family
        let claudeKeywords = ["claude", "opus", "sonnet", "haiku"]
        if claudeKeywords.contains(where: { lower.contains($0) }) {
            return .claude
        }

        // GPT family
        if lower.hasPrefix("gpt") || lower.hasPrefix("o1") || lower.hasPrefix("o3") || lower.hasPrefix("o4") {
            return .gpt
        }

        // Gemini family
        if lower.contains("gemini") {
            return .gemini
        }

        // Default to compatible (OpenAI-compatible format)
        return .compatible
    }

    /// Check if two model names are compatible for fallback
    static func areCompatible(_ model1: String, _ model2: String) -> Bool {
        detect(from: model1) == detect(from: model2)
    }
}

// MARK: - Fallback Entry

/// A single entry in a fallback chain, representing a Provider + Model combination
struct FallbackEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let provider: AIProvider
    let modelId: String
    var priority: Int
    var isEnabled: Bool
    /// Transforms tool names between lowercase (OpenCode) and PascalCase (Anthropic API)
    var transformToolNames: Bool

    init(id: UUID = UUID(), provider: AIProvider, modelId: String, priority: Int, isEnabled: Bool = true, transformToolNames: Bool = false) {
        self.id = id
        self.provider = provider
        self.modelId = modelId
        self.priority = priority
        self.isEnabled = isEnabled
        self.transformToolNames = transformToolNames
    }

    // Backward compatible decoding: isEnabled defaults to true, transformToolNames defaults to false if missing
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        provider = try container.decode(AIProvider.self, forKey: .provider)
        modelId = try container.decode(String.self, forKey: .modelId)
        priority = try container.decode(Int.self, forKey: .priority)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        transformToolNames = try container.decodeIfPresent(Bool.self, forKey: .transformToolNames) ?? false
    }

    private enum CodingKeys: String, CodingKey {
        case id, provider, modelId, priority, isEnabled, transformToolNames
    }

    /// Display name for UI
    var displayName: String {
        "\(provider.displayName) → \(modelId)"
    }
}

// MARK: - Virtual Model

/// A virtual model with a fallback chain
/// Example: "quotio-opus-4-6-thinking" with fallback entries:
///   1. Antigravity → gemini-claude-opus-4-6-thinking
///   2. Kiro → kiro-claude-opus-4-6-agentic
///   3. Claude Code → claude-opus-4-6-thinking
struct VirtualModel: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var fallbackEntries: [FallbackEntry]
    var isEnabled: Bool

    init(id: UUID = UUID(), name: String, fallbackEntries: [FallbackEntry] = [], isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.fallbackEntries = fallbackEntries
        self.isEnabled = isEnabled
    }

    /// Get entries sorted by priority (includes disabled entries - for UI/management)
    var sortedEntries: [FallbackEntry] {
        fallbackEntries.sorted { $0.priority < $1.priority }
    }

    /// Get enabled entries sorted by priority (for routing - excludes disabled entries)
    var enabledSortedEntries: [FallbackEntry] {
        fallbackEntries.filter { $0.isEnabled }.sorted { $0.priority < $1.priority }
    }

    /// Check if any entry is enabled
    var hasEnabledEntries: Bool {
        fallbackEntries.contains { $0.isEnabled }
    }

    /// Effective enabled state: model is enabled AND has at least one enabled entry
    var isEffectivelyEnabled: Bool {
        isEnabled && hasEnabledEntries
    }

    /// Add a new entry at the end of the chain
    mutating func addEntry(provider: AIProvider, modelId: String, transformToolNames: Bool = false) {
        let nextPriority = (fallbackEntries.map(\.priority).max() ?? 0) + 1
        let entry = FallbackEntry(provider: provider, modelId: modelId, priority: nextPriority, transformToolNames: transformToolNames)
        fallbackEntries.append(entry)
    }

    /// Remove an entry by ID
    mutating func removeEntry(id: UUID) {
        fallbackEntries.removeAll { $0.id == id }
        reorderPriorities()
    }

    /// Move entry from one position to another
    mutating func moveEntry(from source: IndexSet, to destination: Int) {
        var sorted = sortedEntries
        sorted.move(fromOffsets: source, toOffset: destination)

        // Update priorities based on new order
        for (index, var entry) in sorted.enumerated() {
            entry.priority = index + 1
            if let existingIndex = fallbackEntries.firstIndex(where: { $0.id == entry.id }) {
                fallbackEntries[existingIndex].priority = entry.priority
            }
        }
    }

    /// Reorder priorities to be sequential (1, 2, 3, ...)
    private mutating func reorderPriorities() {
        let sorted = sortedEntries
        for (index, entry) in sorted.enumerated() {
            if let existingIndex = fallbackEntries.firstIndex(where: { $0.id == entry.id }) {
                fallbackEntries[existingIndex].priority = index + 1
            }
        }
    }
}

// MARK: - Fallback Configuration

/// Global fallback configuration
struct FallbackConfiguration: Codable, Sendable {
    var isEnabled: Bool
    var virtualModels: [VirtualModel]

    init(isEnabled: Bool = false, virtualModels: [VirtualModel] = []) {
        self.isEnabled = isEnabled
        self.virtualModels = virtualModels
    }

    /// Find a virtual model by name
    func findVirtualModel(name: String) -> VirtualModel? {
        virtualModels.first { $0.name == name && $0.isEnabled }
    }

    /// Get all enabled virtual model names
    var enabledModelNames: [String] {
        virtualModels.filter(\.isEnabled).map(\.name)
    }
}

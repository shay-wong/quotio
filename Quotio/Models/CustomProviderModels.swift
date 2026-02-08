//
//  CustomProviderModels.swift
//  Quotio - CLIProxyAPI GUI Wrapper
//
//  Models for custom AI providers (OpenAI-compatible, Claude, Gemini, Codex compatibility modes)
//

import Foundation
import SwiftUI

// MARK: - Custom Provider Type

/// Types of compatibility providers supported by CLIProxyAPI
enum CustomProviderType: String, CaseIterable, Codable, Identifiable, Sendable {
    case openaiCompatibility = "openai-compatibility"
    case claudeCompatibility = "claude-api-key"
    case geminiCompatibility = "gemini-api-key"
    case codexCompatibility = "codex-api-key"
    case glmCompatibility = "glm-api-key"

    var id: String { rawValue }

    nonisolated var displayName: String {
        switch self {
        case .openaiCompatibility: return "OpenAI Compatible"
        case .claudeCompatibility: return "Claude Compatible"
        case .geminiCompatibility: return "Gemini Compatible"
        case .codexCompatibility: return "Codex Compatible"
        case .glmCompatibility: return "GLM Compatible"
        }
    }
    
    @MainActor
    var localizedDisplayName: String {
        switch self {
        case .openaiCompatibility: return "customProviders.type.openai".localized()
        case .claudeCompatibility: return "customProviders.type.claude".localized()
        case .geminiCompatibility: return "customProviders.type.gemini".localized()
        case .codexCompatibility: return "customProviders.type.codex".localized()
        case .glmCompatibility: return "customProviders.type.glm".localized()
        }
    }
    
    var description: String {
        switch self {
        case .openaiCompatibility:
            return "OpenRouter, Ollama, LM Studio, vLLM, or any OpenAI-compatible API"
        case .claudeCompatibility:
            return "Anthropic API or Claude-compatible providers"
        case .geminiCompatibility:
            return "Google Gemini API or Gemini-compatible providers"
        case .codexCompatibility:
            return "Custom Codex-compatible endpoints"
        case .glmCompatibility:
            return "GLM (BigModel.cn) API"
        }
    }
    
    @MainActor
    var localizedDescription: String {
        switch self {
        case .openaiCompatibility: return "customProviders.type.openai.desc".localized()
        case .claudeCompatibility: return "customProviders.type.claude.desc".localized()
        case .geminiCompatibility: return "customProviders.type.gemini.desc".localized()
        case .codexCompatibility: return "customProviders.type.codex.desc".localized()
        case .glmCompatibility: return "customProviders.type.glm.desc".localized()
        }
    }
    
    var providerIconName: String {
        switch self {
        case .openaiCompatibility: return "openai"
        case .claudeCompatibility: return "claude"
        case .geminiCompatibility: return "gemini"
        case .codexCompatibility: return "openai"
        case .glmCompatibility: return "glm"
        }
    }
    
    var menuBarIconName: String {
        switch self {
        case .openaiCompatibility: return "openai-menubar"
        case .claudeCompatibility: return "claude-menubar"
        case .geminiCompatibility: return "gemini-menubar"
        case .codexCompatibility: return "openai-menubar"
        case .glmCompatibility: return "glm-menubar"
        }
    }
    
    var color: Color {
        switch self {
        case .openaiCompatibility: return Color(hex: "10A37F") ?? .green
        case .claudeCompatibility: return Color(hex: "D97706") ?? .orange
        case .geminiCompatibility: return Color(hex: "4285F4") ?? .blue
        case .codexCompatibility: return Color(hex: "10A37F") ?? .green
        case .glmCompatibility: return Color(hex: "3B82F6") ?? .blue
        }
    }
    
    /// Whether this provider type requires a base URL
    nonisolated var requiresBaseURL: Bool {
        switch self {
        case .openaiCompatibility, .codexCompatibility:
            return true
        case .claudeCompatibility, .geminiCompatibility, .glmCompatibility:
            return false
        }
    }
    
    nonisolated var defaultBaseURL: String? {
        switch self {
        case .claudeCompatibility:
            return "https://api.anthropic.com"
        case .geminiCompatibility:
            return "https://generativelanguage.googleapis.com"
        case .glmCompatibility:
            return "https://bigmodel.cn"
        case .openaiCompatibility, .codexCompatibility:
            return nil
        }
    }
    
    /// Whether this provider type supports model alias mapping
    var supportsModelMapping: Bool {
        switch self {
        case .openaiCompatibility, .claudeCompatibility:
            return true
        case .geminiCompatibility, .codexCompatibility, .glmCompatibility:
            return false
        }
    }

    /// Whether this provider type supports custom headers
    var supportsCustomHeaders: Bool {
        switch self {
        case .openaiCompatibility, .codexCompatibility, .geminiCompatibility, .claudeCompatibility:
            return true
        case .glmCompatibility:
            return false
        }
    }
}

// MARK: - API Key Entry

/// A single API key with optional proxy configuration
struct CustomAPIKeyEntry: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var apiKey: String
    var proxyURL: String?
    
    nonisolated init(id: UUID = UUID(), apiKey: String, proxyURL: String? = nil) {
        self.id = id
        self.apiKey = apiKey
        self.proxyURL = proxyURL
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case apiKey = "api-key"
        case proxyURL = "proxy-url"
    }
    
    /// Masked API key for display (shows first 8 and last 4 characters)
    var maskedKey: String {
        guard apiKey.count > 12 else {
            return String(repeating: "•", count: apiKey.count)
        }
        let prefix = String(apiKey.prefix(8))
        let suffix = String(apiKey.suffix(4))
        return "\(prefix)...\(suffix)"
    }
}

// MARK: - Model Mapping

/// Maps an upstream model name to a local alias with optional thinking budget
struct ModelMapping: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var alias: String
    var thinkingBudget: String?
    
    nonisolated init(id: UUID = UUID(), name: String, alias: String, thinkingBudget: String? = nil) {
        self.id = id
        self.name = name
        self.alias = alias
        self.thinkingBudget = thinkingBudget
    }
    
    enum CodingKeys: String, CodingKey {
        case id, name, alias
        case thinkingBudget = "thinking-budget"
    }
    
    var effectiveAlias: String {
        guard let budget = thinkingBudget, !budget.isEmpty else { return alias }
        return "\(alias)(\(budget))"
    }
}

// MARK: - Custom Header

/// A custom HTTP header for Gemini-compatible providers
struct CustomHeader: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var key: String
    var value: String
    
    nonisolated init(id: UUID = UUID(), key: String, value: String) {
        self.id = id
        self.key = key
        self.value = value
    }
    
    enum CodingKeys: String, CodingKey {
        case id, key, value
    }
}

// MARK: - Custom Provider

/// A user-defined custom provider configuration
struct CustomProvider: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var type: CustomProviderType
    var baseURL: String
    var prefix: String?
    var apiKeys: [CustomAPIKeyEntry]
    var models: [ModelMapping]
    var headers: [CustomHeader]  // Only used for Gemini-compatible
    var isEnabled: Bool
    var createdAt: Date
    var updatedAt: Date
    
    nonisolated init(
        id: UUID = UUID(),
        name: String,
        type: CustomProviderType,
        baseURL: String = "",
        prefix: String? = nil,
        apiKeys: [CustomAPIKeyEntry] = [],
        models: [ModelMapping] = [],
        headers: [CustomHeader] = [],
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.baseURL = baseURL.isEmpty ? (type.defaultBaseURL ?? "") : baseURL
        self.prefix = prefix?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true ? nil : prefix
        self.apiKeys = apiKeys
        self.models = models
        self.headers = headers
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    enum CodingKeys: String, CodingKey {
        case id, name, type
        case baseURL = "base-url"
        case prefix
        case apiKeys = "api-keys"
        case models, headers
        case isEnabled = "is-enabled"
        case createdAt = "created-at"
        case updatedAt = "updated-at"
    }
    
    /// Validate the provider configuration
    func validate() -> [String] {
        var errors: [String] = []
        
        if name.trimmingCharacters(in: .whitespaces).isEmpty {
            errors.append("Provider name is required")
        }
        
        if type.requiresBaseURL && baseURL.trimmingCharacters(in: .whitespaces).isEmpty {
            errors.append("Base URL is required for \(type.displayName)")
        }
        
        if !baseURL.isEmpty {
            if let url = URL(string: baseURL), url.scheme == nil || url.host == nil {
                errors.append("Invalid base URL format")
            }
        }
        
        if apiKeys.isEmpty {
            errors.append("At least one API key is required")
        }
        
        for (index, key) in apiKeys.enumerated() {
            if key.apiKey.trimmingCharacters(in: .whitespaces).isEmpty {
                errors.append("API key #\(index + 1) is empty")
            }
        }
        
        return errors
    }
    
    /// Check if provider is valid
    var isValid: Bool {
        validate().isEmpty
    }
}

// MARK: - YAML Generation Extensions

extension CustomProvider {
    /// Generate YAML config block for this provider
    func toYAMLBlock() -> String {
        switch type {
        case .openaiCompatibility:
            return generateOpenAICompatibilityYAML()
        case .claudeCompatibility:
            return generateClaudeCompatibilityYAML()
        case .geminiCompatibility:
            return generateGeminiCompatibilityYAML()
        case .codexCompatibility:
            return generateCodexCompatibilityYAML()
        case .glmCompatibility:
            return generateGlmCompatibilityYAML()
        }
    }

    private func generateOpenAICompatibilityYAML() -> String {
        var yaml = "  - name: \"\(escapedName)\"\n"
        yaml += "    base-url: \"\(baseURL)\"\n"

        if let prefix, !prefix.isEmpty {
            yaml += "    prefix: \"\(prefix)\"\n"
        }
            
        if !headers.isEmpty {
            yaml += "    headers:\n"
            for header in headers {
                yaml += "      \(header.key): \"\(header.value)\"\n"
            }
        }
        
        if !apiKeys.isEmpty {
            yaml += "    api-key-entries:\n"
            for key in apiKeys {
                yaml += "      - api-key: \"\(key.apiKey)\"\n"
                if let proxyURL = key.proxyURL, !proxyURL.isEmpty {
                    yaml += "        proxy-url: \"\(proxyURL)\"\n"
                }
            }
        }
            
        if !models.isEmpty {
            yaml += "    models:\n"
            for model in models {
                yaml += "      - name: \"\(model.name)\"\n"
                yaml += "        alias: \"\(model.effectiveAlias)\"\n"
            }
        }
        
        return yaml
    }
    
    private func generateClaudeCompatibilityYAML() -> String {
        var yaml = ""
        for key in apiKeys {
            yaml += "  - api-key: \"\(key.apiKey)\"\n"
            
            // Only include base-url if not default
            if !baseURL.isEmpty && baseURL != type.defaultBaseURL {
                yaml += "    base-url: \"\(baseURL)\"\n"
            }
            
            if !headers.isEmpty {
                yaml += "    headers:\n"
                for header in headers {
                    yaml += "      \(header.key): \"\(header.value)\"\n"
                }
            }

            if let prefix, !prefix.isEmpty {
                yaml += "    prefix: \"\(prefix)\"\n"
            }
            
            if let proxyURL = key.proxyURL, !proxyURL.isEmpty {
                yaml += "    proxy-url: \"\(proxyURL)\"\n"
            }
            
            if !models.isEmpty {
                yaml += "    models:\n"
                for model in models {
                    yaml += "      - name: \"\(model.name)\"\n"
                    yaml += "        alias: \"\(model.effectiveAlias)\"\n"
                }
            }
        }
        return yaml
    }
    
    private func generateGeminiCompatibilityYAML() -> String {
        var yaml = ""
        for key in apiKeys {
            yaml += "  - api-key: \"\(key.apiKey)\"\n"
            
            // Only include base-url if not default
            if !baseURL.isEmpty && baseURL != type.defaultBaseURL {
                yaml += "    base-url: \"\(baseURL)\"\n"
            }
            
            if !headers.isEmpty {
                yaml += "    headers:\n"
                for header in headers {
                    yaml += "      \(header.key): \"\(header.value)\"\n"
                }
            }

            if let prefix, !prefix.isEmpty {
                yaml += "    prefix: \"\(prefix)\"\n"
            }
            
            if let proxyURL = key.proxyURL, !proxyURL.isEmpty {
                yaml += "    proxy-url: \"\(proxyURL)\"\n"
            }
        }
        return yaml
    }
    
    private func generateCodexCompatibilityYAML() -> String {
        var yaml = ""
        for key in apiKeys {
            yaml += "  - api-key: \"\(key.apiKey)\"\n"
            yaml += "    base-url: \"\(baseURL)\"\n"

            if let prefix, !prefix.isEmpty {
                yaml += "    prefix: \"\(prefix)\"\n"
            }
            
            if let proxyURL = key.proxyURL, !proxyURL.isEmpty {
                yaml += "    proxy-url: \"\(proxyURL)\"\n"
            }
        }
        return yaml
    }

    private func generateGlmCompatibilityYAML() -> String {
        var yaml = ""
        for key in apiKeys {
            yaml += "  - api-key: \"\(key.apiKey)\"\n"

            if !baseURL.isEmpty && baseURL != type.defaultBaseURL {
                yaml += "    base-url: \"\(baseURL)\"\n"
            }

            if let prefix, !prefix.isEmpty {
                yaml += "    prefix: \"\(prefix)\"\n"
            }
            
            if let proxyURL = key.proxyURL, !proxyURL.isEmpty {
                yaml += "    proxy-url: \"\(proxyURL)\"\n"
            }
        }
        return yaml
    }
    
    private var escapedName: String {
        name.replacingOccurrences(of: "\"", with: "\\\"")
    }
}

// MARK: - Provider Collection for YAML

extension Array where Element == CustomProvider {
    /// Generate complete YAML sections for all custom providers grouped by type
    func toYAMLSections() -> String {
        var yaml = ""
        
        // Group by type
        let grouped = Dictionary(grouping: self.filter(\.isEnabled), by: \.type)
        
        // OpenAI Compatibility
        if let openaiProviders = grouped[.openaiCompatibility], !openaiProviders.isEmpty {
            yaml += "\nopenai-compatibility:\n"
            for provider in openaiProviders {
                yaml += provider.toYAMLBlock()
            }
        }
        
        // Claude Compatibility
        if let claudeProviders = grouped[.claudeCompatibility], !claudeProviders.isEmpty {
            yaml += "\nclaude-api-key:\n"
            for provider in claudeProviders {
                yaml += provider.toYAMLBlock()
            }
        }
        
        // Gemini Compatibility
        if let geminiProviders = grouped[.geminiCompatibility], !geminiProviders.isEmpty {
            yaml += "\ngemini-api-key:\n"
            for provider in geminiProviders {
                yaml += provider.toYAMLBlock()
            }
        }
        
        // Codex Compatibility
        if let codexProviders = grouped[.codexCompatibility], !codexProviders.isEmpty {
            yaml += "\ncodex-api-key:\n"
            for provider in codexProviders {
                yaml += provider.toYAMLBlock()
            }
        }

        // GLM Compatibility
        if let glmProviders = grouped[.glmCompatibility], !glmProviders.isEmpty {
            yaml += "\nglm-api-key:\n"
            for provider in glmProviders {
                yaml += provider.toYAMLBlock()
            }
        }
        
        return yaml
    }
}

// MARK: - Config Sync Settings

/// Mode for syncing between config.yaml and local cache
enum ConfigSyncMode: String, Codable, CaseIterable, Identifiable {
    case askBeforeSync = "ask"
    case syncFromConfig = "fromConfig"
    case syncFromCache = "fromCache"
    
    var id: String { rawValue }
    
    var localizedDisplayName: String {
        switch self {
        case .askBeforeSync:
            return "settings.configSync.mode.ask".localized()
        case .syncFromConfig:
            return "settings.configSync.mode.fromConfig".localized()
        case .syncFromCache:
            return "settings.configSync.mode.fromCache".localized()
        }
    }
}

/// Settings for config file synchronization
struct ConfigSyncSettings: Codable, Sendable {
    var customConfigPath: String?
    var syncMode: ConfigSyncMode
    
    static let `default` = ConfigSyncSettings(customConfigPath: nil, syncMode: .askBeforeSync)
}

// MARK: - Config Field Sync

/// Represents a tracked proxy config field for conflict detection
enum ProxyConfigField: String, CaseIterable, Sendable {
    case port
    case host
    case forceModelPrefix = "force-model-prefix"
    case strategy
    case loggingToFile = "logging-to-file"
    case proxyURL = "proxy-url"
    
    var displayName: String {
        switch self {
        case .port: return "Port"
        case .host: return "Host"
        case .forceModelPrefix: return "Force Model Prefix"
        case .strategy: return "Routing Strategy"
        case .loggingToFile: return "Logging to File"
        case .proxyURL: return "Proxy URL"
        }
    }
    
    var localizationKey: String {
        "configSync.field.\(rawValue)"
    }
    
    /// Regex pattern to extract value from YAML config
    var yamlPattern: String {
        switch self {
        case .port:
            return #"(?m)^port:\s*(\d+)"#
        case .host:
            return #"(?m)^host:\s*"?([^"\n]*)"?"#
        case .forceModelPrefix:
            return #"(?m)^force-model-prefix:\s*(true|false)"#
        case .strategy:
            return #"(?m)^\s*strategy:\s*"?([^"\n]*)"?"#
        case .loggingToFile:
            return #"(?m)^logging-to-file:\s*(true|false)"#
        case .proxyURL:
            return #"(?m)^proxy-url:\s*"?([^"\n]*)"?"#
        }
    }
}

struct ProxyConfigSnapshot: Sendable, Equatable {
    var port: String?
    var host: String?
    var forceModelPrefix: String?
    var strategy: String?
    var loggingToFile: String?
    var proxyURL: String?
    
    func value(for field: ProxyConfigField) -> String? {
        switch field {
        case .port: return port
        case .host: return host
        case .forceModelPrefix: return forceModelPrefix
        case .strategy: return strategy
        case .loggingToFile: return loggingToFile
        case .proxyURL: return proxyURL
        }
    }
    
    mutating func setValue(_ value: String?, for field: ProxyConfigField) {
        switch field {
        case .port: port = value
        case .host: host = value
        case .forceModelPrefix: forceModelPrefix = value
        case .strategy: strategy = value
        case .loggingToFile: loggingToFile = value
        case .proxyURL: proxyURL = value
        }
    }
}

struct ConfigFieldDifference: Identifiable, Sendable {
    let id = UUID()
    let field: ProxyConfigField
    let appValue: String?       // nil = unknown (e.g. proxy not running for API-only fields)
    let configValue: String?    // nil = field not found in config
    
    var isAppValueUnknown: Bool {
        appValue == nil
    }
    
    var appDisplayValue: String {
        if let value = appValue {
            return value.isEmpty ? "(\("common.empty".localized()))" : value
        }
        return "(\("configSync.unknown".localized()))"
    }
    
    var configDisplayValue: String {
        if let value = configValue {
            return value.isEmpty ? "(\("common.empty".localized()))" : value
        }
        return "(\("configSync.notSet".localized()))"
    }
}

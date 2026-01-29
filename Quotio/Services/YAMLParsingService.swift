//
//  YAMLParsingService.swift
//  Quotio - CLIProxyAPI GUI Wrapper
//
//  Service for parsing custom provider configurations from YAML.
//  Thread-safe actor for parsing config.yaml content into CustomProvider models.
//

import Foundation
import Yams

// MARK: - YAML Parsing Errors

enum YAMLParsingError: LocalizedError {
    case invalidYAML(String)
    case missingRequiredField(String)
    case invalidProviderType(String)
    case typeMismatch(expected: String, got: String)
    
    var errorDescription: String? {
        switch self {
        case .invalidYAML(let message):
            return "Invalid YAML: \(message)"
        case .missingRequiredField(let field):
            return "Missing required field: \(field)"
        case .invalidProviderType(let type):
            return "Invalid provider type: \(type)"
        case .typeMismatch(let expected, let got):
            return "Type mismatch: expected \(expected), got \(got)"
        }
    }
}

// MARK: - YAML Parsing Service

/// Thread-safe service for parsing CustomProviders from YAML configuration
actor YAMLParsingService {
    
    // MARK: - Public API
    
    /// Parse custom providers from YAML content string
    /// - Parameter yamlContent: Raw YAML string from config.yaml
    /// - Returns: Array of parsed CustomProvider objects
    /// - Throws: YAMLParsingError if parsing fails
    func parseCustomProviders(from yamlContent: String) throws -> [CustomProvider] {
        guard let yaml = try? Yams.load(yaml: yamlContent) as? [String: Any] else {
            throw YAMLParsingError.invalidYAML("Failed to parse YAML content")
        }
        
        var providers: [CustomProvider] = []
        
        // Parse each provider type section
        for providerType in CustomProviderType.allCases {
            let yamlKey = providerType.rawValue
            
            if let providerEntries = yaml[yamlKey] as? [[String: Any]] {
                let parsed = try parseProviderEntries(
                    providerEntries,
                    type: providerType
                )
                providers.append(contentsOf: parsed)
            }
        }
        
        return providers
    }
    
    // MARK: - Private Parsing Methods
    
    /// Parse provider entries for a specific type
    private func parseProviderEntries(
        _ entries: [[String: Any]],
        type: CustomProviderType
    ) throws -> [CustomProvider] {
        switch type {
        case .openaiCompatibility:
            return try entries.map { try parseOpenAICompatibilityEntry($0) }
        case .claudeCompatibility:
            return try parseAPIKeyBasedEntries(entries, type: type)
        case .geminiCompatibility:
            return try parseAPIKeyBasedEntries(entries, type: type)
        case .codexCompatibility:
            return try parseAPIKeyBasedEntries(entries, type: type)
        case .glmCompatibility:
            return try parseAPIKeyBasedEntries(entries, type: type)
        }
    }
    
    /// Parse OpenAI-compatibility format (has name, base-url, api-key-entries, models)
    private func parseOpenAICompatibilityEntry(_ entry: [String: Any]) throws -> CustomProvider {
        guard let name = entry["name"] as? String else {
            throw YAMLParsingError.missingRequiredField("name")
        }
        
        let baseURL = entry["base-url"] as? String ?? ""
        let prefix = entry["prefix"] as? String
        
        // Parse api-key-entries or api-keys
        var apiKeys: [CustomAPIKeyEntry] = []
        if let apiKeyEntries = entry["api-key-entries"] as? [[String: Any]] {
            apiKeys = apiKeyEntries.map { parseAPIKeyEntry($0) }
        } else if let simpleKeys = entry["api-keys"] as? [String] {
            apiKeys = simpleKeys.map { CustomAPIKeyEntry(apiKey: $0) }
        }
        
        // Parse models
        let models = parseModels(entry["models"])
        
        return CustomProvider(
            name: name,
            type: .openaiCompatibility,
            baseURL: baseURL,
            prefix: prefix,
            apiKeys: apiKeys,
            models: models,
            headers: [],
            isEnabled: true
        )
    }
    
    /// Parse API-key based entries (claude, gemini, codex, glm)
    /// These formats have api-key at the top level of each entry
    private func parseAPIKeyBasedEntries(
        _ entries: [[String: Any]],
        type: CustomProviderType
    ) throws -> [CustomProvider] {
        // Group entries by name or create individual providers
        var providers: [CustomProvider] = []
        
        for (index, entry) in entries.enumerated() {
            guard let apiKey = entry["api-key"] as? String else {
                throw YAMLParsingError.missingRequiredField("api-key")
            }
            
            let baseURL = entry["base-url"] as? String ?? type.defaultBaseURL ?? ""
            let proxyURL = entry["proxy-url"] as? String
            let prefix = entry["prefix"] as? String
            
            let apiKeyEntry = CustomAPIKeyEntry(
                apiKey: apiKey,
                proxyURL: proxyURL
            )
            
            // Parse models if present
            let models = parseModels(entry["models"])
            
            // Parse headers (for Gemini)
            var headers: [CustomHeader] = []
            if let headersDict = entry["headers"] as? [String: String] {
                headers = headersDict.map { CustomHeader(key: $0.key, value: $0.value) }
            }
            
            // Generate name from type and index
            let name = "\(type.displayName) #\(index + 1)"
            
            let provider = CustomProvider(
                name: name,
                type: type,
                baseURL: baseURL,
                prefix: prefix,
                apiKeys: [apiKeyEntry],
                models: models,
                headers: headers,
                isEnabled: true
            )
            
            providers.append(provider)
        }
        
        return providers
    }
    
    /// Parse a single API key entry
    private func parseAPIKeyEntry(_ entry: [String: Any]) -> CustomAPIKeyEntry {
        let apiKey = entry["api-key"] as? String ?? ""
        let proxyURL = entry["proxy-url"] as? String
        return CustomAPIKeyEntry(apiKey: apiKey, proxyURL: proxyURL)
    }
    
    /// Parse models array from YAML
    private func parseModels(_ modelsValue: Any?) -> [ModelMapping] {
        guard let modelsArray = modelsValue as? [[String: Any]] else {
            return []
        }
        
        return modelsArray.compactMap { modelEntry -> ModelMapping? in
            guard let name = modelEntry["name"] as? String else {
                return nil
            }
            
            let alias = modelEntry["alias"] as? String ?? name
            let thinkingBudget = modelEntry["thinking-budget"] as? String
            
            return ModelMapping(
                name: name,
                alias: alias,
                thinkingBudget: thinkingBudget
            )
        }
    }
}

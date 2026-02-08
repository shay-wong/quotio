import Foundation

// MARK: - ProxyConfigSnapshotService

@MainActor
final class ProxyConfigSnapshotService {

    static let shared = ProxyConfigSnapshotService()
    private init() {}

    // MARK: - Regex patterns matching CLIProxyManager's patterns

    private let portPattern = #"(?m)^port:\s*(\d+)"#
    private let hostPattern = #"(?m)^host:\s*"?([^"\s]+)"?"#
    private let forceModelPrefixPattern = #"(?m)^force-model-prefix:\s*(true|false)"#
    // strategy is nested under `routing:` block
    private let strategyPattern = #"(?m)^\s+strategy:\s*"?([^"\s]+)"?"#
    private let loggingToFilePattern = #"(?m)^logging-to-file:\s*(true|false)"#
    private let proxyURLPattern = #"(?m)^proxy-url:\s*"?([^"\s]*)"?"#

    // MARK: - Snapshot from YAML

    func snapshotFromYAML(_ yaml: String) -> ProxyConfigSnapshot {
        var snapshot = ProxyConfigSnapshot()

        snapshot.port = extractMatch(from: yaml, pattern: portPattern)
        snapshot.host = extractMatch(from: yaml, pattern: hostPattern)
        snapshot.forceModelPrefix = extractMatch(from: yaml, pattern: forceModelPrefixPattern)
        snapshot.strategy = extractMatch(from: yaml, pattern: strategyPattern)
        snapshot.loggingToFile = extractMatch(from: yaml, pattern: loggingToFilePattern)
        snapshot.proxyURL = extractMatch(from: yaml, pattern: proxyURLPattern)

        return snapshot
    }

    // MARK: - Snapshot from App State

    func snapshotFromApp(apiClient: ManagementAPIClient?) async -> ProxyConfigSnapshot {
        var snapshot = snapshotFromAppLocal()

        // API-only field: strategy requires running proxy
        if let client = apiClient {
            snapshot.strategy = try? await client.getRoutingStrategy()
        }
        // strategy remains nil if proxy not running (marked "unknown" in diff)

        return snapshot
    }

    func snapshotFromAppLocal() -> ProxyConfigSnapshot {
        var snapshot = ProxyConfigSnapshot()

        let port = UserDefaults.standard.integer(forKey: "proxyPort")
        snapshot.port = port > 0 ? String(port) : nil

        let allowNetworkAccess = UserDefaults.standard.bool(forKey: "allowNetworkAccess")
        snapshot.host = allowNetworkAccess ? "0.0.0.0" : "127.0.0.1"

        snapshot.forceModelPrefix = String(UserDefaults.standard.bool(forKey: "forceModelPrefix"))

        // @AppStorage("loggingToFile") defaults to true, but .bool(forKey:) returns false when key never set
        if UserDefaults.standard.object(forKey: "loggingToFile") != nil {
            snapshot.loggingToFile = String(UserDefaults.standard.bool(forKey: "loggingToFile"))
        } else {
            snapshot.loggingToFile = "true"
        }
        snapshot.proxyURL = UserDefaults.standard.string(forKey: "proxyURL") ?? ""

        return snapshot
    }

    // MARK: - Diff

    func diff(app: ProxyConfigSnapshot, config: ProxyConfigSnapshot) -> [ConfigFieldDifference] {
        var differences: [ConfigFieldDifference] = []

        for field in ProxyConfigField.allCases {
            let appValue = app.value(for: field)
            let configValue = config.value(for: field)

            // Skip if app value is unknown (can't compare)
            guard let appVal = appValue else { continue }
            // Skip if config value is not present in file
            guard let configVal = configValue else { continue }

            // Normalize for comparison (trim whitespace, lowercase bools)
            let normalizedApp = normalizeValue(appVal, for: field)
            let normalizedConfig = normalizeValue(configVal, for: field)

            // Bridge mode uses internalPort = userPort + 10000 in config file
            if field == .port,
               let appPort = Int(normalizedApp),
               let configPort = Int(normalizedConfig),
               configPort == appPort + 10000 {
                continue
            }

            if normalizedApp != normalizedConfig {
                differences.append(ConfigFieldDifference(
                    field: field,
                    appValue: appVal,
                    configValue: configVal
                ))
            }
        }

        return differences
    }

    // MARK: - Apply App Values to YAML

    func applyAppValuesToYAML(_ yaml: String, from app: ProxyConfigSnapshot) -> String {
        var result = yaml

        if let port = app.port {
            result = replaceOrKeep(result, pattern: portPattern, replacement: "port: \(port)")
        }
        if let host = app.host {
            result = replaceOrKeep(result, pattern: hostPattern, replacement: "host: \"\(host)\"")
        }
        if let forceModelPrefix = app.forceModelPrefix {
            result = replaceOrKeep(result, pattern: forceModelPrefixPattern, replacement: "force-model-prefix: \(forceModelPrefix)")
        }
        if let strategy = app.strategy {
            result = replaceOrKeep(result, pattern: strategyPattern, replacement: "  strategy: \"\(strategy)\"")
        }
        if let loggingToFile = app.loggingToFile {
            result = replaceOrKeep(result, pattern: loggingToFilePattern, replacement: "logging-to-file: \(loggingToFile)")
        }
        if let proxyURL = app.proxyURL {
            result = replaceOrKeep(result, pattern: proxyURLPattern, replacement: "proxy-url: \"\(proxyURL)\"")
        }

        return result
    }

    // MARK: - Apply Config Values to App

    func applyConfigValuesToApp(_ config: ProxyConfigSnapshot, apiClient: ManagementAPIClient?) async {
        if let portStr = config.port, let port = Int(portStr), port > 0 {
            UserDefaults.standard.set(port, forKey: "proxyPort")
        }

        if let host = config.host {
            let isNetworkAccess = (host == "0.0.0.0")
            UserDefaults.standard.set(isNetworkAccess, forKey: "allowNetworkAccess")
        }

        if let prefixStr = config.forceModelPrefix {
            let enabled = (prefixStr == "true")
            UserDefaults.standard.set(enabled, forKey: "forceModelPrefix")
        }

        if let loggingStr = config.loggingToFile {
            let enabled = (loggingStr == "true")
            UserDefaults.standard.set(enabled, forKey: "loggingToFile")
        }

        if let proxyURL = config.proxyURL {
            UserDefaults.standard.set(proxyURL, forKey: "proxyURL")
        }

        // Strategy requires API to apply to running proxy
        if let strategy = config.strategy, let client = apiClient {
            try? await client.updateConfigYAML("""
            routing:
              strategy: "\(strategy)"
            """)
        }
    }

    // MARK: - Private Helpers

    private func extractMatch(from text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }

    private func replaceOrKeep(_ text: String, pattern: String, replacement: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        guard regex.firstMatch(in: text, range: range) != nil else {
            return text // Field not in YAML, don't add it
        }
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }

    private func normalizeValue(_ value: String, for field: ProxyConfigField) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        switch field {
        case .forceModelPrefix, .loggingToFile:
            return trimmed.lowercased()
        case .host, .strategy, .proxyURL:
            // Strip surrounding quotes if present
            return trimmed.replacingOccurrences(of: "\"", with: "")
        case .port:
            return trimmed
        }
    }
}

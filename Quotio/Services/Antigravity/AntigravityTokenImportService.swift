//
//  AntigravityTokenImportService.swift
//  Quotio
//
//  Created on 2026-02-09.
//

import Foundation

// MARK: - Data Models

/// Result of a single token import attempt
struct TokenImportResult: Sendable {
    let email: String
    let success: Bool
    let error: String?
}

/// Summary of batch import operation
struct ImportSummary: Sendable {
    let imported: Int
    let failed: Int
    let duplicates: Int
    let results: [TokenImportResult]
}

enum TokenImportError: Error, Sendable {
    case invalidToken
    case fetchEmailFailed
    case duplicate(String)
    case invalidURL
    case writeError(String)
    case networkError(String)
    
    var localizationKey: String {
        switch self {
        case .invalidToken: return "antigravity.import.error.invalidToken"
        case .fetchEmailFailed: return "antigravity.import.error.fetchEmailFailed"
        case .duplicate: return "antigravity.import.error.duplicate"
        case .invalidURL, .networkError: return "antigravity.import.error.network"
        case .writeError: return "antigravity.import.error.writeError"
        }
    }
    
    var localizationArg: String? {
        switch self {
        case .duplicate(let email): return email
        case .networkError(let msg): return msg
        case .writeError(let msg): return msg
        default: return nil
        }
    }
}

// MARK: - Token Import Service

/// Thread-safe service for parsing and importing Antigravity refresh tokens
actor AntigravityTokenImportService {
    
    // MARK: - Properties
    
    private let fetcher = AntigravityQuotaFetcher()
    private let authDir = "~/.cli-proxy-api"
    private let userinfoURL = "https://openidconnect.googleapis.com/v1/userinfo"
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        return URLSession(configuration: config)
    }()
    
    // MARK: - Public Methods
    
    /// Parse tokens from input string (supports single token, JSON array, or freeform text)
    /// - Parameter input: Raw input string containing tokens
    /// - Returns: Deduplicated array of valid tokens
    func parseTokens(from input: String) -> [String] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Try single token format first
        if let singleToken = parseSingleToken(trimmed) {
            return [singleToken]
        }
        
        // Try JSON array format
        if let jsonTokens = parseJSONArray(trimmed) {
            return Array(Set(jsonTokens)) // Deduplicate
        }
        
        // Fall back to freeform text extraction
        let freeformTokens = parseFreeformText(trimmed)
        return Array(Set(freeformTokens)) // Deduplicate
    }
    
    /// Parse JSON array with optional email extraction
    /// - Parameter input: JSON string containing array of objects with refresh_token field
    /// - Returns: Array of tuples containing token and optional email
    func parseJSONArrayWithEmails(_ input: String) -> [(token: String, email: String?)] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        
        guard let data = trimmed.data(using: .utf8) else {
            return []
        }
        
        do {
            // Try parsing as array of objects
            if let jsonArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                var results: [(token: String, email: String?)] = []
                
                for item in jsonArray {
                    if let token = item["refresh_token"] as? String,
                       token.hasPrefix("1//") {
                        let email = item["email"] as? String
                        results.append((token: token, email: email))
                    }
                }
                
                return results
            }
        } catch {
            // Not a valid JSON array, return empty
        }
        
        return []
    }
    
    // MARK: - Private Helpers
    
    /// Parse single token format (1//...)
    /// - Parameter input: Trimmed input string
    /// - Returns: Token if valid, nil otherwise
    private func parseSingleToken(_ input: String) -> String? {
        guard input.hasPrefix("1//") else {
            return nil
        }
        
        // Validate token contains only allowed characters
        let allowedCharacters = CharacterSet(charactersIn: "1234567890abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ_-/")
        guard input.unicodeScalars.allSatisfy({ allowedCharacters.contains($0) }) else {
            return nil
        }
        
        return input
    }
    
    /// Parse JSON array format
    /// - Parameter input: Trimmed input string
    /// - Returns: Array of tokens if valid JSON, nil otherwise
    private func parseJSONArray(_ input: String) -> [String]? {
        guard let data = input.data(using: .utf8) else {
            return nil
        }
        
        do {
            // Try parsing as array of strings
            if let stringArray = try JSONSerialization.jsonObject(with: data) as? [String] {
                return stringArray.filter { $0.hasPrefix("1//") }
            }
            
            // Try parsing as array of objects with refresh_token field
            if let objectArray = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                return objectArray.compactMap { dict in
                    guard let token = dict["refresh_token"] as? String,
                          token.hasPrefix("1//") else {
                        return nil
                    }
                    return token
                }
            }
        } catch {
            // Not valid JSON, return nil
        }
        
        return nil
    }
    
    /// Extract tokens from freeform text using regex
    /// - Parameter input: Trimmed input string
    /// - Returns: Array of extracted tokens
    private func parseFreeformText(_ input: String) -> [String] {
        // Regex pattern: 1// followed by alphanumeric, underscore, or hyphen
        let pattern = "1//[a-zA-Z0-9_-]+"
        
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return []
        }
        
        let nsString = input as NSString
        let matches = regex.matches(in: input, options: [], range: NSRange(location: 0, length: nsString.length))
        
        return matches.compactMap { match in
            let range = match.range
            return nsString.substring(with: range)
        }
    }
    
    // MARK: - Import Flow
    
    /// Import tokens, checking against existing emails
    func importTokens(from input: String, existingEmails: Set<String>) async -> ImportSummary {
        let tokenData = parseJSONArrayWithEmails(input)
        let tokens: [(token: String, email: String?)] = tokenData.isEmpty
            ? parseTokens(from: input).map { ($0, nil) }
            : tokenData
        
        var imported = 0
        var failed = 0
        var duplicates = 0
        var results: [TokenImportResult] = []
        var processedEmails = existingEmails
        
        for (token, providedEmail) in tokens {
            do {
                let email = try await validateAndImportToken(token, providedEmail: providedEmail, existingEmails: processedEmails)
                imported += 1
                processedEmails.insert(email)
                results.append(TokenImportResult(email: email, success: true, error: nil))
            } catch let error as TokenImportError {
                if case .duplicate(let email) = error {
                    duplicates += 1
                    results.append(TokenImportResult(email: email, success: false, error: error.localizationKey))
                } else {
                    failed += 1
                    results.append(TokenImportResult(email: providedEmail ?? "Unknown", success: false, error: error.localizationKey))
                }
            } catch {
                failed += 1
                results.append(TokenImportResult(email: providedEmail ?? "Unknown", success: false, error: error.localizedDescription))
            }
        }
        
        return ImportSummary(imported: imported, failed: failed, duplicates: duplicates, results: results)
    }
    
    /// Validate token and save auth file
    private func validateAndImportToken(_ token: String, providedEmail: String?, existingEmails: Set<String>) async throws -> String {
        let accessToken = try await fetcher.refreshAccessToken(refreshToken: token)
        
        let email: String
        if let provided = providedEmail, !provided.isEmpty {
            email = provided
        } else {
            email = try await fetchUserEmail(accessToken: accessToken)
        }
        
        if existingEmails.contains(email) {
            throw TokenImportError.duplicate(email)
        }
        
        try saveAuthFile(email: email, accessToken: accessToken, refreshToken: token)
        return email
    }
    
    /// Fetch email from Google userinfo endpoint
    private func fetchUserEmail(accessToken: String) async throws -> String {
        guard let url = URL(string: userinfoURL) else {
            throw TokenImportError.invalidURL
        }
        var request = URLRequest(url: url)
        request.addValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        
        let (data, response) = try await session.data(for: request)
        
        guard let httpResponse = response as? HTTPURLResponse,
              200...299 ~= httpResponse.statusCode else {
            throw TokenImportError.fetchEmailFailed
        }
        
        struct UserInfo: Decodable { let email: String }
        do {
            return try JSONDecoder().decode(UserInfo.self, from: data).email
        } catch {
            throw TokenImportError.fetchEmailFailed
        }
    }
    
    /// Save auth file to ~/.cli-proxy-api/antigravity-{email}.json
    private func saveAuthFile(email: String, accessToken: String, refreshToken: String) throws {
        let expandedPath = NSString(string: authDir).expandingTildeInPath
        let fileManager = FileManager.default
        
        if !fileManager.fileExists(atPath: expandedPath) {
            do {
                try fileManager.createDirectory(atPath: expandedPath, withIntermediateDirectories: true)
            } catch {
                throw TokenImportError.writeError(error.localizedDescription)
            }
        }
        
        let authFile = AntigravityAuthFile(
            accessToken: accessToken,
            email: email,
            expired: nil,
            expiresIn: 3600,
            refreshToken: refreshToken,
            timestamp: Int(Date().timeIntervalSince1970),
            type: "antigravity",
            prefix: nil,
            projectId: nil,
            proxyUrl: nil
        )
        
        let sanitizedEmail = email.replacingOccurrences(of: "@", with: ".")
        let filePath = (expandedPath as NSString).appendingPathComponent("antigravity-\(sanitizedEmail).json")
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        do {
            let data = try encoder.encode(authFile)
            try data.write(to: URL(fileURLWithPath: filePath))
        } catch {
            throw TokenImportError.writeError(error.localizedDescription)
        }
    }
}

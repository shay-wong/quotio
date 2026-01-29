//
//  ModelFetchService.swift
//  Quotio - CLIProxyAPI GUI Wrapper
//
//  Service for fetching available models from OpenAI-compatible /v1/models API.
//

import Foundation

/// Actor that fetches models from OpenAI-compatible API endpoints.
///
/// This service makes GET requests to `/v1/models` endpoints and parses
/// the response to extract available model IDs.
///
/// Usage:
/// ```swift
/// let service = ModelFetchService()
/// let models = try await service.fetchModels(
///     baseURL: "https://api.openai.com",
///     apiKey: "sk-..."
/// )
/// ```
actor ModelFetchService {
    
    // MARK: - Error Types
    
    /// Errors that can occur during model fetching
    enum ModelFetchError: LocalizedError {
        case invalidURL
        case invalidResponse
        case httpError(Int)
        case decodingError(String)
        case networkError(String)
        
        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid base URL provided"
            case .invalidResponse:
                return "Invalid response from server"
            case .httpError(let code):
                return "HTTP error: \(code)"
            case .decodingError(let message):
                return "Failed to decode response: \(message)"
            case .networkError(let message):
                return "Network error: \(message)"
            }
        }
    }
    
    // MARK: - Response Types
    
    /// Response structure for /v1/models endpoint
    private struct ModelsResponse: Codable {
        let object: String?
        let data: [ModelInfo]
    }
    
    /// Individual model information
    private struct ModelInfo: Codable {
        let id: String
        let object: String?
        let created: Int?
        let ownedBy: String?
        
        enum CodingKeys: String, CodingKey {
            case id, object, created
            case ownedBy = "owned_by"
        }
    }
    
    // MARK: - Properties
    
    private let session: URLSession
    
    // MARK: - Initialization
    
    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.urlCache = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: config)
    }
    
    // MARK: - Public Methods
    
    /// Fetches models directly from the API endpoint (without going through CLIProxyAPI).
    /// Use this when CLIProxyAPI is not running or for custom provider configuration.
    /// - Parameters:
    ///   - baseURL: The base URL of the API (e.g., "https://api.openai.com")
    ///   - apiKey: The API key for authentication
    ///   - customHeaders: Optional custom headers to include in the request (e.g., User-Agent for anti-bot bypass)
    func fetchModels(baseURL: String, apiKey: String, customHeaders: [String: String]? = nil) async throws -> [String] {
        var base = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        
        // Strip existing version suffix to avoid duplication (e.g., /v1/v1/models)
        if base.hasSuffix("/v1beta") {
            base = String(base.dropLast(7))
        } else if base.hasSuffix("/v1") {
            base = String(base.dropLast(3))
        }
        
        let endpoint = "\(base)/v1/models"
        
        NSLog("[ModelFetchService] Fetching models from: \(endpoint)")
        // Log only first 10 chars of API key for security
        NSLog("[ModelFetchService] API Key prefix: \(String(apiKey.prefix(10)))...")
        if let headers = customHeaders, !headers.isEmpty {
            NSLog("[ModelFetchService] Custom headers: \(headers.keys.joined(separator: ", "))")
        }
        
        guard let url = URL(string: endpoint) else {
            NSLog("[ModelFetchService] Invalid URL: \(endpoint)")
            throw ModelFetchError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        // Apply custom headers (can override defaults except Authorization)
        if let customHeaders = customHeaders {
            for (key, value) in customHeaders {
                if key.lowercased() != "authorization" {
                    request.setValue(value, forHTTPHeaderField: key)
                }
            }
        }
        
        do {
            let (data, response) = try await session.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                NSLog("[ModelFetchService] Invalid response type")
                throw ModelFetchError.invalidResponse
            }
            
            NSLog("[ModelFetchService] HTTP Status: \(httpResponse.statusCode)")
            
            if let responseBody = String(data: data, encoding: .utf8) {
                // Log only first 500 chars to avoid flooding logs
                NSLog("[ModelFetchService] Response body preview: \(String(responseBody.prefix(500)))")
            }
            
            guard 200...299 ~= httpResponse.statusCode else {
                throw ModelFetchError.httpError(httpResponse.statusCode)
            }
            
            let modelsResponse = try JSONDecoder().decode(ModelsResponse.self, from: data)
            NSLog("[ModelFetchService] Found \(modelsResponse.data.count) models")
            return modelsResponse.data.map { $0.id }
        } catch let error as ModelFetchError {
            throw error
        } catch let error as DecodingError {
            NSLog("[ModelFetchService] Decoding error: \(error)")
            throw ModelFetchError.decodingError(error.localizedDescription)
        } catch {
            throw ModelFetchError.networkError(error.localizedDescription)
        }
    }
    
    /// Fetches models via CLIProxyAPI's api-call endpoint.
    /// Use this when CLIProxyAPI is running and you want to leverage its proxy capabilities.
    func fetchModelsViaProxy(baseURL: String, apiKey: String, apiClient: ManagementAPIClient) async throws -> [String] {
        let normalizedBaseURL = baseURL.hasSuffix("/") ? String(baseURL.dropLast()) : baseURL
        let endpoint = "\(normalizedBaseURL)/models"
        
        let request = APICallRequest(
            authIndex: nil,
            method: "GET",
            url: endpoint,
            header: ["Authorization": "Bearer \(apiKey)"],
            data: nil
        )
        
        let response = try await apiClient.apiCall(request)
        
        guard 200...299 ~= response.statusCode else {
            throw ModelFetchError.httpError(response.statusCode)
        }
        
        guard let bodyString = response.body,
              let bodyData = bodyString.data(using: .utf8) else {
            throw ModelFetchError.invalidResponse
        }
        
        do {
            let modelsResponse = try JSONDecoder().decode(ModelsResponse.self, from: bodyData)
            return modelsResponse.data.map { $0.id }
        } catch {
            throw ModelFetchError.decodingError(error.localizedDescription)
        }
    }
}

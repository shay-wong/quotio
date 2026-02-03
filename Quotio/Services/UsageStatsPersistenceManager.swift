//
//  UsageStatsPersistenceManager.swift
//  Quotio
//
//  Manages periodic export of CLIProxyAPI usage statistics to local storage
//  and import on proxy startup to survive restarts.
//

import Foundation
import SwiftUI

/// Manages periodic export of CLIProxyAPI usage statistics to local storage
/// and import on proxy startup to survive restarts.
@MainActor @Observable
final class UsageStatsPersistenceManager {
    
    // MARK: - Singleton
    
    static let shared = UsageStatsPersistenceManager()
    
    // MARK: - Properties
    
    /// Current export interval setting
    @ObservationIgnored
    @AppStorage("usageExportInterval") private var exportInterval: UsageExportInterval = .sixtySeconds
    
    /// Timer for periodic exports
    private var exportTimer: Timer?
    
    /// API client reference (set via configure)
    private weak var apiClient: ManagementAPIClient?
    
    /// Last export timestamp
    private(set) var lastExportTime: Date?
    
    /// Last import result
    private(set) var lastImportResult: UsageImportResponse?
    
    // MARK: - File Path
    
    private var persistenceFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let quotioDir = appSupport.appendingPathComponent("Quotio", isDirectory: true)
        
        // Ensure directory exists
        try? FileManager.default.createDirectory(at: quotioDir, withIntermediateDirectories: true)
        
        return quotioDir.appendingPathComponent("usage-persistence.json")
    }
    
    // MARK: - Initialization
    
    private init() {}
    
    // MARK: - Configuration
    
    /// Configure the manager with API client. Call this before starting.
    func configure(apiClient: ManagementAPIClient) {
        self.apiClient = apiClient
    }
    
    // MARK: - Timer Management
    
    /// Start the export timer based on current interval setting.
    /// Call this after proxy starts.
    func startTimer() {
        stopTimer()
        
        guard let intervalSeconds = exportInterval.intervalSeconds else {
            // Manual mode - no timer
            return
        }
        
        exportTimer = Timer.scheduledTimer(withTimeInterval: intervalSeconds, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.exportToFile()
            }
        }
    }
    
    /// Stop the export timer.
    func stopTimer() {
        exportTimer?.invalidate()
        exportTimer = nil
    }
    
    /// Restart timer if interval setting changed.
    func restartTimerIfNeeded() {
        if exportTimer != nil || exportInterval == .manual {
            startTimer()
        }
    }
    
    // MARK: - Export
    
    /// Export current usage statistics to local file.
    /// Called periodically by timer and on proxy stop/app termination.
    @discardableResult
    func exportToFile() async -> Bool {
        guard let client = apiClient else {
            print("[UsageStatsPersistenceManager] No API client configured")
            return false
        }
        
        do {
            let exportData = try await client.exportUsageStats()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(exportData)
            
            // Atomic write for crash safety
            try data.write(to: persistenceFileURL, options: .atomic)
            
            lastExportTime = Date()
            print("[UsageStatsPersistenceManager] Exported usage stats to \(persistenceFileURL.path)")
            return true
        } catch {
            print("[UsageStatsPersistenceManager] Export failed: \(error)")
            return false
        }
    }
    
    // MARK: - Import
    
    /// Import usage statistics from local file.
    /// Call this on proxy START (not attach) to restore previous data.
    @discardableResult
    func importFromFile() async -> Bool {
        guard let client = apiClient else {
            print("[UsageStatsPersistenceManager] No API client configured")
            return false
        }
        
        guard FileManager.default.fileExists(atPath: persistenceFileURL.path) else {
            print("[UsageStatsPersistenceManager] No persistence file found, skipping import")
            return true // Not an error - just no previous data
        }
        
        do {
            let data = try Data(contentsOf: persistenceFileURL)
            
            // Validate JSON before sending
            _ = try JSONDecoder().decode(UsageExportResponse.self, from: data)
            
            let result = try await client.importUsageStats(data)
            lastImportResult = result
            
            print("[UsageStatsPersistenceManager] Imported: added=\(result.added), skipped=\(result.skipped)")
            return true
        } catch {
            print("[UsageStatsPersistenceManager] Import failed: \(error)")
            
            // If file is corrupted, delete it to prevent repeated failures
            if (error as? DecodingError) != nil {
                try? FileManager.default.removeItem(at: persistenceFileURL)
                print("[UsageStatsPersistenceManager] Deleted corrupted persistence file")
            }
            
            return false
        }
    }
    
    // MARK: - Lifecycle
    
    /// Called when proxy starts (not attach). Imports data and starts timer.
    func onProxyStart() async {
        await importFromFile()
        startTimer()
    }
    
    /// Called when proxy stops. Exports data and stops timer.
    func onProxyStop() async {
        stopTimer()
        await exportToFile()
    }
    
    /// Called on app termination. Synchronous export attempt.
    func onAppTerminate() {
        stopTimer()
        
        // Synchronous export for termination
        guard let client = apiClient else { return }
        
        let semaphore = DispatchSemaphore(value: 0)
        
        Task {
            do {
                let exportData = try await client.exportUsageStats()
                let encoder = JSONEncoder()
                let data = try encoder.encode(exportData)
                try data.write(to: self.persistenceFileURL, options: .atomic)
                print("[UsageStatsPersistenceManager] Termination export completed")
            } catch {
                print("[UsageStatsPersistenceManager] Termination export failed: \(error)")
            }
            semaphore.signal()
        }
        
        // Wait up to 2 seconds for export to complete
        _ = semaphore.wait(timeout: .now() + 2)
    }
}

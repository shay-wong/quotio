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
    
    // MARK: - Constants
    
    /// Regression threshold: block export if new data < this percentage of existing data
    private let regressionThreshold: Double = 0.5
    
    /// Maximum number of backup files to keep
    private let maxBackupCount: Int = 5
    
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
    
    /// Mutex to prevent concurrent exports
    private var isExporting = false
    
    // MARK: - File Path
    
    private var persistenceFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let quotioDir = appSupport.appendingPathComponent("Quotio", isDirectory: true)
        
        // Ensure directory exists
        try? FileManager.default.createDirectory(at: quotioDir, withIntermediateDirectories: true)
        
        return quotioDir.appendingPathComponent("usage-persistence.json")
    }
    
    private var backupsDirectoryURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let backupsDir = appSupport.appendingPathComponent("Quotio/usage-backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: backupsDir, withIntermediateDirectories: true)
        return backupsDir
    }
    
    // MARK: - Initialization
    
    private init() {
        cleanupTempFiles()
    }
    
    // MARK: - Backup Infrastructure
    
    /// Create a timestamped backup of the current persistence file
    private func backupCurrentFile() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: persistenceFileURL.path) else { return }
        
        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let backupName = "usage-backup-\(timestamp).json"
        let backupURL = backupsDirectoryURL.appendingPathComponent(backupName)
        
        do {
            try fm.copyItem(at: persistenceFileURL, to: backupURL)
            print("[UsageStatsPersistenceManager] Created backup: \(backupName)")
            cleanupOldBackups()
        } catch {
            print("[UsageStatsPersistenceManager] Backup failed: \(error)")
        }
    }
    
    private func cleanupOldBackups() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: backupsDirectoryURL, includingPropertiesForKeys: [.creationDateKey]) else { return }
        
        let backups = files
            .filter { $0.lastPathComponent.hasPrefix("usage-backup-") }
            .sorted { url1, url2 in
                let date1 = (try? url1.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                let date2 = (try? url2.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast
                return date1 > date2  // Newest first
            }
        
        if backups.count > maxBackupCount {
            for backup in backups.dropFirst(maxBackupCount) {
                try? fm.removeItem(at: backup)
                print("[UsageStatsPersistenceManager] Removed old backup: \(backup.lastPathComponent)")
            }
        }
    }
    
    /// Read total_requests from existing persistence file for regression detection
    private func readExistingTotalRequests() -> Int? {
        guard FileManager.default.fileExists(atPath: persistenceFileURL.path),
              let data = try? Data(contentsOf: persistenceFileURL),
              let response = try? JSONDecoder().decode(UsageExportResponse.self, from: data) else {
            return nil
        }
        return response.usage.totalRequests
    }
    
    /// Clean up any leftover temp files from interrupted exports
    private func cleanupTempFiles() {
        let fm = FileManager.default
        let quotioDir = persistenceFileURL.deletingLastPathComponent()
        guard let files = try? fm.contentsOfDirectory(at: quotioDir, includingPropertiesForKeys: nil) else { return }
        
        for file in files where file.lastPathComponent.hasPrefix("usage-persistence-temp-") {
            try? fm.removeItem(at: file)
            print("[UsageStatsPersistenceManager] Cleaned up temp file: \(file.lastPathComponent)")
        }
    }
    
    /// Returns false if new data appears to be a regression (significantly less than existing data)
    private func shouldAllowExport(newTotalRequests: Int?) -> Bool {
        guard let newCount = newTotalRequests,
              let existingCount = readExistingTotalRequests(),
              existingCount > 0 else {
            return true  // Allow if we can't compare
        }
        
        let ratio = Double(newCount) / Double(existingCount)
        if ratio < regressionThreshold {
            print("[UsageStatsPersistenceManager] Regression detected: \(newCount) vs \(existingCount) (ratio: \(ratio)). Export blocked.")
            return false
        }
        return true
    }
    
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
    
    @discardableResult
    func exportToFile() async -> Bool {
        guard !isExporting else {
            print("[UsageStatsPersistenceManager] Export already in progress, skipping")
            return false
        }
        isExporting = true
        defer { isExporting = false }
        
        guard let client = apiClient else {
            print("[UsageStatsPersistenceManager] No API client configured")
            return false
        }
        
        do {
            let exportData = try await client.exportUsageStats()
            
            if !shouldAllowExport(newTotalRequests: exportData.usage.totalRequests) {
                return false
            }
            
            backupCurrentFile()
            
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(exportData)
            
            // Atomic write: temp file → validate → rename
            let tempURL = persistenceFileURL.deletingLastPathComponent()
                .appendingPathComponent("usage-persistence-temp-\(UUID().uuidString).json")
            try data.write(to: tempURL)
            
            let _ = try JSONDecoder().decode(UsageExportResponse.self, from: Data(contentsOf: tempURL))
            
            let fm = FileManager.default
            if fm.fileExists(atPath: persistenceFileURL.path) {
                try fm.removeItem(at: persistenceFileURL)
            }
            try fm.moveItem(at: tempURL, to: persistenceFileURL)
            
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
            
            // If file is corrupted, backup it instead of deleting to preserve data for recovery
            if (error as? DecodingError) != nil {
                backupCurrentFile()
                print("[UsageStatsPersistenceManager] Backed up corrupted persistence file")
            }
            
            return false
        }
    }
    
    // MARK: - Lifecycle
    
    /// Called when proxy starts (not attach). Imports data with retry and starts timer only if import succeeds.
    /// Uses exponential backoff because CLIProxyAPI backend may not be fully initialized yet.
    func onProxyStart() async {
        let maxAttempts = 5
        var attempt = 0
        var delayMs: UInt64 = 200  // Start with 200ms
        
        while attempt < maxAttempts {
            attempt += 1
            let success = await importFromFile()
            
            if success {
                startTimer()
                return
            }
            
            if attempt < maxAttempts {
                print("[UsageStatsPersistenceManager] Import attempt \(attempt)/\(maxAttempts) failed, retrying in \(delayMs)ms...")
                try? await Task.sleep(nanoseconds: delayMs * 1_000_000)
                delayMs = min(delayMs * 2, 2000)  // Cap at 2 seconds
            }
        }
        
        print("[UsageStatsPersistenceManager] Import failed after \(maxAttempts) attempts, timer not started to protect existing data")
    }
    
    /// Called when proxy stops. Exports data and stops timer.
    func onProxyStop() async {
        stopTimer()
        await exportToFile()
    }
    
    /// Called on app termination. Best-effort async export.
    /// WARNING: Do NOT use semaphore.wait() here - causes deadlock on @MainActor.
    func onAppTerminate() {
        stopTimer()
        Task { @MainActor in
            _ = await exportToFile()
        }
    }
}

//
//  ConfigFileWatcher.swift
//  Quotio
//
//  Monitors config.yaml for changes using DispatchSource file system events.
//  Debounces rapid changes and properly manages file descriptor lifecycle.
//

import Foundation

@MainActor
@Observable
final class ConfigFileWatcher {
    static let shared = ConfigFileWatcher()
    
    private(set) var isWatching = false
    var onFileChanged: (() -> Void)?
    
    /// Temporarily ignore file changes (set before writing to config, clear after)
    var ignoreChanges = false
    
    private var fileDescriptor: Int32 = -1
    private var dispatchSource: DispatchSourceFileSystemObject?
    private var debounceWorkItem: DispatchWorkItem?
    private var watchedPath: String?
    
    /// Debounce delay in seconds
    private let debounceDelay: TimeInterval = 0.5
    
    private init() {}
    
    // MARK: - Public Methods
    
    /// Start watching a file for changes
    /// - Parameter path: Absolute path to the file to watch
    func startWatching(path: String) {
        // Stop any existing watcher first
        stopWatching()
        
        watchedPath = path
        
        // Open file descriptor
        fileDescriptor = open(path, O_EVTONLY)
        guard fileDescriptor >= 0 else {
            Log.warning("ConfigFileWatcher: Failed to open file: \(path)")
            return
        }
        
        // Create dispatch source for file system events
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .delete, .rename],
            queue: DispatchQueue.global(qos: .utility)
        )
        
        // Set event handler
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.handleFileEvent()
            }
        }
        
        // Set cancel handler to clean up file descriptor
        source.setCancelHandler { [weak self] in
            guard let self = self else { return }
            if self.fileDescriptor >= 0 {
                close(self.fileDescriptor)
                self.fileDescriptor = -1
            }
        }
        
        dispatchSource = source
        source.resume()
        isWatching = true
        
        Log.proxy("ConfigFileWatcher: Started watching: \(path)")
    }
    
    /// Stop watching the current file
    func stopWatching() {
        // Cancel any pending debounce
        debounceWorkItem?.cancel()
        debounceWorkItem = nil
        
        // Cancel dispatch source (this triggers the cancel handler)
        if let source = dispatchSource {
            source.cancel()
            dispatchSource = nil
        } else if fileDescriptor >= 0 {
            // Fallback: close file descriptor if source wasn't created
            close(fileDescriptor)
            fileDescriptor = -1
        }
        
        if isWatching {
            Log.proxy("ConfigFileWatcher: Stopped watching: \(watchedPath ?? "unknown")")
        }
        
        isWatching = false
        watchedPath = nil
    }
    
    // MARK: - Private Methods
    
    private func handleFileEvent() {
        // Cancel any pending debounce
        debounceWorkItem?.cancel()
        
        // Create new debounced work item
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.notifyFileChanged()
            }
        }
        
        debounceWorkItem = workItem
        
        // Schedule debounced callback
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceDelay, execute: workItem)
    }
    
    private func notifyFileChanged() {
        guard isWatching, !ignoreChanges else { return }
        
        Log.proxy("ConfigFileWatcher: File changed: \(watchedPath ?? "unknown")")
        onFileChanged?()
        
        // Handle file deletion/rename - need to re-watch
        if let path = watchedPath {
            let fileExists = FileManager.default.fileExists(atPath: path)
            if !fileExists {
                Log.proxy("ConfigFileWatcher: File was deleted or renamed, stopping watcher")
                stopWatching()
            }
        }
    }
    
}

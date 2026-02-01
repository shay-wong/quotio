//
//  PortAvailabilityChecker.swift
//  Quotio - CLIProxyAPI GUI Wrapper
//

import Foundation

// MARK: - Shared Port Utilities

/// Get all PIDs listening on a port (synchronous, nonisolated).
/// - Parameters:
///   - port: The port number to check
///   - listenOnly: If true, only return LISTEN state processes
/// - Returns: Array of PIDs, empty if none found
nonisolated func getPidsOnPort(_ port: UInt16, listenOnly: Bool = false) -> [Int32] {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
    process.arguments = listenOnly 
        ? ["-ti", "tcp:\(port)", "-sTCP:LISTEN"]
        : ["-ti", "tcp:\(port)"]
    
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    
    do {
        try process.run()
        process.waitUntilExit()
        
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !output.isEmpty else {
            return []
        }
        
        return output.components(separatedBy: .newlines).compactMap { 
            Int32($0.trimmingCharacters(in: .whitespaces)) 
        }
    } catch {
        return []
    }
}

/// Synchronous force kill of all processes on a port.
/// - Parameters:
///   - port: The port number to clear
///   - signal: The signal to send (default: SIGKILL)
/// - Returns: true if kill was sent or no process exists
nonisolated func forceKillProcessOnPort(_ port: UInt16, signal: Int32 = SIGKILL) -> Bool {
    let pids = getPidsOnPort(port)
    if pids.isEmpty { return true }
    
    var killedAny = false
    for pid in pids {
        if kill(pid, signal) == 0 {
            killedAny = true
        }
    }
    return killedAny
}

// MARK: - Data Models

struct PortOccupyingProcess: Sendable {
    let pid: Int32
    let name: String
    let executablePath: String?
    
    nonisolated var isCliProxyApi: Bool {
        let lowercaseName = name.lowercased()
        let lowercasePath = (executablePath ?? "").lowercased()
        
        let cliProxyIndicators = ["cliproxyapi", "cli-proxy-api", "cli-proxy-api-plus"]
        
        return cliProxyIndicators.contains { indicator in
            lowercaseName.contains(indicator) || lowercasePath.contains(indicator)
        }
    }
    
    nonisolated var managedBy: InstanceManager {
        guard let path = executablePath?.lowercased() else {
            return .unknown
        }
        
        if path.contains("quotio") || path.contains("application support/quotio") {
            return .quotio
        } else if path.contains("homebrew") || path.contains("/usr/local/") || path.contains("/opt/homebrew/") {
            return .homebrew
        } else if path.contains("docker") || path.contains("/var/lib/docker/") {
            return .docker
        }
        
        return .unknown
    }
}

enum InstanceManager: String, Sendable {
    case quotio
    case homebrew
    case docker
    case unknown
    
    var displayName: String {
        switch self {
        case .quotio: return "Quotio"
        case .homebrew: return "Homebrew"
        case .docker: return "Docker"
        case .unknown: return "unknown.source".localized()
        }
    }
}

struct PortStatus: Sendable {
    let port: UInt16
    let isAvailable: Bool
    let occupyingProcess: PortOccupyingProcess?
}

struct PortConflict: Sendable, Identifiable {
    let id = UUID()
    let port: UInt16
    let occupyingProcess: PortOccupyingProcess
    let suggestedResolutions: [ConflictResolution]
    
    var isCliProxyApiConflict: Bool {
        occupyingProcess.isCliProxyApi
    }
}

enum ConflictResolution: Hashable, Sendable {
    case killProcess(pid: Int32, processName: String)
    case useAlternatePort(suggestedPort: UInt16)
    case quotaOnlyMode
    
    var displayText: String {
        switch self {
        case .killProcess(_, let name):
            return String(format: "conflict.resolution.kill".localized(), name)
        case .useAlternatePort(let port):
            return String(format: "conflict.resolution.usePort".localized(), port)
        case .quotaOnlyMode:
            return "conflict.resolution.quotaOnly".localized()
        }
    }
    
    var systemImage: String {
        switch self {
        case .killProcess: return "xmark.circle"
        case .useAlternatePort: return "arrow.right.circle"
        case .quotaOnlyMode: return "chart.bar.xaxis"
        }
    }
}

// MARK: - Port Availability Checker

actor PortAvailabilityChecker {
    
    func checkPort(_ port: UInt16) async -> PortStatus {
        if let process = await getProcessOnPort(port) {
            return PortStatus(port: port, isAvailable: false, occupyingProcess: process)
        }
        return PortStatus(port: port, isAvailable: true, occupyingProcess: nil)
    }
    
    func checkPorts(_ ports: [UInt16]) async -> [UInt16: PortStatus] {
        await withTaskGroup(of: (UInt16, PortStatus).self) { group in
            for port in ports {
                group.addTask {
                    let status = await self.checkPort(port)
                    return (port, status)
                }
            }
            
            var results: [UInt16: PortStatus] = [:]
            for await (port, status) in group {
                results[port] = status
            }
            return results
        }
    }
    
    func findAvailablePort(startingFrom startPort: UInt16, maxAttempts: Int = 10) async -> UInt16? {
        for offset in 0..<maxAttempts {
            let port = startPort + UInt16(offset)
            guard port <= 65535 else { break }
            
            if await getPidOnPort(port) == nil {
                return port
            }
        }
        return nil
    }
    
    // MARK: - Process Discovery
    
    func getProcessOnPort(_ port: UInt16) async -> PortOccupyingProcess? {
        guard let pid = await getPidOnPort(port) else {
            return nil
        }
        
        return await getProcessDetails(pid: pid)
    }
    
    func killProcessOnPort(_ port: UInt16, force: Bool = false) async -> Bool {
        Log.proxy("killProcessOnPort: port=\(port), force=\(force)")
        
        guard let process = await getProcessOnPort(port) else {
            Log.proxy("killProcessOnPort: no process found on port \(port), returning true")
            return true
        }
        
        Log.proxy("killProcessOnPort: found process \(process.name) (pid=\(process.pid), path=\(process.executablePath ?? "nil"))")
        
        if let brewService = await detectBrewService(for: process) {
            Log.proxy("killProcessOnPort: detected brew service '\(brewService)', attempting brew services stop")
            if await stopBrewService(brewService) {
                Log.proxy("killProcessOnPort: brew services stop succeeded, waiting for port release")
                return await waitForPortRelease(port, maxAttempts: 30, interval: 500_000_000)
            }
            Log.proxy("killProcessOnPort: brew services stop failed, falling back to kill")
        }
        
        Log.proxy("killProcessOnPort: using killProcessWithRetry")
        return await killProcessWithRetry(port: port, force: force, maxAttempts: 3)
    }
    
    private func killProcessWithRetry(port: UInt16, force: Bool, maxAttempts: Int) async -> Bool {
        for attempt in 1...maxAttempts {
            guard let pid = await getPidOnPort(port) else {
                return true
            }
            
            let signal = (attempt == maxAttempts || force) ? SIGKILL : SIGTERM
            let result = kill(pid, signal)
            
            if result == 0 {
                if await waitForPortRelease(port, maxAttempts: 30, interval: 500_000_000) {
                    return true
                }
            }
        }
        
        return await getPidOnPort(port) == nil
    }
    
    private func waitForPortRelease(_ port: UInt16, maxAttempts: Int, interval: UInt64) async -> Bool {
        for attempt in 1...maxAttempts {
            try? await Task.sleep(nanoseconds: interval)
            let noProcess = await getPidOnPort(port) == nil
            Log.proxy("waitForPortRelease: port=\(port), attempt=\(attempt)/\(maxAttempts), noProcess=\(noProcess)")
            if noProcess {
                return true
            }
        }
        return false
    }
    
    private nonisolated func findBrewPath() -> URL? {
        let candidates = [
            "/opt/homebrew/bin/brew",
            "/usr/local/bin/brew",
            "/home/linuxbrew/.linuxbrew/bin/brew"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        return nil
    }
    
    private func detectBrewService(for process: PortOccupyingProcess) async -> String? {
        guard let path = process.executablePath,
              path.contains("/homebrew/") || path.contains("/usr/local/") || path.contains("/linuxbrew/"),
              let brewPath = findBrewPath() else {
            return nil
        }
        
        let serviceName = process.name.lowercased()
        let checkProcess = Process()
        checkProcess.executableURL = brewPath
        checkProcess.arguments = ["services", "list"]
        
        let pipe = Pipe()
        checkProcess.standardOutput = pipe
        checkProcess.standardError = FileHandle.nullDevice
        
        do {
            try checkProcess.run()
            checkProcess.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8) else { return nil }
            
            for line in output.components(separatedBy: "\n") {
                let parts = line.split(separator: " ")
                if let name = parts.first, name.lowercased().contains(serviceName) {
                    return String(name)
                }
            }
        } catch {
            return nil
        }
        
        return nil
    }
    
    private func stopBrewService(_ serviceName: String) async -> Bool {
        guard let brewPath = findBrewPath() else { return false }
        
        let process = Process()
        process.executableURL = brewPath
        process.arguments = ["services", "stop", serviceName]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
    
    // MARK: - Conflict Resolution
    
    func generateConflictResolutions(
        for portStatus: PortStatus,
        alternatePort: UInt16? = nil
    ) async -> PortConflict? {
        guard !portStatus.isAvailable,
              let process = portStatus.occupyingProcess else {
            return nil
        }
        
        var resolutions: [ConflictResolution] = []
        
        resolutions.append(.killProcess(pid: process.pid, processName: process.name))
        
        if let altPort = alternatePort {
            resolutions.append(.useAlternatePort(suggestedPort: altPort))
        } else if let foundPort = await findAvailablePort(startingFrom: portStatus.port + 1) {
            resolutions.append(.useAlternatePort(suggestedPort: foundPort))
        }
        
        resolutions.append(.quotaOnlyMode)
        
        return PortConflict(
            port: portStatus.port,
            occupyingProcess: process,
            suggestedResolutions: resolutions
        )
    }
    
    // MARK: - Private Helpers
    
    private func getPidOnPort(_ port: UInt16) async -> Int32? {
        getPidsOnPort(port, listenOnly: true).first
    }
    
    private func getProcessDetails(pid: Int32) async -> PortOccupyingProcess? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "args="]
        
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        
        do {
            try process.run()
            process.waitUntilExit()
            
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            guard let output = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !output.isEmpty else {
                return nil
            }
            
            let executablePath = extractExecutablePath(from: output)
            let name = URL(fileURLWithPath: executablePath).lastPathComponent
            
            let process = PortOccupyingProcess(
                pid: pid,
                name: name,
                executablePath: executablePath
            )
            Log.proxy("getProcessDetails: pid=\(pid), name=\(name), path=\(executablePath), isCliProxyApi=\(process.isCliProxyApi), managedBy=\(process.managedBy.rawValue)")
            return process
        } catch {
            return nil
        }
    }
    
    private nonisolated func extractExecutablePath(from args: String) -> String {
        var path = ""
        var inQuotes = false
        var escapeNext = false
        
        for char in args {
            if escapeNext {
                path.append(char)
                escapeNext = false
                continue
            }
            
            if char == "\\" {
                escapeNext = true
                continue
            }
            
            if char == "\"" || char == "'" {
                inQuotes.toggle()
                continue
            }
            
            if char == " " && !inQuotes {
                break
            }
            
            path.append(char)
        }
        
        return path
    }
}

// MARK: - Convenience Extensions

extension PortAvailabilityChecker {
    func checkProxyPorts(userPort: UInt16, internalPort: UInt16) async -> (user: PortStatus, internal: PortStatus) {
        let statuses = await checkPorts([userPort, internalPort])
        return (
            user: statuses[userPort] ?? PortStatus(port: userPort, isAvailable: true, occupyingProcess: nil),
            internal: statuses[internalPort] ?? PortStatus(port: internalPort, isAvailable: true, occupyingProcess: nil)
        )
    }
}

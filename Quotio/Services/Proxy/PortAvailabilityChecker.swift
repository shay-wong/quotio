//
//  PortAvailabilityChecker.swift
//  Quotio - CLIProxyAPI GUI Wrapper
//

import Foundation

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
    case attachToExisting
    case quotaOnlyMode
    
    var displayText: String {
        switch self {
        case .killProcess(_, let name):
            return String(format: "conflict.resolution.kill".localized(), name)
        case .useAlternatePort(let port):
            return String(format: "conflict.resolution.usePort".localized(), port)
        case .attachToExisting:
            return "conflict.resolution.attach".localized()
        case .quotaOnlyMode:
            return "conflict.resolution.quotaOnly".localized()
        }
    }
    
    var systemImage: String {
        switch self {
        case .killProcess: return "xmark.circle"
        case .useAlternatePort: return "arrow.right.circle"
        case .attachToExisting: return "link.circle"
        case .quotaOnlyMode: return "chart.bar.xaxis"
        }
    }
}

// MARK: - Port Availability Checker

actor PortAvailabilityChecker {
    
    func checkPort(_ port: UInt16) async -> PortStatus {
        let isAvailable = checkPortAvailability(port)
        
        if isAvailable {
            return PortStatus(port: port, isAvailable: true, occupyingProcess: nil)
        }
        
        if let process = await getProcessOnPort(port) {
            return PortStatus(port: port, isAvailable: false, occupyingProcess: process)
        }
        
        return PortStatus(
            port: port,
            isAvailable: false,
            occupyingProcess: PortOccupyingProcess(pid: -1, name: "unknown", executablePath: nil)
        )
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
            
            if checkPortAvailability(port) {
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
        guard let pid = await getPidOnPort(port) else {
            return true
        }
        
        let signal = force ? SIGKILL : SIGTERM
        let result = kill(pid, signal)
        
        if result == 0 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            return true
        }
        
        return false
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
        
        if process.isCliProxyApi {
            resolutions.append(.attachToExisting)
        }
        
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
    
    private nonisolated func checkPortAvailability(_ port: UInt16) -> Bool {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { return false }
        defer { close(socketFD) }
        
        var reuseAddr: Int32 = 1
        setsockopt(socketFD, SOL_SOCKET, SO_REUSEADDR, &reuseAddr, socklen_t(MemoryLayout<Int32>.size))
        
        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        addr.sin_addr.s_addr = INADDR_ANY
        
        let result = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPtr in
                bind(socketFD, sockaddrPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        
        return result == 0
    }
    
    private func getPidOnPort(_ port: UInt16) async -> Int32? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
        process.arguments = ["-ti", "tcp:\(port)"]
        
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
            
            let firstLine = output.components(separatedBy: .newlines).first ?? output
            return Int32(firstLine.trimmingCharacters(in: .whitespaces))
        } catch {
            return nil
        }
    }
    
    private func getProcessDetails(pid: Int32) async -> PortOccupyingProcess? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "comm=,args="]
        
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
            
            let parts = output.split(separator: " ", maxSplits: 1)
            let name = String(parts.first ?? "")
            let fullPath = parts.count > 1 ? String(parts[1]).components(separatedBy: " ").first : nil
            
            return PortOccupyingProcess(
                pid: pid,
                name: name,
                executablePath: fullPath
            )
        } catch {
            return nil
        }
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

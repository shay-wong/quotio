//
//  ProxyInstanceDiscovery.swift
//  Quotio - CLIProxyAPI Instance Discovery
//

import Foundation

struct DiscoveredInstance: Sendable, Identifiable {
    let id = UUID()
    let port: UInt16
    let pid: Int32
    let executablePath: String?
    let managedBy: InstanceManager
    let isResponding: Bool
    let isKeyCompatible: Bool
}

enum InstanceRelation: Sendable {
    case compatible
    case keyMismatch(instance: DiscoveredInstance)
    case differentService(process: PortOccupyingProcess)
}

actor ProxyInstanceDiscovery {
    private let portChecker: PortAvailabilityChecker
    private let apiClientBuilder: (UInt16, String) -> ManagementAPIClient
    
    init(
        portChecker: PortAvailabilityChecker,
        apiClientBuilder: @escaping (UInt16, String) -> ManagementAPIClient = { port, key in
            ManagementAPIClient(baseURL: "http://localhost:\(port)", authKey: key)
        }
    ) {
        self.portChecker = portChecker
        self.apiClientBuilder = apiClientBuilder
    }
    
    func discoverInstanceOnPort(_ port: UInt16, secretKey: String) async -> InstanceRelation {
        let portStatus = await portChecker.checkPort(port)
        
        guard !portStatus.isAvailable else {
            return .differentService(
                process: PortOccupyingProcess(pid: -1, name: "none", executablePath: nil)
            )
        }
        
        guard let process = portStatus.occupyingProcess else {
            return .differentService(
                process: PortOccupyingProcess(pid: -1, name: "unknown", executablePath: nil)
            )
        }
        
        guard process.isCliProxyApi else {
            return .differentService(process: process)
        }
        
        let apiClient = apiClientBuilder(port, secretKey)
        let isResponding = await apiClient.checkProxyResponding()
        
        if !isResponding {
            return .keyMismatch(instance: DiscoveredInstance(
                port: port,
                pid: process.pid,
                executablePath: process.executablePath,
                managedBy: process.managedBy,
                isResponding: false,
                isKeyCompatible: false
            ))
        }
        
        let isKeyValid = await verifyKey(apiClient: apiClient)
        
        if isKeyValid {
            return .compatible
        } else {
            return .keyMismatch(instance: DiscoveredInstance(
                port: port,
                pid: process.pid,
                executablePath: process.executablePath,
                managedBy: process.managedBy,
                isResponding: true,
                isKeyCompatible: false
            ))
        }
    }
    
    func findCliProxyApiInstances(
        commonPorts: [UInt16] = [8317, 8417, 8080, 8081],
        secretKey: String
    ) async -> [DiscoveredInstance] {
        var instances: [DiscoveredInstance] = []
        
        for port in commonPorts {
            let portStatus = await portChecker.checkPort(port)
            
            guard !portStatus.isAvailable,
                  let process = portStatus.occupyingProcess,
                  process.isCliProxyApi else {
                continue
            }
            
            let apiClient = apiClientBuilder(port, secretKey)
            let isResponding = await apiClient.checkProxyResponding()
            let isKeyValid = isResponding ? await verifyKey(apiClient: apiClient) : false
            
            instances.append(DiscoveredInstance(
                port: port,
                pid: process.pid,
                executablePath: process.executablePath,
                managedBy: process.managedBy,
                isResponding: isResponding,
                isKeyCompatible: isKeyValid
            ))
        }
        
        return instances
    }
    
    private func verifyKey(apiClient: ManagementAPIClient) async -> Bool {
        do {
            _ = try await apiClient.fetchAuthFiles()
            return true
        } catch {
            return false
        }
    }
}

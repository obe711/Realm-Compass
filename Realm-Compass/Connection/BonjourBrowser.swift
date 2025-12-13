import Foundation
import Combine
import Network

/// Discovered RealmInspector service
public struct DiscoveredDevice: Identifiable, Hashable {
    public let id: UUID
    public let name: String
    public let endpoint: NWEndpoint
    public let platform: String
    public let version: String
    
    public init(id: UUID = UUID(), name: String, endpoint: NWEndpoint, platform: String = "iOS", version: String = "1.0") {
        self.id = id
        self.name = name
        self.endpoint = endpoint
        self.platform = platform
        self.version = version
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    public static func == (lhs: DiscoveredDevice, rhs: DiscoveredDevice) -> Bool {
        lhs.id == rhs.id
    }
}

/// Browses for RealmInspector services on the local network via Bonjour
@MainActor
public final class BonjourBrowser: ObservableObject {
    
    // MARK: - Service Configuration
    
    public static let serviceType = "_realminspector._tcp"
    
    // MARK: - Published Properties
    
    @Published public private(set) var devices: [DiscoveredDevice] = []
    @Published public private(set) var isSearching = false
    @Published public private(set) var error: Error?
    
    // MARK: - Private Properties
    
    private var browser: NWBrowser?
    private var endpointToDevice: [NWEndpoint: DiscoveredDevice] = [:]
    
    // MARK: - Initialization
    
    public init() {}
    
    // MARK: - Browsing
    
    /// Start browsing for RealmInspector services
    public func startBrowsing() {
        guard browser == nil else { return }
        
        let parameters = NWParameters()
        parameters.includePeerToPeer = true
        
        let browserDescriptor = NWBrowser.Descriptor.bonjour(
            type: Self.serviceType,
            domain: "local."
        )
        
        browser = NWBrowser(for: browserDescriptor, using: parameters)
        
        browser?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                self?.handleStateUpdate(state)
            }
        }
        
        browser?.browseResultsChangedHandler = { [weak self] results, changes in
            Task { @MainActor in
                self?.handleResultsChanged(results: results, changes: changes)
            }
        }
        
        browser?.start(queue: .main)
        isSearching = true
        
        print("[RealmCompass] Started browsing for devices...")
    }
    
    /// Stop browsing
    public func stopBrowsing() {
        browser?.cancel()
        browser = nil
        isSearching = false
        
        print("[RealmCompass] Stopped browsing")
    }
    
    /// Refresh the device list
    public func refresh() {
        stopBrowsing()
        devices.removeAll()
        endpointToDevice.removeAll()
        startBrowsing()
    }
    
    // MARK: - Private Methods
    
    private func handleStateUpdate(_ state: NWBrowser.State) {
        switch state {
        case .ready:
            isSearching = true
            error = nil
            print("[RealmCompass] Browser ready")
            
        case .failed(let browserError):
            isSearching = false
            error = browserError
            print("[RealmCompass] Browser failed: \(browserError)")
            
        case .cancelled:
            isSearching = false
            print("[RealmCompass] Browser cancelled")
            
        default:
            break
        }
    }
    
    private func handleResultsChanged(results: Set<NWBrowser.Result>, changes: Set<NWBrowser.Result.Change>) {
        for change in changes {
            switch change {
            case .added(let result):
                handleServiceAdded(result)
                
            case .removed(let result):
                handleServiceRemoved(result)
                
            case .changed(old: _, new: let newResult, flags: _):
                handleServiceRemoved(newResult)
                handleServiceAdded(newResult)
                
            @unknown default:
                break
            }
        }
    }
    
    private func handleServiceAdded(_ result: NWBrowser.Result) {
        let endpoint = result.endpoint
        
        // Extract service name from endpoint
        let name: String
        if case .service(let serviceName, _, _, _) = endpoint {
            name = serviceName
        } else {
            name = "Unknown Device"
        }
        
        // Extract metadata from TXT record if available
        var platform = "iOS"
        var version = "1.0"
        
        if case .bonjour(let txtRecord) = result.metadata {
            if let platformString = txtRecord["platform"] {
                platform = platformString
            }
//            if let platformData = txtRecord["platform"], let platformString = String(data: platformData, encoding: .utf8) {
//                platform = platformString
//            }
            if let versionString = txtRecord["version"] {
                version = versionString
            }
//            if let versionData = txtRecord["version"], let versionString = String(data: versionData, encoding: .utf8) {
//                version = versionString
//            }
        }
        
        let device = DiscoveredDevice(
            name: name,
            endpoint: endpoint,
            platform: platform,
            version: version
        )
        
        endpointToDevice[endpoint] = device
        devices = Array(endpointToDevice.values).sorted { $0.name < $1.name }
        
        print("[RealmCompass] Device discovered: \(name)")
    }
    
    private func handleServiceRemoved(_ result: NWBrowser.Result) {
        let endpoint = result.endpoint
        
        if let device = endpointToDevice.removeValue(forKey: endpoint) {
            devices = Array(endpointToDevice.values).sorted { $0.name < $1.name }
            print("[RealmCompass] Device removed: \(device.name)")
        }
    }
}

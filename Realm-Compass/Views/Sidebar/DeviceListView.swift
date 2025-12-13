import SwiftUI

/// Displays the list of discovered devices in the sidebar
struct DeviceListView: View {
    @ObservedObject var browser: BonjourBrowser
    @ObservedObject var appState: AppState
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Label("Devices", systemImage: "iphone.radiowaves.left.and.right")
                    .font(.headline)
                    .foregroundColor(.secondary)
                
                Spacer()
                
                // Refresh button
                Button(action: { browser.refresh() }) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
                .help("Refresh device list")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            
            Divider()
            
            if browser.devices.isEmpty {
                // Empty state
                VStack(spacing: 8) {
                    if browser.isSearching {
                        ProgressView()
                            .scaleEffect(0.8)
                        Text("Searching...")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        Image(systemName: "iphone.slash")
                            .font(.system(size: 24))
                            .foregroundColor(.secondary)
                        Text("No devices found")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Text("Make sure RealmInspector is running on your iOS device")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 80)
                .padding()
            } else {
                // Device list
                List(browser.devices, selection: Binding(
                    get: { appState.selectedDevice },
                    set: { device in
                        if let device = device {
                            appState.connectToDevice(device)
                        }
                    }
                )) { device in
                    DeviceRow(
                        device: device,
                        isConnected: appState.connection?.device.id == device.id && appState.connection?.state.isConnected == true,
                        connectionState: appState.connection?.device.id == device.id ? appState.connection?.state : nil
                    )
                    .tag(device)
                }
                .listStyle(.sidebar)
            }
        }
    }
}

/// A single device row
struct DeviceRow: View {
    let device: DiscoveredDevice
    let isConnected: Bool
    let connectionState: ConnectionState?
    
    var body: some View {
        HStack(spacing: 8) {
            // Device icon
            Image(systemName: device.platform == "iOS" ? "iphone" : "desktopcomputer")
                .font(.system(size: 16))
                .foregroundColor(isConnected ? .green : .secondary)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                
                HStack(spacing: 4) {
                    Text(device.platform)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    
                    Text("•")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                    
                    Text("v\(device.version)")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            // Connection status indicator
            if let state = connectionState {
                ConnectionIndicator(state: state)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Connection status indicator
struct ConnectionIndicator: View {
    let state: ConnectionState
    
    var body: some View {
        switch state {
        case .disconnected:
            Circle()
                .fill(Color.gray)
                .frame(width: 8, height: 8)
        case .connecting:
            ProgressView()
                .scaleEffect(0.5)
                .frame(width: 16, height: 16)
        case .connected:
            Circle()
                .fill(Color.green)
                .frame(width: 8, height: 8)
        case .failed:
            Circle()
                .fill(Color.red)
                .frame(width: 8, height: 8)
        }
    }
}

#Preview {
    let browser = BonjourBrowser()
    let appState = AppState.shared
    
    return DeviceListView(browser: browser, appState: appState)
        .frame(width: 250, height: 300)
}

import SwiftUI

/// Main content view with three-column navigation
struct ContentView: View {
    @StateObject private var appState = AppState.shared
    
    var body: some View {
        NavigationSplitView {
            // Sidebar: Devices and Schemas
            SidebarView(appState: appState)
                .navigationSplitViewColumnWidth(min: 200, ideal: 250, max: 300)
        } content: {
            // Content: Document list
            ContentColumnView(appState: appState)
                .navigationSplitViewColumnWidth(min: 300, ideal: 400, max: nil)
        } detail: {
            // Detail: Document viewer
            DetailColumnView(appState: appState)
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                // Connection status
                if let connection = appState.connection {
                    ConnectionStatusView(connection: connection)
                }
            }
            
            ToolbarItemGroup(placement: .primaryAction) {
                // Disconnect button
                if appState.connection != nil {
                    Button(action: { appState.disconnectFromDevice() }) {
                        Label("Disconnect", systemImage: "xmark.circle")
                    }
                    .help("Disconnect from device")
                }
            }
        }
    }
}

/// Sidebar with devices and schemas
struct SidebarView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        VStack(spacing: 0) {
            // Device list section
            DeviceListView(
                browser: appState.browser,
                appState: appState
            )
            .frame(minHeight: 150, maxHeight: 200)
            
            Divider()
            
            // Schema list section (only when connected)
            if let connection = appState.connection, connection.state.isConnected {
                SchemaListView(
                    connection: connection,
                    appState: appState
                )
                .onAppear {
                    print("[RealmCompass] SchemaListView appeared - schemas: \(connection.schemas.count)")
                }
            } else {
                // Empty state when not connected
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "arrow.up.left")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    Text("Connect to a device")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("Select a device above to browse its Realm database")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                    Spacer()
                }
            }
        }
    }
}

/// Content column showing document list
struct ContentColumnView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        Group {
            if appState.selectedSchema != nil {
                DocumentListView(appState: appState)
            } else if appState.connection?.state.isConnected == true {
                // Connected but no schema selected
                VStack(spacing: 12) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text("Select a type")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("Choose a type from the sidebar to view its documents")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            } else {
                // Not connected
                VStack(spacing: 12) {
                    Image(systemName: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text("No device connected")
                        .font(.headline)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

/// Detail column showing document details
struct DetailColumnView: View {
    @ObservedObject var appState: AppState
    
    var body: some View {
        Group {
            if let document = appState.selectedDocument {
                DocumentDetailView(
                    document: document,
                    schema: appState.detailedSchema
                )
            } else if let schema = appState.detailedSchema {
                SchemaDetailView(schema: schema)
            } else {
                NoDocumentSelectedView()
            }
        }
    }
}

/// Connection status in toolbar
struct ConnectionStatusView: View {
    @ObservedObject var connection: DeviceConnection
    
    var body: some View {
        HStack(spacing: 6) {
            // Status indicator
            Circle()
                .fill(statusColor)
                .frame(width: 8, height: 8)
            
            // Device name
            Text(connection.device.name)
                .font(.system(size: 12))
            
            // Status text
            Text(statusText)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Color(nsColor: .controlBackgroundColor))
        .cornerRadius(6)
    }
    
    private var statusColor: Color {
        switch connection.state {
        case .disconnected: return .gray
        case .connecting: return .orange
        case .connected: return .green
        case .failed: return .red
        }
    }
    
    private var statusText: String {
        switch connection.state {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting..."
        case .connected: return "Connected"
        case .failed(let msg): return "Failed: \(msg)"
        }
    }
}

#Preview {
    ContentView()
        .frame(width: 1200, height: 700)
}

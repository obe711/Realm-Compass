import SwiftUI

/// Displays the list of Realm schemas/types in the sidebar
struct SchemaListView: View {
    @ObservedObject var connection: DeviceConnection
    @ObservedObject var appState: AppState

    @State private var searchText = ""

    init(connection: DeviceConnection, appState: AppState) {
        self.connection = connection
        self.appState = appState
        print("[RealmCompass] SchemaListView.init() - schemas count: \(connection.schemas.count)")
    }

    private var filteredSchemas: [SchemaInfo] {
        let schemas = connection.schemas
        print("[RealmCompass] SchemaListView.filteredSchemas - connection.schemas count: \(schemas.count)")
        if searchText.isEmpty {
            return schemas
        }
        return schemas.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header with Realm info
            VStack(alignment: .leading, spacing: 4) {
                if let realmInfo = connection.realmInfo {
                    HStack {
                        Image(systemName: "cylinder.split.1x2")
                            .foregroundColor(.accentColor)
                        Text("Realm")
                            .font(.headline)
                        Spacer()
                        Text("v\(realmInfo.schemaVersion)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    
                    HStack(spacing: 12) {
                        Label("\(realmInfo.objectCount)", systemImage: "doc")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        if let size = realmInfo.fileSize {
                            Label(formatBytes(size), systemImage: "internaldrive")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        if realmInfo.isSyncEnabled {
                            Label("Sync", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption)
                                .foregroundColor(.blue)
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            
            Divider()
            
            // Search
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.secondary)
                    .font(.system(size: 12))
                
                TextField("Filter types...", text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                
                if !searchText.isEmpty {
                    Button(action: { searchText = "" }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
            
            Divider()
            
            // Schema list
            if filteredSchemas.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "doc.questionmark")
                        .font(.system(size: 24))
                        .foregroundColor(.secondary)

                    if searchText.isEmpty {
                        Text("No types found")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    } else {
                        Text("No matching types")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 80)
                .padding()
                .onAppear {
                    print("[RealmCompass] Showing empty state - filteredSchemas.isEmpty: true, connection.schemas.count: \(connection.schemas.count)")
                }
            } else {
                List(filteredSchemas, selection: Binding(
                    get: { appState.selectedSchema },
                    set: { schema in
                        if let schema = schema {
                            Task {
                                await appState.selectSchema(schema)
                            }
                        }
                    }
                )) { schema in
                    SchemaRow(schema: schema, isSelected: appState.selectedSchema?.name == schema.name)
                        .tag(schema)
                }
                .listStyle(.sidebar)
                .onAppear {
                    print("[RealmCompass] Showing schema list - filteredSchemas.count: \(filteredSchemas.count)")
                }
            }
        }
    }
    
    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

/// A single schema/type row
struct SchemaRow: View {
    let schema: SchemaInfo
    let isSelected: Bool
    
    var body: some View {
        HStack(spacing: 8) {
            // Type icon
            Image(systemName: schema.isEmbedded ? "rectangle.inset.filled" : "doc.text")
                .font(.system(size: 14))
                .foregroundColor(schema.isEmbedded ? .orange : .accentColor)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(schema.name)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                
                HStack(spacing: 4) {
                    if schema.isEmbedded {
                        Text("Embedded")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                    }
                    
                    if let primaryKey = schema.primaryKey {
                        HStack(spacing: 2) {
                            Image(systemName: "key")
                                .font(.system(size: 8))
                            Text(primaryKey)
                                .font(.system(size: 10))
                        }
                        .foregroundColor(.secondary)
                    }
                }
            }
            
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    let appState = AppState.shared
    
    // Create a mock connection for preview
    struct PreviewWrapper: View {
        @StateObject var appState = AppState.shared
        
        var body: some View {
            if let connection = appState.connection {
                SchemaListView(connection: connection, appState: appState)
            } else {
                Text("No connection")
            }
        }
    }
    
    return PreviewWrapper()
        .frame(width: 250, height: 400)
}

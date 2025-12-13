//
//  Realm_CompassApp.swift
//  Realm-Compass
//
//  Created by Obe on 12/12/25.
//

import SwiftUI

@main
struct Realm_CompassApp: App {
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 1200, minHeight: 800)
        }
        .defaultSize(width: 1400, height: 900)
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified(showsTitle: true))
        .commands {
            // Enable full-screen
            CommandGroup(after: .windowSize) {
                Button("Enter Full Screen") {
                    NSApp.keyWindow?.toggleFullScreen(nil)
                }
                .keyboardShortcut("f", modifiers: [.command, .control])
            }
            // File menu
            CommandGroup(replacing: .newItem) {
                Button("Refresh") {
                    Task {
                        await AppState.shared.refresh()
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
                
                Divider()
                
                Button("Disconnect") {
                    AppState.shared.disconnectFromDevice()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(AppState.shared.connection == nil)
            }
            
            // Export menu
            CommandMenu("Export") {
                Button("Export Current Document...") {
                    Task {
                        if let doc = AppState.shared.selectedDocument {
                            _ = await ExportManager.shared.exportDocument(doc)
                        }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(AppState.shared.selectedDocument == nil)
                
                Button("Export All Documents...") {
                    Task {
                        await exportAllDocumentsFromMenu()
                    }
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(AppState.shared.selectedSchema == nil)
                
                Divider()
                
                Button("Export Schema...") {
                    Task {
                        if let schema = AppState.shared.detailedSchema {
                            _ = await ExportManager.shared.exportSchema(schema)
                        }
                    }
                }
                .disabled(AppState.shared.detailedSchema == nil)
                
                Button("Export All Schemas...") {
                    Task {
                        if let connection = AppState.shared.connection {
                            _ = await ExportManager.shared.exportAllSchemas(
                                connection.schemas,
                                realmInfo: connection.realmInfo
                            )
                        }
                    }
                }
                .disabled(AppState.shared.connection == nil)
            }
            
            // View menu additions
            CommandGroup(after: .toolbar) {
                Divider()
                
                Button("Refresh Devices") {
                    AppState.shared.browser.refresh()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
            }
            
            // Help menu
            CommandGroup(replacing: .help) {
                Button("RealmCompass Help") {
                    // Open help
                }
                
                Divider()
                
                Button("Filter Syntax Reference") {
                    // Show filter help
                }
            }
        }
        
        // Settings window
        Settings {
            SettingsView()
        }
    }
    
    @MainActor
    private func exportAllDocumentsFromMenu() async {
        guard let schema = AppState.shared.selectedSchema,
              let connection = AppState.shared.connection else { return }
        
        _ = await ExportManager.shared.exportAllDocuments(
            connection: connection,
            typeName: schema.name,
            filter: AppState.shared.currentFilter.isEmpty ? nil : AppState.shared.currentFilter
        )
    }
}


/// Settings view
struct SettingsView: View {
    @AppStorage("pageSize") private var pageSize: Int = 50
    @AppStorage("autoConnect") private var autoConnect: Bool = true
    @AppStorage("showSystemTypes") private var showSystemTypes: Bool = false
    
    var body: some View {
        TabView {
            GeneralSettingsView(
                pageSize: $pageSize,
                autoConnect: $autoConnect,
                showSystemTypes: $showSystemTypes
            )
            .tabItem {
                Label("General", systemImage: "gear")
            }
            
            AboutView()
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
        }
        .frame(width: 450, height: 250)
    }
}

struct GeneralSettingsView: View {
    @Binding var pageSize: Int
    @Binding var autoConnect: Bool
    @Binding var showSystemTypes: Bool
    
    var body: some View {
        Form {
            Section {
                Picker("Documents per page:", selection: $pageSize) {
                    Text("25").tag(25)
                    Text("50").tag(50)
                    Text("100").tag(100)
                    Text("200").tag(200)
                }
                
                Toggle("Auto-connect to last device", isOn: $autoConnect)
                
                Toggle("Show system types (prefixed with _)", isOn: $showSystemTypes)
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "cylinder.split.1x2")
                .font(.system(size: 64))
                .foregroundColor(.accentColor)
            
            Text("RealmCompass")
                .font(.title)
                .fontWeight(.bold)
            
            Text("Version 1.0.0")
                .foregroundColor(.secondary)
            
            Text("A development tool for inspecting Realm databases on iOS devices.")
                .multilineTextAlignment(.center)
                .foregroundColor(.secondary)
                .padding(.horizontal)
            
            Spacer()
            
            Link("View on GitHub", destination: URL(string: "https://github.com")!)
                .font(.caption)
        }
        .padding()
    }
}

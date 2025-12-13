import SwiftUI

/// Displays the full detail of a selected document
struct DocumentDetailView: View {
    let document: [String: Any]
    let schema: SchemaInfo?

    @ObservedObject private var appState = AppState.shared

    @State private var viewMode: ViewMode = .tree
    @State private var copiedToClipboard = false
    @State private var isExporting = false
    @State private var showExportOptions = false
    @State private var showDeleteConfirmation = false

    enum ViewMode: String, CaseIterable {
        case tree = "Tree"
        case edit = "Edit"
        case json = "JSON"
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                // Document ID
                if let id = getDocumentId() {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.text")
                            .foregroundColor(.accentColor)
                        Text(id)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .lineLimit(1)
                    }
                }

                Spacer()

                // View mode picker
                Picker("View", selection: $viewMode) {
                    ForEach(ViewMode.allCases, id: \.self) { mode in
                        Label(mode.rawValue, systemImage: iconForMode(mode))
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
                .onChange(of: viewMode) { _, newMode in
                    if newMode == .edit {
                        appState.startEditingDocument(document)
                    } else if appState.editingDocument != nil {
                        appState.cancelEditing()
                    }
                }
                
                // Edit mode buttons
                if viewMode == .edit {
                    Button(action: {
                        Task {
                            await appState.saveEditedDocument()
                            if appState.editingDocument == nil {
                                viewMode = .tree
                            }
                        }
                    }) {
                        HStack(spacing: 4) {
                            if appState.isSaving {
                                ProgressView()
                                    .controlSize(.small)
                                    .frame(width: 12, height: 12)
                            } else {
                                Image(systemName: "checkmark.circle.fill")
                            }
                            Text("Save")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(appState.isSaving)

                    Button(action: {
                        appState.cancelEditing()
                        viewMode = .tree
                    }) {
                        HStack(spacing: 4) {
                            Image(systemName: "xmark.circle")
                            Text("Cancel")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(appState.isSaving)
                } else {
                    // Normal view mode buttons
                    Button(action: copyToClipboard) {
                        HStack(spacing: 4) {
                            Image(systemName: copiedToClipboard ? "checkmark" : "doc.on.doc")
                            Text(copiedToClipboard ? "Copied!" : "Copy")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: { showExportOptions = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Export")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(isExporting)
                    .popover(isPresented: $showExportOptions, arrowEdge: .bottom) {
                        ExportOptionsPopover(
                            onExport: { options in
                                showExportOptions = false
                                exportDocument(options: options)
                            },
                            onCancel: { showExportOptions = false }
                        )
                    }

                    Button(action: { showDeleteConfirmation = true }) {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                            Text("Delete")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .foregroundColor(.red)
                    .confirmationDialog(
                        "Delete Document",
                        isPresented: $showDeleteConfirmation,
                        titleVisibility: .visible
                    ) {
                        Button("Delete", role: .destructive) {
                            deleteDocument()
                        }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("Are you sure you want to delete this document? This action cannot be undone.")
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            // Error message banner
            if let error = appState.errorMessage, viewMode == .edit {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.red)
                    Spacer()
                    Button("Dismiss") {
                        appState.errorMessage = nil
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.red)
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
                .background(Color.red.opacity(0.1))
            }

            Divider()

            // Content
            switch viewMode {
            case .tree:
                DocumentTreeView(document: document)
            case .edit:
                EditableDocumentTreeView(
                    appState: appState,
                    document: document,
                    schema: schema
                )
            case .json:
                RawJSONView(document: document)
            }
        }
        .onDisappear {
            // Clean up edit state when view disappears
            if appState.editingDocument != nil {
                appState.cancelEditing()
            }
        }
    }

    private func iconForMode(_ mode: ViewMode) -> String {
        switch mode {
        case .tree: return "list.bullet.indent"
        case .edit: return "pencil"
        case .json: return "curlybraces"
        }
    }

    private func exportDocument(options: ExportManager.ExportOptions) {
        isExporting = true
        
        Task {
            let suggestedName: String
            if let id = getDocumentId() {
                let shortId = String(id.prefix(8))
                if let schemaName = schema?.name {
                    suggestedName = "\(schemaName)_\(shortId)"
                } else {
                    suggestedName = "document_\(shortId)"
                }
            } else {
                suggestedName = "document"
            }
            
            _ = await ExportManager.shared.exportDocument(
                document,
                suggestedName: suggestedName,
                options: options
            )
            
            isExporting = false
        }
    }
    
    private func getDocumentId() -> String? {
        if let objectId = document["_id"] as? [String: Any],
           let value = objectId["value"] as? String {
            return value
        }
        
        if let id = document["_id"] as? String {
            return id
        }
        
        return nil
    }
    
    private func copyToClipboard() {
        if let jsonData = try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys]),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(jsonString, forType: .string)

            copiedToClipboard = true

            // Reset after delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                copiedToClipboard = false
            }
        }
    }

    private func deleteDocument() {
        Task {
            await AppState.shared.deleteDocument(document)
        }
    }
}

/// Raw JSON view with syntax highlighting
struct RawJSONView: View {
    let document: [String: Any]
    
    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            Text(formattedJSON)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .padding()
        }
        .background(Color(nsColor: .init(red: 0.1, green: 0.1, blue: 0.12, alpha: 1.0)))
    }
    
    private var formattedJSON: AttributedString {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys]),
              let jsonString = String(data: jsonData, encoding: .utf8) else {
            return AttributedString("Error formatting JSON")
        }
        
        // Simple syntax highlighting
        var result = AttributedString(jsonString)
        
        // This is a simplified approach - for full syntax highlighting,
        // you'd want to use a proper JSON lexer
        
        return result
    }
}

/// Empty state when no document is selected
struct NoDocumentSelectedView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            
            Text("Select a document")
                .font(.headline)
                .foregroundColor(.secondary)
            
            Text("Choose a document from the list to view its details")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

/// Schema detail view
struct SchemaDetailView: View {
    let schema: SchemaInfo
    
    @State private var isExporting = false
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Schema header
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: schema.isEmbedded ? "rectangle.inset.filled" : "doc.text")
                            .foregroundColor(schema.isEmbedded ? .orange : .accentColor)
                        Text(schema.name)
                            .font(.title2)
                            .fontWeight(.bold)
                        
                        Spacer()
                        
                        // Export schema button
                        Button(action: exportSchema) {
                            HStack(spacing: 4) {
                                Image(systemName: "square.and.arrow.up")
                                Text("Export Schema")
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isExporting)
                    }
                    
                    HStack(spacing: 12) {
                        if schema.isEmbedded {
                            Label("Embedded", systemImage: "square.stack.3d.up")
                                .foregroundColor(.orange)
                        }
                        
                        if let pk = schema.primaryKey {
                            Label("Primary Key: \(pk)", systemImage: "key")
                                .foregroundColor(.secondary)
                        }
                        
                        Label("\(schema.properties.count) properties", systemImage: "list.bullet")
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                }
                
                Divider()
                
                // Properties table
                Text("Properties")
                    .font(.headline)
                
                LazyVStack(alignment: .leading, spacing: 0) {
                    // Header row
                    HStack {
                        Text("Name")
                            .frame(width: 150, alignment: .leading)
                        Text("Type")
                            .frame(width: 150, alignment: .leading)
                        Text("Attributes")
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .background(Color(nsColor: .controlBackgroundColor))
                    
                    ForEach(schema.properties, id: \.name) { property in
                        PropertyRow(property: property)
                    }
                }
                .background(Color(nsColor: .textBackgroundColor))
                .cornerRadius(8)
            }
            .padding()
        }
    }
    
    private func exportSchema() {
        isExporting = true
        
        Task {
            _ = await ExportManager.shared.exportSchema(schema)
            isExporting = false
        }
    }
}

struct PropertyRow: View {
    let property: PropertyInfo
    
    var body: some View {
        HStack {
            // Name
            HStack(spacing: 4) {
                if property.isPrimaryKey {
                    Image(systemName: "key.fill")
                        .foregroundColor(.yellow)
                        .font(.system(size: 10))
                }
                Text(property.name)
                    .font(.system(size: 12, design: .monospaced))
            }
            .frame(width: 150, alignment: .leading)
            
            // Type
            Text(property.type)
                .font(.system(size: 12, design: .monospaced))
                .foregroundColor(colorForType(property.type))
                .frame(width: 150, alignment: .leading)
            
            // Attributes
            HStack(spacing: 8) {
                if property.isOptional {
                    AttributeBadge(text: "optional", color: .gray)
                }
                if property.isIndexed {
                    AttributeBadge(text: "indexed", color: .blue)
                }
                if let linked = property.objectClassName {
                    AttributeBadge(text: "→ \(linked)", color: .purple)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
    }
    
    private func colorForType(_ type: String) -> Color {
        if type.contains("String") { return .green }
        if type.contains("Int") || type.contains("Double") || type.contains("Float") { return .cyan }
        if type.contains("Bool") { return .purple }
        if type.contains("Date") { return .orange }
        if type.contains("ObjectId") { return .yellow }
        if type.contains("Link") || type.contains("List") { return .blue }
        return .primary
    }
}

struct AttributeBadge: View {
    let text: String
    let color: Color
    
    var body: some View {
        Text(text)
            .font(.system(size: 10))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.2))
            .foregroundColor(color)
            .cornerRadius(4)
    }
}

/// Popover for export options
struct ExportOptionsPopover: View {
    let onExport: (ExportManager.ExportOptions) -> Void
    let onCancel: () -> Void
    
    @State private var prettyPrint = true
    @State private var sortKeys = true
    @State private var includeMetadata = true
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export Options")
                .font(.headline)
            
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Pretty print (formatted)", isOn: $prettyPrint)
                Toggle("Sort keys alphabetically", isOn: $sortKeys)
                Toggle("Include metadata", isOn: $includeMetadata)
            }
            .font(.system(size: 12))
            
            Divider()
            
            HStack {
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.bordered)
                
                Spacer()
                
                Button("Export") {
                    let options = ExportManager.ExportOptions(
                        prettyPrint: prettyPrint,
                        sortKeys: sortKeys,
                        includeMetadata: includeMetadata
                    )
                    onExport(options)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .frame(width: 250)
    }
}

#Preview("Document Detail") {
    let sampleDoc: [String: Any] = [
        "_id": ["_type": "ObjectId", "value": "6923313b1d170884d7661596"],
        "name": "dark-blue",
        "title": "Darkblue",
        "schemaVersion": "1.0",
        "version": "1.0",
        "image": "",
        "bundle": [
            "images": [],
            "fonts": [],
            "file": "dark-blue.zip"
        ],
        "createdAt": ["_type": "Date", "iso": "2025-11-23T16:07:23.839+00:00", "timestamp": 1732378043.839],
        "updatedAt": ["_type": "Date", "iso": "2025-11-23T16:07:23.839+00:00", "timestamp": 1732378043.839],
        "__v": 0
    ]
    
    return DocumentDetailView(document: sampleDoc, schema: nil)
        .frame(width: 600, height: 500)
}

#Preview("Schema Detail") {
    let schema = SchemaInfo(
        name: "User",
        primaryKey: "_id",
        properties: [
            PropertyInfo(name: "_id", type: "ObjectId", isPrimaryKey: true),
            PropertyInfo(name: "name", type: "String"),
            PropertyInfo(name: "email", type: "String", isIndexed: true),
            PropertyInfo(name: "age", type: "Int", isOptional: true),
            PropertyInfo(name: "isActive", type: "Bool"),
            PropertyInfo(name: "profile", type: "Link<Profile>", objectClassName: "Profile")
        ]
    )
    
    return SchemaDetailView(schema: schema)
        .frame(width: 500, height: 400)
}

import SwiftUI

/// Displays the list of documents for the selected schema
struct DocumentListView: View {
    @ObservedObject var appState: AppState
    
    @State private var filterText = ""
    @State private var sortText = ""
    @State private var ascending: Bool = false
    @State private var showFilterError = false
    @State private var filterErrorMessage = ""
    @State private var showExportOptions = false
    @State private var isExporting = false
    @State private var exportProgress: ExportProgress?
    @State private var showCreateSheet = false
    @State private var showDeleteAllConfirmation = false
    
    var body: some View {
        VStack(spacing: 0) {
            // Query bar
            QueryBarView(
                filterText: $filterText,
                sortText: $sortText,
                ascending: $ascending,
                onApply: applyFilter,
                onClear: clearFilter,
                onApplySort: applySort,
                onClearSort: clearSort,
                schema: appState.detailedSchema
            )
            
            if showFilterError {
                HStack {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundColor(.orange)
                    Text(filterErrorMessage)
                        .font(.caption)
                        .foregroundColor(.orange)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 4)
                .background(Color.orange.opacity(0.1))
            }
            
            Divider()
            
            // Results header
            HStack {
                if let schema = appState.selectedSchema {
                    Text(schema.name)
                        .font(.headline)
                    
                    Text("•")
                        .foregroundColor(.secondary)
                    
                    Text("\(appState.totalDocumentCount) documents")
                        .foregroundColor(.secondary)
                    
                    if !appState.currentFilter.isEmpty {
                        Text("(filtered)")
                            .foregroundColor(.orange)
                            .font(.caption)
                    }
                }
                
                Spacer()

                // Create button
                Button(action: { showCreateSheet = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle")
                        Text("Create")
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(appState.detailedSchema == nil)

                // Delete All button
                Button(action: { showDeleteAllConfirmation = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "trash")
                        Text("Delete All")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(appState.documents.isEmpty)
                .foregroundColor(.red)

                // Export button
                Button(action: { showExportOptions = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                        Text("Export")
                    }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(appState.documents.isEmpty || isExporting)
                .popover(isPresented: $showExportOptions, arrowEdge: .bottom) {
                    CollectionExportPopover(
                        documentCount: appState.totalDocumentCount,
                        currentlyLoadedCount: appState.documents.count,
                        isFiltered: !appState.currentFilter.isEmpty,
                        onExportVisible: { options in
                            showExportOptions = false
                            exportVisibleDocuments(options: options)
                        },
                        onExportAll: { options in
                            showExportOptions = false
                            exportAllDocuments(options: options)
                        },
                        onCancel: { showExportOptions = false }
                    )
                }

                // Refresh button
                Button(action: {
                    Task { await appState.refresh() }
                }) {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.plain)
                .disabled(appState.isLoadingDocuments)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            
            // Export progress bar
            if let progress = exportProgress {
                VStack(spacing: 4) {
                    ProgressView(value: progress.fraction) {
                        Text(progress.message)
                            .font(.caption)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            }
            
            Divider()
            
            // Document list
            if appState.isLoadingDocuments && appState.documents.isEmpty {
                VStack {
                    Spacer()
                    ProgressView("Loading documents...")
                    Spacer()
                }
            } else if appState.documents.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    
                    Text("No documents found")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    
                    if !appState.currentFilter.isEmpty {
                        Text("Try adjusting your filter")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button("Clear Filter") {
                            clearFilter()
                        }
                        .buttonStyle(.link)
                    }
                    Spacer()
                }
            } else {
                List(appState.documents.indices, id: \.self, selection: Binding(
                    get: { 
                        if let selected = appState.selectedDocument {
                            return appState.documents.firstIndex { 
                                appState.getPrimaryKeyValue(from: $0) == appState.getPrimaryKeyValue(from: selected)
                            }
                        }
                        return nil
                    },
                    set: { index in
                        if let index = index {
                            appState.selectDocument(appState.documents[index])
                        }
                    }
                )) { index in
                    DocumentRowView(
                        document: appState.documents[index],
                        schema: appState.detailedSchema,
                        isSelected: appState.selectedDocument.map {
                            appState.getPrimaryKeyValue(from: $0) == appState.getPrimaryKeyValue(from: appState.documents[index])
                        } ?? false,
                        index: index
                    )
                    .tag(index)
                    .contextMenu {
                        Button(role: .destructive) {
                            deleteDocument(appState.documents[index])
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
                .listStyle(.inset)
                
                // Load more
                if appState.hasMoreDocuments {
                    HStack {
                        Spacer()
                        
                        if appState.isLoadingDocuments {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Button("Load More") {
                                Task { await appState.loadMoreDocuments() }
                            }
                            .buttonStyle(.link)
                        }
                        
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .sheet(isPresented: $showCreateSheet) {
            if let schema = appState.detailedSchema {
                CreateDocumentSheet(appState: appState, schema: schema)
            }
        }
        .alert("Delete All Documents", isPresented: $showDeleteAllConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Delete All", role: .destructive) {
                Task {
                    await appState.dropCollection()
                }
            }
        } message: {
            Text("Are you sure you want to delete all documents in this collection? This action cannot be undone.")
        }
    }

    private func applyFilter() {
        showFilterError = false
        Task {
            await appState.applyFilter(filterText)
            
            if let error = appState.errorMessage, error.contains("predicate") || error.contains("filter") {
                showFilterError = true
                filterErrorMessage = "Invalid filter syntax"
            }
        }
    }
    
    private func applySort() {
       showFilterError = false
        Task {
            await appState.applySort(keyPath: sortText, ascending: ascending)
            
            if let error = appState.errorMessage, error.contains("predicate") || error.contains("sort") {
                showFilterError = true
                filterErrorMessage = "Invalid sort key path"
            }
        }
    }
    
    private func clearSort() {
        sortText = ""
        showFilterError = false
        Task {
            await appState.applySort(keyPath: "id", ascending: false)
        }
    }
    
    private func clearFilter() {
        filterText = ""
        showFilterError = false
        Task {
            await appState.applyFilter("")
        }
    }
    
    private func exportVisibleDocuments(options: ExportManager.ExportOptions) {
        guard let schema = appState.selectedSchema else { return }
        
        isExporting = true
        
        Task {
            _ = await ExportManager.shared.exportDocuments(
                appState.documents,
                typeName: schema.name,
                filter: appState.currentFilter.isEmpty ? nil : appState.currentFilter,
                options: options
            )
            
            isExporting = false
            exportProgress = nil
        }
    }
    
    private func exportAllDocuments(options: ExportManager.ExportOptions) {
        guard let schema = appState.selectedSchema,
              let connection = appState.connection else { return }

        isExporting = true

        Task {
            _ = await ExportManager.shared.exportAllDocuments(
                connection: connection,
                typeName: schema.name,
                filter: appState.currentFilter.isEmpty ? nil : appState.currentFilter,
                options: options,
                progressHandler: { progress in
                    Task { @MainActor in
                        self.exportProgress = progress
                    }
                }
            )

            isExporting = false
            exportProgress = nil
        }
    }

    private func deleteDocument(_ document: [String: Any]) {
        Task {
            await appState.deleteDocument(document)
        }
    }
}

/// Popover for collection export options
struct CollectionExportPopover: View {
    let documentCount: Int
    let currentlyLoadedCount: Int
    let isFiltered: Bool
    let onExportVisible: (ExportManager.ExportOptions) -> Void
    let onExportAll: (ExportManager.ExportOptions) -> Void
    let onCancel: () -> Void
    
    @State private var prettyPrint = true
    @State private var sortKeys = true
    @State private var includeMetadata = true
    
    private var options: ExportManager.ExportOptions {
        ExportManager.ExportOptions(
            prettyPrint: prettyPrint,
            sortKeys: sortKeys,
            includeMetadata: includeMetadata
        )
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Export Documents")
                .font(.headline)
            
            // Info
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Total documents:")
                    Spacer()
                    Text("\(documentCount)")
                        .foregroundColor(.secondary)
                }
                HStack {
                    Text("Currently loaded:")
                    Spacer()
                    Text("\(currentlyLoadedCount)")
                        .foregroundColor(.secondary)
                }
                if isFiltered {
                    HStack {
                        Image(systemName: "line.3.horizontal.decrease.circle.fill")
                            .foregroundColor(.orange)
                        Text("Filter applied")
                            .foregroundColor(.orange)
                    }
                    .font(.caption)
                }
            }
            .font(.system(size: 12))
            
            Divider()
            
            // Options
            Text("Options")
                .font(.subheadline)
                .foregroundColor(.secondary)
            
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Pretty print", isOn: $prettyPrint)
                Toggle("Sort keys", isOn: $sortKeys)
                Toggle("Include metadata", isOn: $includeMetadata)
            }
            .font(.system(size: 12))
            
            Divider()
            
            // Export buttons
            VStack(spacing: 8) {
                Button(action: { onExportVisible(options) }) {
                    HStack {
                        Image(systemName: "doc.text")
                        Text("Export Loaded (\(currentlyLoadedCount))")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("Export only the currently loaded documents")
                
                Button(action: { onExportAll(options) }) {
                    HStack {
                        Image(systemName: "doc.on.doc")
                        Text("Export All (\(documentCount))")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .help("Fetch and export all matching documents")
                
                Button("Cancel") {
                    onCancel()
                }
                .buttonStyle(.plain)
                .foregroundColor(.secondary)
            }
        }
        .padding()
        .frame(width: 280)
    }
}

/// A single document row in the list
struct DocumentRowView: View {
    let document: [String: Any]
    let schema: SchemaInfo?
    let isSelected: Bool
    let index: Int
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Primary key / ID
            HStack {
                if let id = getDocumentId() {
                    HStack(spacing: 4) {
                        Text("\(index).")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                        
                        Image(systemName: "key")
                            .font(.system(size: 10))
                            .foregroundColor(.yellow)
                        Text(id)
                            .font(.system(size: 12, weight: .medium, design: .monospaced))
                            .foregroundColor(.yellow)
                    }
                }
                
                Spacer()
                
                // Show created/updated date if available
                if let dateInfo = getDateInfo() {
                    Text(dateInfo)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }
            
            // Preview of document fields
            DocumentPreviewView(document: document, maxWidth: .infinity)
        }
        .padding(.vertical, 4)
    }
    
    private func getDocumentId() -> String? {
        if let objectId = document["id"] as? [String: Any],
           let value = objectId["value"] as? String {
            return value
        }
        
        if let id = document["_id"] as? String {
            return id
        }
        
        if let id = document["id"] as? String {
            return id
        }
        
        return nil
    }
    
    private func getDateInfo() -> String? {
        let dateKeys = ["updatedAt", "createdAt", "modifiedAt", "timestamp"]
        
        for key in dateKeys {
            if let dateDict = document[key] as? [String: Any],
               let iso = dateDict["iso"] as? String {
                return formatDateString(iso)
            }
        }
        
        return nil
    }
    
    private func formatDateString(_ isoString: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        
        if let date = formatter.date(from: isoString) {
            let displayFormatter = DateFormatter()
            displayFormatter.dateStyle = .short
            displayFormatter.timeStyle = .short
            return displayFormatter.string(from: date)
        }
        
        return isoString
    }
}

#Preview {
    let appState = AppState.shared
    
    return DocumentListView(appState: appState)
        .frame(width: 400, height: 500)
}

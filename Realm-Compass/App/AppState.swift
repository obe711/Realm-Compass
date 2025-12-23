import Foundation
import SwiftUI
import Combine

/// Global application state
@MainActor
public final class AppState: ObservableObject {
    
    // MARK: - Singleton
    
    public static let shared = AppState()
    
    // MARK: - Published Properties
    
    /// Bonjour browser for discovering devices
    @Published public var browser = BonjourBrowser()
    
    /// Currently selected device
    @Published public var selectedDevice: DiscoveredDevice?
    
    /// Active connection to selected device
    @Published public var connection: DeviceConnection? {
        didSet {
            // Cancel previous observation
            connectionCancellable?.cancel()

            // Observe changes in the connection object and forward them asynchronously
            connectionCancellable = connection?.objectWillChange
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.objectWillChange.send()
                }
        }
    }

    private var connectionCancellable: AnyCancellable?

    /// Currently selected schema/type
    @Published public var selectedSchema: SchemaInfo?
    
    /// Detailed schema with properties
    @Published public var detailedSchema: SchemaInfo?
    
    /// Currently loaded documents
    @Published public var documents: [[String: Any]] = []
    
    /// Currently selected document
    @Published public var selectedDocument: [String: Any]?
    
    /// Total document count for current query
    @Published public var totalDocumentCount: Int = 0
    
    /// Whether there are more documents to load
    @Published public var hasMoreDocuments: Bool = false
    
    /// Current query filter
    @Published public var currentFilter: String = ""
    
    /// Current sort key path
    @Published public var currentSortKeyPath: String = ""
    
    /// Sort ascending
    @Published public var sortAscending: Bool = true
    
    /// Current page/skip offset
    @Published public var currentSkip: Int = 0
    
    /// Page size
    public let pageSize: Int = 50
    
    /// Loading states
    @Published public var isLoadingSchemas: Bool = false
    @Published public var isLoadingDocuments: Bool = false
    @Published public var isLoadingDocument: Bool = false
    
    /// Error message
    @Published public var errorMessage: String?

    // MARK: - Editing State

    /// Document currently being edited (nil = not in edit mode)
    @Published public var editingDocument: [String: Any]?

    /// Pending changes keyed by field name
    @Published public var pendingChanges: [String: Any] = [:]

    /// Validation errors keyed by field name
    @Published public var validationErrors: [String: String] = [:]

    /// Whether we're currently saving
    @Published public var isSaving: Bool = false

    // MARK: - Initialization
    
    private init() {
        // Start browsing on launch
        browser.startBrowsing()
    }
    
    // MARK: - Device Connection
    
    /// Connect to a device
    public func connectToDevice(_ device: DiscoveredDevice) {
        // Disconnect from current device if any
        connection?.disconnect()
        
        // Update all properties in a Task to avoid publishing changes during view updates
        Task { @MainActor in
            connection = nil
            selectedDevice = device
            selectedSchema = nil
            detailedSchema = nil
            documents = []
            selectedDocument = nil
            currentFilter = ""
            currentSortKeyPath = ""
            currentSkip = 0
            
            // Create and connect to new device
            connection = DeviceConnection(device: device)
            connection?.connect()
        }
    }
    
    /// Disconnect from current device
    public func disconnectFromDevice() {
        connection?.disconnect()
        
        // Batch all property updates to prevent publishing changes from within view updates
        Task { @MainActor in
            connection = nil
            selectedDevice = nil
            selectedSchema = nil
            detailedSchema = nil
            documents = []
            selectedDocument = nil
            currentFilter = ""
            currentSortKeyPath = ""
            currentSkip = 0
        }
    }
    
    // MARK: - Schema Operations
    
    /// Select a schema and load its documents
    public func selectSchema(_ schema: SchemaInfo) async {
        // Batch all property updates to prevent publishing changes from within view updates
        selectedSchema = schema
        selectedDocument = nil
        documents = []
        currentFilter = ""
        currentSortKeyPath = ""
        currentSkip = 0
        
        // Load detailed schema
        await loadDetailedSchema(schema.name)
        
        // Load documents
        await loadDocuments()
    }
    
    /// Load detailed schema with properties
    public func loadDetailedSchema(_ typeName: String) async {
        guard let connection = connection else { return }
        
        do {
            detailedSchema = try await connection.fetchSchema(for: typeName)
        } catch {
            errorMessage = "Failed to load schema: \(error.localizedDescription)"
        }
    }
    
    // MARK: - Document Operations
    
    /// Load documents for current schema
    public func loadDocuments() async {
        guard let connection = connection,
              let schema = selectedSchema else { return }
        
        isLoadingDocuments = true
        errorMessage = nil
        
        do {
            let response = try await connection.queryDocuments(
                typeName: schema.name,
                filter: currentFilter.isEmpty ? nil : currentFilter,
                sortKeyPath: currentSortKeyPath.isEmpty ? nil : currentSortKeyPath,
                ascending: sortAscending,
                limit: pageSize,
                skip: currentSkip
            )
            
            documents = response.documents
            totalDocumentCount = response.totalCount
            hasMoreDocuments = response.hasMore
        } catch {
            errorMessage = "Failed to load documents: \(error.localizedDescription)"
        }
        
        isLoadingDocuments = false
    }
    
    /// Load more documents (pagination)
    public func loadMoreDocuments() async {
        guard hasMoreDocuments else { return }
        
        currentSkip += pageSize
        
        guard let connection = connection,
              let schema = selectedSchema else { return }
        
        isLoadingDocuments = true
        
        do {
            let response = try await connection.queryDocuments(
                typeName: schema.name,
                filter: currentFilter.isEmpty ? nil : currentFilter,
                sortKeyPath: currentSortKeyPath.isEmpty ? nil : currentSortKeyPath,
                ascending: sortAscending,
                limit: pageSize,
                skip: currentSkip
            )
            
            documents.append(contentsOf: response.documents)
            hasMoreDocuments = response.hasMore
        } catch {
            errorMessage = "Failed to load more documents: \(error.localizedDescription)"
        }
        
        isLoadingDocuments = false
    }
    
    /// Apply filter and reload
    public func applyFilter(_ filter: String) async {
        currentFilter = filter
        currentSkip = 0
        await loadDocuments()
    }
    
    /// Apply sort and reload
    public func applySort(keyPath: String, ascending: Bool) async {
        currentSortKeyPath = keyPath
        sortAscending = ascending
        currentSkip = 0
        await loadDocuments()
    }
    
    /// Refresh current data
    public func refresh() async {
        currentSkip = 0
        await loadDocuments()
    }
    
    /// Select a document to view details
    public func selectDocument(_ document: [String: Any]) {
        selectedDocument = document
    }

    /// Create a new document
    public func createNewDocument(_ data: [String: Any]) async {
        guard let connection = connection,
              let schema = selectedSchema else {
            errorMessage = "No connection or schema selected"
            return
        }

        errorMessage = nil

        do {
            _ = try await connection.createDocument(typeName: schema.name, data: data)

            // Refresh the document list to show the new document
            await refresh()
        } catch {
            errorMessage = "Failed to create document: \(error.localizedDescription)"
        }
    }

    /// Delete a document
    public func deleteDocument(_ document: [String: Any]) async {
        guard let connection = connection,
              let schema = selectedSchema else {
            errorMessage = "No connection or schema selected"
            return
        }

        errorMessage = nil

        do {
            // Extract the primary key in its proper format
            let primaryKey = extractPrimaryKey(from: document)

            // Delete the document
            try await connection.deleteDocument(typeName: schema.name, primaryKey: primaryKey)

            // If this was the selected document, clear it
            if let selected = selectedDocument,
               getPrimaryKeyValue(from: selected) == getPrimaryKeyValue(from: document) {
                selectedDocument = nil
            }

            // Refresh the document list
            await refresh()
        } catch {
            errorMessage = "Failed to delete document: \(error.localizedDescription)"
        }
    }

    /// Drop collection (delete all documents)
    public func dropCollection() async {
        guard let connection = connection,
              let schema = selectedSchema else {
            errorMessage = "No connection or schema selected"
            return
        }

        errorMessage = nil

        do {
            // Drop the entire collection
            _ = try await connection.dropCollection(typeName: schema.name, primaryKey: "")

            // Clear selected document
            selectedDocument = nil

            // Refresh the document list
            await refresh()
        } catch {
            errorMessage = "Failed to drop collection: \(error.localizedDescription)"
        }
    }

    // MARK: - Document Editing

    /// Enter edit mode for a document
    public func startEditingDocument(_ document: [String: Any]) {
        editingDocument = document
        print("RESET pendingChanges")
        pendingChanges = [:]
        validationErrors = [:]
    }

    /// Cancel editing and discard changes
    public func cancelEditing() {
        editingDocument = nil
        print("RESET cancelEditing")
        pendingChanges = [:]
        validationErrors = [:]
    }

    /// Update a single field value (called during inline editing)
    public func updateField(_ fieldName: String, value: Any) {
        print("UPDATE cancelEditing: \(fieldName) -> \(value)")
        pendingChanges[fieldName] = value
        // Clear validation error when user edits
        validationErrors.removeValue(forKey: fieldName)
    }

    /// Validate pending changes against schema
    private func validateChanges() -> Bool {
        guard let schema = detailedSchema else { return true }

        validationErrors = [:]
        var isValid = true

        // Get all field values (original + pending changes)
        var allFields = editingDocument ?? [:]
        for (key, value) in pendingChanges {
            allFields[key] = value
        }

        // Check required fields
        for property in schema.properties {
            // Skip primary keys and system fields
            if property.isPrimaryKey || property.name.hasPrefix("_") {
                continue
            }

            // Check if required field is empty
            if !property.isOptional {
                let value = allFields[property.name]
                if value == nil || (value is String && (value as! String).isEmpty) {
                    validationErrors[property.name] = "This field is required"
                    isValid = false
                }
            }
        }

        return isValid
    }

    /// Save edited document
    public func saveEditedDocument() async {
       
        guard let editingDoc = editingDocument,
              let connection = connection,
              let schema = selectedSchema else {
            errorMessage = "Cannot save: missing document, connection, or schema"
            return
        }

        // Validate before saving
        guard validateChanges() else {
            errorMessage = "Please fix validation errors before saving"
            return
        }

        isSaving = true
        errorMessage = nil

        do {
            // Extract primary key
            let primaryKey = extractPrimaryKey(from: editingDoc)
            print("saveEditedDocument \(primaryKey) - \(pendingChanges)")
            // Create update data with only changed fields
            var updateData: [String: Any] = [:]
            for (key, value) in pendingChanges {
                updateData[key] = value
            }

            // If no changes, just exit edit mode
            if updateData.isEmpty {
                cancelEditing()
                isSaving = false
                return
            }

            // Send update request
            let updatedDoc = try await connection.updateDocument(
                typeName: schema.name,
                primaryKey: primaryKey,
                data: updateData
            )

            // Update selected document with returned data
            if let updated = updatedDoc {
                selectedDocument = updated
            }

            // Exit edit mode
            cancelEditing()

            // Refresh document list to reflect changes
            await refresh()

        } catch {
            errorMessage = "Failed to update document: \(error.localizedDescription)"
        }

        isSaving = false
    }

    // MARK: - Helpers

    /// Extract primary key in its original format for API calls
    private func extractPrimaryKey(from document: [String: Any]) -> Any {
        // Check for _id field first
        if let id = document["_id"] {
            // If it's a dictionary (ObjectId, Date, etc.), extract the value
            if let idDict = id as? [String: Any] {
                // For ObjectId type, return just the string value
                if let type = idDict["_type"] as? String, type == "ObjectId",
                   let value = idDict["value"] as? String {
                    return value
                }
                // For other special types, try to extract value field
                if let value = idDict["value"] {
                    return value
                }
                // If no value field, return the whole dictionary
                return idDict
            }
            // If it's already a simple type (String, Int, etc.), return as-is
            return id
        }

        // Try "id" field as fallback
        if let id = document["id"] {
            return id
        }

        // Fallback to UUID string
        return UUID().uuidString
    }

    /// Get primary key value from a document as a string (for UI display/comparison)
    public func getPrimaryKeyValue(from document: [String: Any]) -> String {
        if let objectId = document["_id"] as? [String: Any],
           let value = objectId["value"] as? String {
            return value
        }
        
        if let id = document["_id"] as? String {
            return id
        }
        
        if let id = document["id"] as? String {
            return id
        }
        
        if let id = document["_id"] as? Int {
            return String(id)
        }
        
        return UUID().uuidString
    }
}

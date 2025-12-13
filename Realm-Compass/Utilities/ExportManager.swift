import Foundation
import AppKit
import UniformTypeIdentifiers

/// Handles exporting data to JSON files
@MainActor
public final class ExportManager {
    
    // MARK: - Singleton
    
    public static let shared = ExportManager()
    
    private init() {}
    
    // MARK: - Export Options
    
    public struct ExportOptions {
        public var prettyPrint: Bool = true
        public var sortKeys: Bool = true
        public var includeMetadata: Bool = true
        
        public static let `default` = ExportOptions()
    }
    
    // MARK: - Single Document Export
    
    /// Export a single document to a JSON file
    public func exportDocument(
        _ document: [String: Any],
        suggestedName: String? = nil,
        options: ExportOptions = .default
    ) async -> Bool {
        let jsonData = formatJSON(document, options: options)
        
        guard let data = jsonData else {
            showError("Failed to format document as JSON")
            return false
        }
        
        let defaultName = suggestedName ?? "document"
        return await saveToFile(data: data, defaultName: defaultName)
    }
    
    // MARK: - Multiple Documents Export
    
    /// Export multiple documents to a JSON file (as array)
    public func exportDocuments(
        _ documents: [[String: Any]],
        typeName: String,
        filter: String? = nil,
        options: ExportOptions = .default
    ) async -> Bool {
        var exportData: [String: Any] = [:]
        
        if options.includeMetadata {
            exportData["_metadata"] = [
                "type": typeName,
                "count": documents.count,
                "filter": filter ?? NSNull(),
                "exportedAt": ISO8601DateFormatter().string(from: Date()),
                "exportedBy": "RealmCompass"
            ]
        }
        
        exportData["documents"] = documents
        
        let jsonData = formatJSON(exportData, options: options)
        
        guard let data = jsonData else {
            showError("Failed to format documents as JSON")
            return false
        }
        
        let defaultName = "\(typeName)_export"
        return await saveToFile(data: data, defaultName: defaultName)
    }
    
    // MARK: - Schema Export
    
    /// Export schema information to a JSON file
    public func exportSchema(
        _ schema: SchemaInfo,
        options: ExportOptions = .default
    ) async -> Bool {
        let schemaDict: [String: Any] = [
            "name": schema.name,
            "primaryKey": schema.primaryKey ?? NSNull(),
            "isEmbedded": schema.isEmbedded,
            "properties": schema.properties.map { prop -> [String: Any] in
                [
                    "name": prop.name,
                    "type": prop.type,
                    "isOptional": prop.isOptional,
                    "isPrimaryKey": prop.isPrimaryKey,
                    "isIndexed": prop.isIndexed,
                    "objectClassName": prop.objectClassName ?? NSNull()
                ]
            }
        ]
        
        var exportData: [String: Any] = schemaDict
        
        if options.includeMetadata {
            exportData["_metadata"] = [
                "exportedAt": ISO8601DateFormatter().string(from: Date()),
                "exportedBy": "RealmCompass"
            ]
        }
        
        let jsonData = formatJSON(exportData, options: options)
        
        guard let data = jsonData else {
            showError("Failed to format schema as JSON")
            return false
        }
        
        let defaultName = "\(schema.name)_schema"
        return await saveToFile(data: data, defaultName: defaultName)
    }
    
    // MARK: - Full Database Export
    
    /// Export all schemas to a JSON file
    public func exportAllSchemas(
        _ schemas: [SchemaInfo],
        realmInfo: RealmInfo?,
        options: ExportOptions = .default
    ) async -> Bool {
        var exportData: [String: Any] = [:]
        
        if options.includeMetadata {
            var metadata: [String: Any] = [
                "exportedAt": ISO8601DateFormatter().string(from: Date()),
                "exportedBy": "RealmCompass",
                "schemaCount": schemas.count
            ]
            
            if let info = realmInfo {
                metadata["realmPath"] = info.path
                metadata["schemaVersion"] = info.schemaVersion
                metadata["objectCount"] = info.objectCount
                metadata["isSyncEnabled"] = info.isSyncEnabled
            }
            
            exportData["_metadata"] = metadata
        }
        
        exportData["schemas"] = schemas.map { schema -> [String: Any] in
            [
                "name": schema.name,
                "primaryKey": schema.primaryKey ?? NSNull(),
                "isEmbedded": schema.isEmbedded,
                "properties": schema.properties.map { prop -> [String: Any] in
                    [
                        "name": prop.name,
                        "type": prop.type,
                        "isOptional": prop.isOptional,
                        "isPrimaryKey": prop.isPrimaryKey,
                        "isIndexed": prop.isIndexed,
                        "objectClassName": prop.objectClassName ?? NSNull()
                    ]
                }
            ]
        }
        
        let jsonData = formatJSON(exportData, options: options)
        
        guard let data = jsonData else {
            showError("Failed to format schemas as JSON")
            return false
        }
        
        return await saveToFile(data: data, defaultName: "realm_schema")
    }
    
    // MARK: - Private Methods
    
    private func formatJSON(_ object: Any, options: ExportOptions) -> Data? {
        var jsonOptions: JSONSerialization.WritingOptions = []
        
        if options.prettyPrint {
            jsonOptions.insert(.prettyPrinted)
        }
        
        if options.sortKeys {
            jsonOptions.insert(.sortedKeys)
        }
        
        // Use fragmentsAllowed for flexibility
        jsonOptions.insert(.fragmentsAllowed)
        
        return try? JSONSerialization.data(withJSONObject: object, options: jsonOptions)
    }
    
    private func saveToFile(data: Data, defaultName: String) async -> Bool {
        return await withCheckedContinuation { continuation in
            let savePanel = NSSavePanel()
            savePanel.allowedContentTypes = [UTType.json]
            savePanel.nameFieldStringValue = "\(defaultName).json"
            savePanel.title = "Export to JSON"
            savePanel.message = "Choose a location to save the JSON file"
            savePanel.canCreateDirectories = true
            
            savePanel.begin { response in
                if response == .OK, let url = savePanel.url {
                    do {
                        try data.write(to: url, options: .atomic)
                        self.showSuccess("Exported to \(url.lastPathComponent)")
                        continuation.resume(returning: true)
                    } catch {
                        self.showError("Failed to save file: \(error.localizedDescription)")
                        continuation.resume(returning: false)
                    }
                } else {
                    continuation.resume(returning: false)
                }
            }
        }
    }
    
    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Export Failed"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }
    
    private func showSuccess(_ message: String) {
        // Brief notification - could use NSUserNotification or just log
        print("[RealmCompass] \(message)")
    }
}

// MARK: - Export Progress (for large exports)

public struct ExportProgress {
    public var current: Int
    public var total: Int
    public var message: String
    
    public var fraction: Double {
        guard total > 0 else { return 0 }
        return Double(current) / Double(total)
    }
}

// MARK: - Batch Export

extension ExportManager {
    
    /// Export documents in batches (for large collections)
    public func exportAllDocuments(
        connection: DeviceConnection,
        typeName: String,
        filter: String? = nil,
        options: ExportOptions = .default,
        progressHandler: ((ExportProgress) -> Void)? = nil
    ) async -> Bool {
        var allDocuments: [[String: Any]] = []
        var skip = 0
        let batchSize = 100
        var hasMore = true
        var totalCount = 0
        
        // First, get total count
        do {
            let response = try await connection.queryDocuments(
                typeName: typeName,
                filter: filter,
                limit: 1,
                skip: 0
            )
            totalCount = response.totalCount
        } catch {
            showError("Failed to get document count: \(error.localizedDescription)")
            return false
        }
        
        progressHandler?(ExportProgress(current: 0, total: totalCount, message: "Starting export..."))
        
        // Fetch all documents in batches
        while hasMore {
            do {
                let response = try await connection.queryDocuments(
                    typeName: typeName,
                    filter: filter,
                    limit: batchSize,
                    skip: skip
                )
                
                allDocuments.append(contentsOf: response.documents)
                hasMore = response.hasMore
                skip += batchSize
                
                progressHandler?(ExportProgress(
                    current: allDocuments.count,
                    total: totalCount,
                    message: "Fetching documents... (\(allDocuments.count)/\(totalCount))"
                ))
                
            } catch {
                showError("Failed to fetch documents: \(error.localizedDescription)")
                return false
            }
        }
        
        progressHandler?(ExportProgress(
            current: totalCount,
            total: totalCount,
            message: "Writing file..."
        ))
        
        // Export to file
        return await exportDocuments(
            allDocuments,
            typeName: typeName,
            filter: filter,
            options: options
        )
    }
}

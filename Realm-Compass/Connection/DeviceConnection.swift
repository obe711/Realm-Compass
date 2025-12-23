import Foundation
import Network
import Combine

/// Connection state
public enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)
    
    public var isConnected: Bool {
        if case .connected = self { return true }
        return false
    }
}

/// Manages connection to a single iOS device running RealmInspector
@MainActor
public final class DeviceConnection: ObservableObject {
    
    // MARK: - Published Properties

    @Published public private(set) var state: ConnectionState = .disconnected {
        didSet {
            print("[RealmCompass] State changed to: \(state)")
        }
    }
    @Published public private(set) var realmInfo: RealmInfo? {
        didSet {
            print("[RealmCompass] RealmInfo updated: \(realmInfo != nil)")
        }
    }
    @Published public private(set) var schemas: [SchemaInfo] = [] {
        didSet {
            print("[RealmCompass] Schemas array updated! Count: \(schemas.count)")
            for schema in schemas {
                print("[RealmCompass]   - \(schema.name)")
            }
        }
    }
    
    // MARK: - Properties
    
    public let device: DiscoveredDevice
    
    private var connection: NWConnection?
    private let coder = MessageCoder()
    private var streamBuffer: MessageCoder.StreamBuffer
    
    /// Pending request completions keyed by request ID
    private var pendingRequests: [String: (Result<AnyCodable?, Error>) -> Void] = [:]
    
    /// Active subscriptions
    private var subscriptionHandlers: [String: (ChangeNotification) -> Void] = [:]
    
    // MARK: - Initialization
    
    public init(device: DiscoveredDevice) {
        self.device = device
        self.streamBuffer = coder.createStreamBuffer()
    }
    
    // MARK: - Connection Lifecycle
    
    /// Connect to the device
    public func connect() {
        guard state == .disconnected || state != .connected else {
            print("[RealmCompass] Already connecting/connected, ignoring")
            return
        }

        print("[RealmCompass] Initiating connection to \(device.name)...")
        state = .connecting

        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true

        connection = NWConnection(to: device.endpoint, using: parameters)

        connection?.stateUpdateHandler = { [weak self] newState in
            Task { @MainActor in
                print("[RealmCompass] Connection state changed: \(newState)")
                self?.handleConnectionState(newState)
            }
        }

        connection?.start(queue: .global(qos: .userInitiated))

        print("[RealmCompass] Connection started")
    }
    
    /// Disconnect from the device
    public func disconnect() {
        connection?.cancel()
        connection = nil
        state = .disconnected
        realmInfo = nil
        schemas = []
        pendingRequests.removeAll()
        subscriptionHandlers.removeAll()
        streamBuffer.clear()
        
        print("[RealmCompass] Disconnected from \(device.name)")
    }
    
    // MARK: - Requests
    
    /// Send a request and wait for response with timeout
    public func send(_ request: InspectorRequest, timeout: TimeInterval = 10.0) async throws -> AnyCodable? {
        guard case .connected = state else {
            throw ConnectionError.notConnected
        }

        print("[RealmCompass] Sending request: \(request.type) (id: \(request.id))")

        // Store the message encoding data
        let message = InspectorMessage.request(request)
        let data = try coder.encode(message)

        print("[RealmCompass] Encoded request size: \(data.count) bytes")

        // Log the JSON payload for debugging
        if let jsonString = String(data: data.dropFirst(4), encoding: .utf8) {
            print("[RealmCompass] Request JSON: \(jsonString)")
        }

        return try await withThrowingTaskGroup(of: AnyCodable?.self) { group in
            // Add the actual request task
            group.addTask { @MainActor in
                try await withCheckedThrowingContinuation { continuation in
                    self.pendingRequests[request.id] = { result in
                        print("[RealmCompass] Request \(request.type) (id: \(request.id)) completed")
                        continuation.resume(with: result)
                    }

                    self.connection?.send(content: data, completion: .contentProcessed { error in
                        if let error = error {
                            print("[RealmCompass] Send error for \(request.type): \(error)")
                            Task { @MainActor in
                                _ = self.pendingRequests.removeValue(forKey: request.id)
                                continuation.resume(throwing: error)
                            }
                        } else {
                            print("[RealmCompass] Request \(request.type) sent successfully, waiting for response...")
                        }
                    })
                }
            }

            // Add timeout task
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                print("[RealmCompass] Request \(request.type) timed out after \(timeout)s")
                throw ConnectionError.timeout
            }

            // Wait for the first task to complete
            defer { group.cancelAll() }

            if let result = try await group.next() {
                // Clean up pending request if timeout task won
                self.pendingRequests.removeValue(forKey: request.id)
                return result
            }

            throw ConnectionError.timeout
        }
    }
    
    /// Convenience method to send a request with type and params
    public func request(_ type: RequestType, params: [String: Any]? = nil) async throws -> AnyCodable? {
        let request = InspectorRequest(
            type: type,
            params: params?.mapValues { AnyCodable($0) }
        )
        return try await send(request)
    }
    
    // MARK: - High-Level API
    
    /// Fetch Realm information
    public func fetchRealmInfo() async throws {
        let response = try await request(.getRealmInfo)
        
        if let dict = response?.dictionary {
            realmInfo = RealmInfo(
                path: dict["path"] as? String ?? "",
                schemaVersion: dict["schemaVersion"] as? UInt64 ?? 0,
                objectCount: dict["objectCount"] as? Int ?? 0,
                fileSize: dict["fileSize"] as? Int64,
                isInMemory: dict["isInMemory"] as? Bool ?? false,
                isSyncEnabled: dict["isSyncEnabled"] as? Bool ?? false
            )
        }
    }
    
    /// Fetch all schemas
    public func fetchSchemas() async throws {
        let response = try await request(.listSchemas)

        print("[RealmCompass] fetchSchemas response type: \(type(of: response))")
        print("[RealmCompass] fetchSchemas response value: \(String(describing: response))")

        if let array = response?.array as? [[String: Any]] {
            print("[RealmCompass] Parsed schemas array with \(array.count) items")
            schemas = array.compactMap { dict -> SchemaInfo? in
                guard let name = dict["name"] as? String else {
                    print("[RealmCompass] Skipping schema without name: \(dict)")
                    return nil
                }
                print("[RealmCompass] Found schema: \(name)")
                return SchemaInfo(
                    name: name,
                    primaryKey: dict["primaryKey"] as? String,
                    properties: [],
                    isEmbedded: dict["isEmbedded"] as? Bool ?? false
                )
            }
            print("[RealmCompass] Set schemas count to: \(schemas.count)")
        } else {
            print("[RealmCompass] Failed to parse response as array")
            print("[RealmCompass] response?.array = \(String(describing: response?.array))")
        }
    }
    
    /// Fetch detailed schema for a type
    public func fetchSchema(for typeName: String) async throws -> SchemaInfo? {
        let response = try await request(.getSchema, params: ["typeName": typeName])
        
        guard let dict = response?.dictionary else { return nil }
        
        let properties: [PropertyInfo]
        if let propArray = dict["properties"] as? [[String: Any]] {
            properties = propArray.compactMap { propDict -> PropertyInfo? in
                guard let name = propDict["name"] as? String,
                      let type = propDict["type"] as? String else { return nil }
                return PropertyInfo(
                    name: name,
                    type: type,
                    isOptional: propDict["isOptional"] as? Bool ?? false,
                    isPrimaryKey: propDict["isPrimaryKey"] as? Bool ?? false,
                    isIndexed: propDict["isIndexed"] as? Bool ?? false,
                    objectClassName: propDict["objectClassName"] as? String
                )
            }
        } else {
            properties = []
        }
        
        return SchemaInfo(
            name: dict["name"] as? String ?? typeName,
            primaryKey: dict["primaryKey"] as? String,
            properties: properties,
            isEmbedded: dict["isEmbedded"] as? Bool ?? false
        )
    }
    
    /// Query documents
    public func queryDocuments(
        typeName: String,
        filter: String? = nil,
        sortKeyPath: String? = nil,
        ascending: Bool = true,
        limit: Int = 50,
        skip: Int = 0
    ) async throws -> QueryResponse {
        var params: [String: Any] = [
            "typeName": typeName,
            "limit": limit,
            "skip": skip,
            "ascending": ascending
        ]
        
        if let filter = filter, !filter.isEmpty {
            params["filter"] = filter
        }
        
        if let sortKeyPath = sortKeyPath, !sortKeyPath.isEmpty {
            params["sortKeyPath"] = sortKeyPath
        }
        
        let response = try await request(.queryDocuments, params: params)
        
        guard let dict = response?.dictionary else {
            return QueryResponse(documents: [], totalCount: 0, hasMore: false)
        }
        
        let documents = (dict["documents"] as? [[String: Any]]) ?? []
        let totalCount = dict["totalCount"] as? Int ?? 0
        let hasMore = dict["hasMore"] as? Bool ?? false

        // Debug: Log first document to see embedded object serialization
        if let firstDoc = documents.first {
            print("[RealmCompass] DEBUG: First document structure:")
            if let jsonData = try? JSONSerialization.data(withJSONObject: firstDoc, options: .prettyPrinted),
               let jsonString = String(data: jsonData, encoding: .utf8) {
                print(jsonString)
            }
        }

        return QueryResponse(documents: documents, totalCount: totalCount, hasMore: hasMore)
    }
    
    /// Get a single document
    public func getDocument(typeName: String, primaryKey: Any) async throws -> [String: Any]? {
        let response = try await request(.getDocument, params: [
            "typeName": typeName,
            "primaryKey": primaryKey
        ])

        return response?.dictionary
    }

    /// Create a new document
    public func createDocument(typeName: String, data: [String: Any]) async throws -> [String: Any]? {
        let response = try await request(.createDocument, params: [
            "typeName": typeName,
            "data": data
        ])

        return response?.dictionary
    }

    /// Delete a document
    public func deleteDocument(typeName: String, primaryKey: Any) async throws {
        _ = try await request(.deleteDocument, params: [
            "typeName": typeName,
            "primaryKey": primaryKey
        ])
    }
    
    /// Delete a collection
    public func dropCollection(typeName: String, primaryKey: Any) async throws -> [String: Any]? {
        let response = try await request(.deleteAllInCollection, params: [
            "typeName": typeName
        ])
        
        return response?.dictionary
    }
    
    /// Delete database
    public func dropDatabase(typeName: String, primaryKey: Any) async throws -> [String: Any]? {
        let response = try await request(.deleteAllInDatabase, params: [:])
        
        return response?.dictionary
    }
    
    
    /// Update an existing document
    public func updateDocument(typeName: String, primaryKey: Any, data: [String: Any]) async throws -> [String: Any]? {
        let response = try await request(.updateDocument, params: [
            "typeName": typeName,
            "primaryKey": primaryKey,
            "data": data
        ])

        return response?.dictionary
    }

    // MARK: - Subscriptions
    
    /// Subscribe to changes for a type
    public func subscribe(to typeName: String, filter: String? = nil, handler: @escaping (ChangeNotification) -> Void) async throws -> String {
        var params: [String: Any] = ["typeName": typeName]
        if let filter = filter {
            params["filter"] = filter
        }
        
        let response = try await request(.subscribe, params: params)
        
        guard let subscriptionId = response?["subscriptionId"]?.value as? String else {
            throw ConnectionError.invalidResponse
        }
        
        subscriptionHandlers[subscriptionId] = handler
        return subscriptionId
    }
    
    /// Unsubscribe from changes
    public func unsubscribe(subscriptionId: String) async throws {
        _ = try await request(.unsubscribe, params: ["subscriptionId": subscriptionId])
        subscriptionHandlers.removeValue(forKey: subscriptionId)
    }
    
    // MARK: - Private Methods
    
    private func handleConnectionState(_ state: NWConnection.State) {
        switch state {
        case .ready:
            self.state = .connected
            print("[RealmCompass] Connected to \(device.name)")
            startReceiving()

            // Fetch initial data
            Task {
                do {
                    print("[RealmCompass] Fetching realm info...")
                    try await fetchRealmInfo()
                    print("[RealmCompass] Realm info fetched successfully")

                    print("[RealmCompass] Fetching schemas...")
                    try await fetchSchemas()
                    print("[RealmCompass] Schemas fetched: \(schemas.count) schemas")
                    print("[RealmCompass] Connection state after fetch: \(self.state)")
                    print("[RealmCompass] Is connected: \(self.state.isConnected)")
                } catch {
                    print("[RealmCompass] Initial fetch failed: \(error)")
                    self.state = .failed("Failed to fetch data: \(error.localizedDescription)")
                }
            }

        case .failed(let error):
            self.state = .failed(error.localizedDescription)
            print("[RealmCompass] Connection failed: \(error)")

        case .cancelled:
            self.state = .disconnected

        case .waiting(let error):
            print("[RealmCompass] Waiting: \(error)")

        default:
            break
        }
    }
    
    private func startReceiving() {
        print("[RealmCompass] Starting receive loop...")
        receiveNextMessage()
    }
    
    private func receiveNextMessage() {
        guard connection != nil else { return }

        connection?.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] content, _, isComplete, error in
            Task { @MainActor in
                guard let self = self else { return }

                if let error = error {
                    print("[RealmCompass] Receive error: \(error)")
                    return
                }

                if let data = content {
                    print("[RealmCompass] Received \(data.count) bytes")
                    self.handleReceivedData(data)
                }

                if isComplete {
                    print("[RealmCompass] Connection completed")
                    self.disconnect()
                } else {
                    self.receiveNextMessage()
                }
            }
        }
    }
    
    private func handleReceivedData(_ data: Data) {
        streamBuffer.append(data)

        print("[RealmCompass] Stream buffer now has \(streamBuffer.count) bytes")

        do {
            let messages = try streamBuffer.extractMessages()

            print("[RealmCompass] Extracted \(messages.count) message(s)")

            for message in messages {
                switch message {
                case .response(let response):
                    print("[RealmCompass] Received response: id=\(response.id), success=\(response.success)")
                    if !response.success {
                        print("[RealmCompass] Response error: \(response.error ?? "unknown")")
                    }
                    handleResponse(response)

                case .notification(let notification):
                    print("[RealmCompass] Received notification for subscription: \(notification.subscriptionId)")
                    handleNotification(notification)

                case .request:
                    // Desktop shouldn't receive requests
                    print("[RealmCompass] Unexpected request from device")
                }
            }
        } catch {
            print("[RealmCompass] Failed to decode messages: \(error)")
            if let dataString = String(data: data, encoding: .utf8) {
                print("[RealmCompass] Raw data (if text): \(dataString.prefix(200))")
            }
        }
    }
    
    private func handleResponse(_ response: InspectorResponse) {
        if let completion = pendingRequests.removeValue(forKey: response.id) {
            if response.success {
                completion(.success(response.data))
            } else {
                completion(.failure(ConnectionError.requestFailed(response.error ?? "Unknown error")))
            }
        }
    }
    
    private func handleNotification(_ notification: ChangeNotification) {
        if let handler = subscriptionHandlers[notification.subscriptionId] {
            handler(notification)
        }
    }
}

// MARK: - Response Types

public struct QueryResponse {
    public let documents: [[String: Any]]
    public let totalCount: Int
    public let hasMore: Bool
}

// MARK: - Errors

public enum ConnectionError: Error, LocalizedError {
    case notConnected
    case requestFailed(String)
    case invalidResponse
    case timeout
    
    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "Not connected to device"
        case .requestFailed(let message):
            return "Request failed: \(message)"
        case .invalidResponse:
            return "Invalid response from device"
        case .timeout:
            return "Request timed out"
        }
    }
}

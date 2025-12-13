import SwiftUI

/// Editable document tree view with inline field editing
public struct EditableDocumentTreeView: View {
    @ObservedObject var appState: AppState
    let document: [String: Any]
    let schema: SchemaInfo?

    @State private var expandedNodes: Set<String> = []

    public init(appState: AppState, document: [String: Any], schema: SchemaInfo?) {
        self.appState = appState
        self.document = document
        self.schema = schema
    }
    
//    struct WindowAccessor: NSViewRepresentable {
//        func makeNSView(context: Context) -> NSView {
//            let view = NSView()
//            DispatchQueue.main.async {
//                view.window?.makeKeyAndOrderFront(nil)
//                NSApp.activate(ignoringOtherApps: true)
//            }
//            return view
//        }
//        
//        func updateNSView(_ nsView: NSView, context: Context) {}
//    }


    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let nodes = DocumentNode.fromDocument(document)
                ForEach(nodes) { node in
                    EditableNodeRowView(
                        appState: appState,
                        node: node,
                        schema: schema,
                        expandedNodes: $expandedNodes
                    )
                }
            }
            .padding()
//            .onAppear {
//                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
//                       if let window = NSApp.windows.first(where: { $0.isVisible && $0.isSheet }) {
//                           window.makeKey()
//                       }
//                       NSApp.activate(ignoringOtherApps: true)
//                   }
////                DispatchQueue.main.async {
////                    NSApp.activate(ignoringOtherApps: true)
////                    NSApp.keyWindow?.makeKey()
////                }
//            }
        }
        .background(Color(nsColor: .init(red: 0.1, green: 0.1, blue: 0.12, alpha: 1.0)))
    }
}

/// Editable node row with inline editing
struct EditableNodeRowView: View {
    @ObservedObject var appState: AppState
    let node: DocumentNode
    let schema: SchemaInfo?
    @Binding var expandedNodes: Set<String>

    private var isExpanded: Bool {
        expandedNodes.contains(node.id)
    }

    private var isEditing: Bool {
        appState.editingDocument != nil
    }

    private var fieldInfo: PropertyInfo? {
        schema?.properties.first { $0.name == node.key }
    }

    private var isEditable: Bool {
        guard isEditing, let fieldInfo = fieldInfo else { return false }

        // Primary keys are not editable
        if fieldInfo.isPrimaryKey { return false }

        // System fields starting with _ are not editable
        if node.key.hasPrefix("_") { return false }

        // Only simple types are editable (not objects/arrays/links)
        switch node.value {
        case .bool, .int, .double, .string, .date:
            return true
        default:
            return false
        }
    }

    private var hasValidationError: Bool {
        appState.validationErrors[node.key] != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main row
            HStack(alignment: .top, spacing: 4) {
                // Expand/collapse button
                if node.value.isExpandable {
                    Button(action: toggleExpanded) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.gray)
                            .frame(width: 16, height: 16)
                    }
                    .buttonStyle(.plain)
                } else {
                    Spacer().frame(width: 16)
                }

                // Key name
                HStack(spacing: 4) {
                    Text(node.key)
                        .foregroundColor(.white)
                        .fontWeight(.medium)

                    // Show badges
                    if fieldInfo?.isPrimaryKey == true {
                        Image(systemName: "key.fill")
                            .font(.system(size: 8))
                            .foregroundColor(.yellow)
                    }

                    if fieldInfo?.isOptional == false {
                        Text("*")
                            .foregroundColor(.red)
                            .font(.system(size: 12, weight: .bold))
                    }
                }

                Text(":")
                    .foregroundColor(.gray)

                // Value (editable or display)
                if isEditable {
                    EditableValueView(
                        appState: appState,
                        node: node,
                        fieldInfo: fieldInfo
                    )
                } else {
                    ValueView(node: node, isExpanded: isExpanded)
                }

                Spacer()
            }
            .font(.system(.body, design: .monospaced))
            .padding(.leading, CGFloat(node.depth) * 20)
            .padding(.vertical, 3)
            .background(hasValidationError ? Color.red.opacity(0.1) : Color.clear)
            .contentShape(Rectangle())
            .onTapGesture {
                if node.value.isExpandable {
                    toggleExpanded()
                }
            }

            // Validation error message
            if hasValidationError, let error = appState.validationErrors[node.key] {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.red)
                    Text(error)
                        .font(.system(size: 10))
                        .foregroundColor(.red)
                }
                .padding(.leading, CGFloat(node.depth) * 20 + 20)
                .padding(.bottom, 2)
            }

            // Child nodes when expanded
            if isExpanded {
                ForEach(node.childNodes()) { childNode in
                    EditableNodeRowView(
                        appState: appState,
                        node: childNode,
                        schema: schema,
                        expandedNodes: $expandedNodes
                    )
                }
            }
        }
    }

    private func toggleExpanded() {
        withAnimation(.easeInOut(duration: 0.15)) {
            if isExpanded {
                expandedNodes.remove(node.id)
            } else {
                expandedNodes.insert(node.id)
            }
        }
    }
}

/// Editable value input based on type
struct EditableValueView: View {
    @ObservedObject var appState: AppState
    let node: DocumentNode
    let fieldInfo: PropertyInfo?

    @State private var textValue: String = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 4) {
            // Type-specific editor
            switch node.value {
            case .bool(let value):
                Toggle("", isOn: Binding(
                    get: {
                        appState.pendingChanges[node.key] as? Bool ?? value
                    },
                    set: { newValue in
                        appState.updateField(node.key, value: newValue)
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)

            case .int(let value):
                TextField("", text: $textValue)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.cyan)
                    .focused($isFocused)
                    .onAppear {
                        
                        textValue = String(appState.pendingChanges[node.key] as? Int ?? value)
                    }
                    .onSubmit {
                        if let intValue = Int(textValue) {
                            appState.updateField(node.key, value: intValue)
                        }
                    }
                    .onChange(of: isFocused) { _, focused in
                        
                        print("onChange: int \(focused) - \(textValue)")
                        if !focused {
                            // Save on blur
                            if let intValue = Int(textValue) {
                                appState.updateField(node.key, value: intValue)
                            }
                        }
                    }
                    .frame(minWidth: 100)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)

            case .double(let value):
                TextField("", text: $textValue)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.cyan)
                    .focused($isFocused)
                    .onAppear {
                        textValue = String(appState.pendingChanges[node.key] as? Double ?? value)
                    }
                    .onSubmit {
                        if let doubleValue = Double(textValue) {
                            appState.updateField(node.key, value: doubleValue)
                        }
                    }
                    .onChange(of: isFocused) { _, focused in
                        print("onChange: double \(focused) - \(textValue)")
                        if !focused {
                            // Save on blur
                            if let doubleValue = Double(textValue) {
                                appState.updateField(node.key, value: doubleValue)
                            }
                        }
                    }
                    .frame(minWidth: 100)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)

            case .string(let value):
                TextField("", text: $textValue, axis: .horizontal)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.green)
                    .focused($isFocused)
                    .onAppear {
                        textValue = appState.pendingChanges[node.key] as? String ?? value
                        print("textValue \(textValue)")
                    }
                    .onSubmit {
                        appState.updateField(node.key, value: textValue)
                    }
                    .onChange(of: isFocused) { _, focused in
                        print("onChange: string \(focused) - \(textValue)")
                        if !focused {
                            // Save on blur
                            appState.updateField(node.key, value: textValue)
                        }
                    }
                    .frame(minWidth: 200)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)

            case .date(let iso, _):
                // Date editing - show ISO string editor
                TextField("", text: $textValue)
                    .textFieldStyle(.plain)
                    .font(.system(.body, design: .monospaced))
                    .foregroundColor(.orange)
                    .focused($isFocused)
                    .onAppear {
                        if let dateDict = appState.pendingChanges[node.key] as? [String: Any],
                           let updatedIso = dateDict["iso"] as? String {
                            textValue = updatedIso
                        } else {
                            textValue = iso
                        }
                    }
                    .onSubmit {
                        // Parse ISO date and create date object
                        let formatter = ISO8601DateFormatter()
                        if let date = formatter.date(from: textValue) {
                            appState.updateField(node.key, value: [
                                "_type": "Date",
                                "iso": textValue,
                                "timestamp": date.timeIntervalSince1970
                            ])
                        }
                    }
                    .onChange(of: isFocused) { _, focused in
                        if !focused {
                            // Save on blur
                            let formatter = ISO8601DateFormatter()
                            if let date = formatter.date(from: textValue) {
                                appState.updateField(node.key, value: [
                                    "_type": "Date",
                                    "iso": textValue,
                                    "timestamp": date.timeIntervalSince1970
                                ])
                            }
                        }
                    }
                    .frame(minWidth: 200)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(4)

            default:
                ValueView(node: node, isExpanded: false)
            }
        }
    }
}

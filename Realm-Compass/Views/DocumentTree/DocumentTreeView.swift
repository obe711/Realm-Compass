import SwiftUI

/// Displays a document in a collapsible tree format like MongoDB Compass
public struct DocumentTreeView: View {
    let document: [String: Any]
    
    @State private var expandedNodes: Set<String> = []
    
    public init(document: [String: Any]) {
        self.document = document
    }
    
    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                let nodes = DocumentNode.fromDocument(document)
                ForEach(nodes) { node in
                    
                    if node.key != "_type" {
                        NodeRowView(
                            node: node,
                            expandedNodes: $expandedNodes
                        )
                    }
                   
                }
            }
            .padding()
        }
        .background(Color(nsColor: .init(red: 0.1, green: 0.1, blue: 0.12, alpha: 1.0)))
    }
}

/// A single row in the document tree
struct NodeRowView: View {
    let node: DocumentNode
    @Binding var expandedNodes: Set<String>
    
    private var isExpanded: Bool {
        expandedNodes.contains(node.id)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Main row
            HStack(alignment: .top, spacing: 4) {
                // Expand/collapse button for expandable types
                if node.value.isExpandable {
                    Button(action: toggleExpanded) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.gray)
                            .frame(width: 16, height: 16)
                    }
                    .buttonStyle(.plain)
                } else {
                    Spacer()
                        .frame(width: 16)
                }
                
                // Key name
                Text(node.key)
                    .foregroundColor(.white)
                    .fontWeight(.medium)
                
                Text(":")
                    .foregroundColor(.gray)
                
                // Value
                ValueView(node: node, isExpanded: isExpanded)
            }
            .font(.system(.body, design: .monospaced))
            .padding(.leading, CGFloat(node.depth) * 20)
            .padding(.vertical, 3)
            .contentShape(Rectangle())
            .onTapGesture {
                if node.value.isExpandable {
                    toggleExpanded()
                }
            }
            
            // Child nodes when expanded
            if isExpanded {
                ForEach(node.childNodes()) { childNode in
                    NodeRowView(
                        node: childNode,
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

/// Displays the value portion of a node
struct ValueView: View {
    let node: DocumentNode
    let isExpanded: Bool
    
    var body: some View {
        switch node.value {
        case .null:
            Text("null")
                .foregroundColor(.gray)
                .italic()
            
        case .bool(let value):
            Text(value ? "true" : "false")
                .foregroundColor(.purple)
            
        case .int(let value):
            Text(String(value))
                .foregroundColor(.cyan)
            
        case .double(let value):
            Text(String(format: "%.6g", value))
                .foregroundColor(.cyan)
            
        case .string(let value):
            Text("\"\(value)\"")
                .foregroundColor(.green)
                .lineLimit(isExpanded ? nil : 1)
            
        case .objectId(let value):
            HStack(spacing: 2) {
                Text("ObjectId(")
                    .foregroundColor(.gray)
                Text("'\(value)'")
                    .foregroundColor(.yellow)
                Text(")")
                    .foregroundColor(.gray)
            }
            
        case .date(let iso, _):
            HStack(spacing: 0) {
                Text(iso)
                    .foregroundColor(.orange)
            }
            
        case .data(let length, _):
            HStack(spacing: 2) {
                Text("Binary(")
                    .foregroundColor(.gray)
                Text("\(length)")
                    .foregroundColor(.pink)
                Text(" bytes)")
                    .foregroundColor(.gray)
            }
            
        case .object(let dict):
            if isExpanded {
                Text("Object")
                    .foregroundColor(.gray)
            } else {
                HStack(spacing: 2) {
                    Text("{")
                        .foregroundColor(.gray)
                    Text("\(dict.count) fields")
                        .foregroundColor(.gray)
                        .italic()
                    Text("}")
                        .foregroundColor(.gray)
                }
            }
            
        case .array(let array):
            if isExpanded {
                HStack(spacing: 2) {
                    Text("Array")
                        .foregroundColor(.gray)
                    Text("(\(array.count))")
                        .foregroundColor(.gray)
                }
            } else {
                HStack(spacing: 2) {
                    Text("[")
                        .foregroundColor(.gray)
                    Text("\(array.count) items")
                        .foregroundColor(.gray)
                        .italic()
                    Text("]")
                        .foregroundColor(.gray)
                }
            }
            
        case .reference(let typeName, let id):
            HStack(spacing: 2) {
                Image(systemName: "arrow.right.circle")
                    .foregroundColor(.blue)
                    .font(.system(size: 12))
                Text(typeName)
                    .foregroundColor(.blue)
                if let id = id {
                    Text("(\(id))")
                        .foregroundColor(.blue.opacity(0.7))
                }
            }
            
        case .unknown(let value):
            Text(value)
                .foregroundColor(.gray)
        }
    }
}

// MARK: - Compact Document Preview

/// A compact single-line preview of a document
struct DocumentPreviewView: View {
    let document: [String: Any]
    let maxWidth: CGFloat
    
    init(document: [String: Any], maxWidth: CGFloat = 400) {
        self.document = document
        self.maxWidth = maxWidth
    }
    
    var body: some View {
        HStack(spacing: 4) {
            // Show _id or first few fields
//            if let id = document["id"] {
//                let node = DocumentNode(key: "id", value: id)
//                HStack(spacing: 2) {
//                    Text("id:")
//                        .foregroundColor(.gray)
//                    Text(node.displayValue)
//                        .foregroundColor(node.value.color)
//                }
//            }
            
          //  VStack() {
                // Show a preview of other fields
                let otherKeys = document.keys.filter { $0 != "id" && !$0.hasPrefix("_") }.prefix(3)
                
                DocumentTreeView(document:document)
//                ForEach(Array(otherKeys), id: \.self) { key in
//                    if let value = document[key] {
//                        let node = DocumentNode(key: key, value: value)
//                        VStack(spacing: 2) {
//    //                        Text(",")
//    //                            .foregroundColor(.gray)
//                            Text("\(key):")
//                                .foregroundColor(.gray)
//                            Text(node.displayValue)
//                                .foregroundColor(node.value.color)
//                                .lineLimit(1)
//                        }
//    //                    VStack(spacing: 2) {
//    //                        Text(",")
//    //                            .foregroundColor(.gray)
//    //                        Text("\(key):")
//    //                            .foregroundColor(.gray)
//    //                        Text(node.displayValue)
//    //                            .foregroundColor(node.value.color)
//    //                            .lineLimit(1)
//    //                    }
//                    }
//                }
           // }
            
            
//            if document.keys.count > 4 {
//                Text(", ...")
//                    .foregroundColor(.gray)
//            }
        }
        .font(.system(.caption, design: .monospaced))
        .frame(maxWidth: maxWidth, alignment: .leading)
    }
}

// MARK: - Preview

#Preview {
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
        "config": [
            "primaryColor": "#1a1a2e",
            "accentColor": "#4a90d9"
        ],
        "createdAt": ["_type": "Date", "iso": "2025-11-23T16:07:23.839+00:00", "timestamp": 1732378043.839],
        "updatedAt": ["_type": "Date", "iso": "2025-11-23T16:07:23.839+00:00", "timestamp": 1732378043.839],
        "__v": 0
    ]
    
    return DocumentTreeView(document: sampleDoc)
        .frame(width: 600, height: 500)
}

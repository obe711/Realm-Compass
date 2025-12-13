import SwiftUI

/// Query bar for filtering and sorting documents
struct QueryBarView: View {
    @Binding var filterText: String
    @Binding var sortText: String
    @Binding var ascending: Bool
    
    let onApply: () -> Void
    let onClear: () -> Void
    let onApplySort: () -> Void
    let onClearSort: () -> Void
    
    let schema: SchemaInfo?
    
    @State private var showHelp = false
    @State private var isValidKeyPath = false
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                // Filter icon
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .foregroundColor(.secondary)
                
                // Filter text field
                TextField("Filter: e.g., age > 18 AND name CONTAINS 'John'", text: $filterText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, design: .monospaced))
                    .onSubmit {
                        onApply()
                    }
                
                // Help button
                Button(action: { showHelp.toggle() }) {
                    Image(systemName: "questionmark.circle")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showHelp, arrowEdge: .bottom) {
                    FilterHelpView(schema: schema)
                }
                
                // Clear button
                if !filterText.isEmpty {
                    Button(action: onClear) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                
                // Apply button
                Button("Find") {
                    onApply()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
            
            //Spacer()
            
            HStack(spacing: 8) {
                // Filter icon
                if sortText.isEmpty {
                    Image(systemName: "circle")
                        .foregroundColor(.secondary)
                } else {
                    
                    Button(action: {
                        ascending.toggle()
                        onApplySort()
                    }) {
                        if ascending {
                            Image(systemName: "arrowshape.up.fill")
                                .foregroundColor(.secondary)
                        } else {
                            Image(systemName: "arrowshape.down")
                                .foregroundColor(.secondary)
                        }
                    }
                }
                
        
                HStack(spacing: 1) {
                    // Sort text field
                    TextField("Sort:", text: $sortText)
                        .textFieldStyle(.plain)
                        .font(.system(size: isValidKeyPath ? 15 : 13, design: .monospaced))
                        .foregroundColor(isValidKeyPath ? .blue : .primary)
                        
                        .onSubmit {
                            onApplySort()
                        }
                        .onChange(of: sortText) { _, newValue in
                            guard let properties = schema?.properties else {
                                isValidKeyPath = false
                                return
                            }
                            
                            isValidKeyPath = !newValue.isEmpty && properties.contains { $0.name == newValue }
                        }
                    

                    if isValidKeyPath {
                        if let properties = schema?.properties {
                            
                            if let sortKey = properties.first(where: { $0.name == sortText }) {
                                Text("(\(sortKey.type))")
                                    //.textFieldStyle(.plain)
                                    .font(.system(size: 13, design: .monospaced))
                            }
                            
                        }
                    }
                }
                .padding(2)
               
                // Clear button
                if !sortText.isEmpty {
                    Button(action: onClearSort) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
        }
    }
}




/// Help popover showing filter syntax
struct FilterHelpView: View {
    let schema: SchemaInfo?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Filter Syntax")
                .font(.headline)
            
            Text("Use NSPredicate format for filtering:")
                .font(.caption)
                .foregroundColor(.secondary)
            
            VStack(alignment: .leading, spacing: 6) {
                FilterExample(filter: "age > 18", description: "Numeric comparison")
                FilterExample(filter: "name == 'John'", description: "Exact match")
                FilterExample(filter: "name CONTAINS 'oh'", description: "Contains substring")
                FilterExample(filter: "name BEGINSWITH 'J'", description: "Starts with")
                FilterExample(filter: "email ENDSWITH '.com'", description: "Ends with")
                FilterExample(filter: "isActive == true", description: "Boolean")
                FilterExample(filter: "age >= 18 AND age <= 65", description: "AND condition")
                FilterExample(filter: "role == 'admin' OR role == 'mod'", description: "OR condition")
                FilterExample(filter: "tags.@count > 0", description: "Array not empty")
                FilterExample(filter: "ANY tags == 'featured'", description: "Array contains")
            }
            
            if let schema = schema, !schema.properties.isEmpty {
                Divider()
                
                Text("Available Properties")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                
                ScrollView {
                    LazyVGrid(columns: [
                        GridItem(.flexible()),
                        GridItem(.flexible())
                    ], spacing: 4) {
                        ForEach(schema.properties, id: \.name) { prop in
                            HStack(spacing: 4) {
                                Text(prop.name)
                                    .font(.system(size: 11, design: .monospaced))
                                Text("(\(prop.type))")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .frame(maxHeight: 120)
            }
        }
        .padding()
        .frame(width: 350)
    }
}

struct FilterExample: View {
    let filter: String
    let description: String
    
    var body: some View {
        HStack {
            Text(filter)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(.accentColor)
            
            Spacer()
            
            Text(description)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }
}

#Preview {
    @Previewable @State var filter = ""
    @Previewable @State var sort = ""
    @Previewable @State var ascending = false
    return QueryBarView(
        filterText: $filter,
        sortText: $sort,
        ascending: $ascending,
        onApply: { print("Apply") },
        onClear: { print("Clear") },
        onApplySort: { print("Apply sort") },
        onClearSort: { print("Clear") },
        schema: SchemaInfo(
            name: "User",
            primaryKey: "_id",
            properties: [
                PropertyInfo(name: "_id", type: "ObjectId", isPrimaryKey: true),
                PropertyInfo(name: "name", type: "String"),
                PropertyInfo(name: "email", type: "String"),
                PropertyInfo(name: "age", type: "Int"),
                PropertyInfo(name: "isActive", type: "Bool")
            ]
        )
    )
    .frame(width: 500)
}

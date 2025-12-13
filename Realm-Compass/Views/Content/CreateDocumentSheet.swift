import SwiftUI
import AppKit

/// Sheet for creating a new document
struct CreateDocumentSheet: View {
    @ObservedObject var appState: AppState
    let schema: SchemaInfo
    @Environment(\.dismiss) var dismiss

    @State private var fieldValues: [String: Any] = [:]
    @State private var validationErrors: [String: String] = [:]
    @FocusState private var focusedField: String?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Create New \(schema.name)")
                    .font(.headline)

                Spacer()

                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .keyboardShortcut(.escape, modifiers: [])

                Button("Create") {
                    createDocument()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(!isValid)
                .keyboardShortcut(.return, modifiers: [.command])
            }
            .padding()

            Divider()

            // Form
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(schema.properties, id: \.name) { property in
                        if !property.isPrimaryKey && !property.name.hasPrefix("_") {
                            PropertyFieldView(
                                property: property,
                                value: Binding(
                                    get: { fieldValues[property.name] },
                                    set: { fieldValues[property.name] = $0 }
                                ),
                                validationError: validationErrors[property.name],
                                focusedField: $focusedField
                            )
                        }
                    }
                }
                .padding()
            }
        }
        .frame(width: 500, height: 600)
        .interactiveDismissDisabled()
        .onAppear {
            // Set focus to the first editable field
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                // Find first non-primary-key field
                if let firstField = schema.properties.first(where: { !$0.isPrimaryKey && !$0.name.hasPrefix("_") }) {
                    focusedField = firstField.name
                }

                // Also ensure the window is key
                if let window = NSApplication.shared.windows.first(where: { $0.isVisible && $0.level == .modalPanel }) {
                    window.makeKey()
                    window.makeFirstResponder(nil)
                }
            }
        }
    }

    private var isValid: Bool {
        // Check all required fields are filled
        for property in schema.properties {
            if !property.isOptional && !property.isPrimaryKey {
                if fieldValues[property.name] == nil {
                    return false
                }
            }
        }
        return validationErrors.isEmpty
    }

    private func createDocument() {
        Task {
            await appState.createNewDocument(fieldValues)

            // Close sheet if successful
            if appState.errorMessage == nil {
                dismiss()
            }
        }
    }
}

/// Field input for a single property
struct PropertyFieldView: View {
    let property: PropertyInfo
    @Binding var value: Any?
    let validationError: String?
    @FocusState.Binding var focusedField: String?

    private var textBinding: Binding<String> {
        Binding(
            get: { (value as? String) ?? "" },
            set: { value = $0.isEmpty ? nil : $0 }
        )
    }

    private var boolBinding: Binding<Bool> {
        Binding(
            get: { (value as? Bool) ?? false },
            set: { value = $0 }
        )
    }

    private var intBinding: Binding<Int> {
        Binding(
            get: { (value as? Int) ?? 0 },
            set: { value = $0 }
        )
    }

    private var doubleBinding: Binding<Double> {
        Binding(
            get: { (value as? Double) ?? 0.0 },
            set: { value = $0 }
        )
    }

    private var dateBinding: Binding<Date> {
        Binding(
            get: {
                if let dateDict = value as? [String: Any],
                   let timestamp = dateDict["timestamp"] as? TimeInterval {
                    return Date(timeIntervalSince1970: timestamp)
                }
                return Date()
            },
            set: { newDate in
                let formatter = ISO8601DateFormatter()
                value = [
                    "_type": "Date",
                    "iso": formatter.string(from: newDate),
                    "timestamp": newDate.timeIntervalSince1970
                ]
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // Label
            HStack {
                Text(property.name)
                    .font(.system(.body, design: .monospaced))
                    .fontWeight(.medium)

                if !property.isOptional {
                    Text("*")
                        .foregroundColor(.red)
                        .font(.system(size: 12, weight: .bold))
                }

                Spacer()

                Text(property.type)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            // Input based on type
            typeSpecificInput

            // Validation error
            if let error = validationError {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10))
                    Text(error)
                        .font(.caption)
                }
                .foregroundColor(.red)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var typeSpecificInput: some View {
        switch property.type {
        case "Bool":
            Toggle("", isOn: boolBinding)
                .labelsHidden()
                .focused($focusedField, equals: property.name)

        case "Int", "Int8", "Int16", "Int32", "Int64":
            TextField("Enter number", value: intBinding, format: .number)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: property.name)

        case "Double", "Float":
            TextField("Enter decimal number", value: doubleBinding, format: .number)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: property.name)

        case "String":
            TextField("Enter text", text: textBinding)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: property.name)

        case "Date":
            DatePicker("", selection: dateBinding)
                .labelsHidden()
                .focused($focusedField, equals: property.name)

        default:
            TextField("Enter value", text: textBinding)
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: property.name)
        }
    }
}

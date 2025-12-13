# RealmCompass

A macOS desktop application for inspecting Realm databases on iOS devices running the RealmInspector SDK.

![RealmCompass Screenshot](screenshot.png)

## Features

- 🔍 **Device Discovery** - Automatically discovers iOS devices running RealmInspector via Bonjour
- 📊 **Schema Browser** - View all Realm object types and their properties
- 📄 **Document Viewer** - Browse documents with filtering and pagination
- 🌳 **Tree View** - MongoDB Compass-style collapsible JSON tree
- 📤 **JSON Export** - Export documents, collections, or schemas to JSON files
- 🔔 **Live Updates** - Real-time change notifications (coming soon)
- 📋 **Copy to Clipboard** - Export documents as JSON

## Requirements

- macOS 13.0+
- Xcode 15.0+
- iOS device running an app with RealmInspector SDK

## Installation

### Option 1: Build from Source

1. Clone this repository
2. Open in Xcode:
   ```bash
   cd RealmCompass
   open Package.swift
   ```
3. Build and run (⌘R)

### Option 2: Create Xcode Project

If you prefer a traditional Xcode project:

1. Open Xcode
2. File → New → Project
3. Choose "App" under macOS
4. Name it "RealmCompass"
5. Copy the contents of the `RealmCompass/` folder into the project
6. Build and run

## Usage

1. **Start RealmInspector on iOS**
   
   In your iOS app:
   ```swift
   #if DEBUG
   import RealmInspector
   RealmInspector.shared.start()
   #endif
   ```

2. **Launch RealmCompass on Mac**
   
   Devices running RealmInspector will appear in the sidebar.

3. **Connect**
   
   Click on a device to connect. You'll see the Realm schema and can browse types.

4. **Browse**
   
   - Select a type from the sidebar to view its documents
   - Use the filter bar to query documents
   - Click a document to view its full details

## Exporting Data

RealmCompass supports exporting data to JSON files in several ways:

### Export a Single Document
- Select a document in the detail view
- Click the **Export** button in the toolbar
- Choose formatting options and save

### Export a Collection
- Select a type in the sidebar
- Click the **Export** button in the document list header
- Choose between:
  - **Export Loaded**: Export only currently visible documents
  - **Export All**: Fetch and export all matching documents (with progress indicator)

### Export Schema
- View a schema in the detail pane
- Click **Export Schema** to save the type definition

### Export via Menu
Use the **Export** menu for quick access:
- **⌘E** - Export current document
- **⇧⌘E** - Export all documents in current collection
- Export Schema / Export All Schemas

### Export Options
- **Pretty Print** - Format JSON with indentation
- **Sort Keys** - Alphabetically sort object keys  
- **Include Metadata** - Add export timestamp and source info

## Filter Syntax

RealmCompass uses NSPredicate format for filtering:

| Example | Description |
|---------|-------------|
| `age > 18` | Numeric comparison |
| `name == 'John'` | Exact string match |
| `name CONTAINS 'oh'` | Contains substring |
| `name BEGINSWITH 'J'` | Starts with |
| `isActive == true` | Boolean |
| `age >= 18 AND age <= 65` | Combined conditions |
| `tags.@count > 0` | Array not empty |

## Project Structure

```
RealmCompass/
├── App/
│   ├── RealmCompassApp.swift    # App entry point
│   └── AppState.swift           # Global state management
├── Connection/
│   ├── BonjourBrowser.swift     # Device discovery
│   └── DeviceConnection.swift   # Connection management
├── Protocol/
│   ├── Message.swift            # Shared message types
│   ├── MessageCoder.swift       # Wire format
│   └── AnyCodable.swift         # Type-erased JSON
├── Models/
│   └── DocumentNode.swift       # Tree view model
├── Views/
│   ├── ContentView.swift        # Main layout
│   ├── Sidebar/
│   │   ├── DeviceListView.swift
│   │   └── SchemaListView.swift
│   ├── Content/
│   │   ├── DocumentListView.swift
│   │   ├── QueryBarView.swift
│   │   └── DocumentDetailView.swift
│   └── DocumentTree/
│       └── DocumentTreeView.swift
└── Utilities/
    ├── AnyCodable.swift
    └── ExportManager.swift      # JSON export functionality
```

## Keyboard Shortcuts

| Shortcut | Action |
|----------|--------|
| ⌘R | Refresh documents |
| ⌘E | Export current document |
| ⇧⌘E | Export all documents |
| ⌘⇧D | Disconnect from device |
| ⌘⌥R | Refresh device list |

## Troubleshooting

### Device Not Appearing

1. Ensure both Mac and iOS device are on the same network
2. Check that RealmInspector is running on the iOS device
3. Click "Refresh" in the device list
4. Check firewall settings (port 9876)

### Connection Drops

- Check network stability
- Verify the iOS app hasn't been backgrounded
- Check console for error messages

### Slow Performance

- Use filters to reduce result set
- Reduce page size in Settings
- Large binary properties are truncated

### Export Issues

- Ensure you have write permission to the destination folder
- For large exports, wait for the progress indicator to complete
- Check available disk space for very large collections

## Development

### Building

```bash
# Build
swift build

# Run
swift run RealmCompass
```

### Testing

```bash
swift test
```

## License

MIT License - See LICENSE file for details.

## Related

- [RealmInspector SDK](../RealmInspector) - iOS SDK for exposing Realm data
- [Realm Swift](https://github.com/realm/realm-swift) - Realm database for iOS

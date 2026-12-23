# Documents

Documents is a word processor for macOS: open it, click a document, write. No files to manage, no Save button, no account. The interface is in English and French. It follows the language set in macOS, or the one chosen in Settings.

![Documents](docs/documents.png)

## Requirements

- macOS 26, Xcode 27, Swift 6
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): the Xcode project is generated from `project.yml` and is not versioned

```sh
xcodegen generate
xcodebuild -project Documents.xcodeproj -scheme Documents -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Without signing, the app works locally, without iCloud.

### Signing with your own team

Create `Local.xcconfig` at the root of the repository. It is not versioned:

```
DEVELOPMENT_TEAM=ABCDE12345
DOCUMENTS_NOTARY_PROFILE=my-profile
```

The iCloud container and the `swiss.interactive.documents` identifier belong to Bee Interactive. To sync with another team, replace them in `project.yml`, `Documents.entitlements`, `CloudRecords.swift` and `NetworkMonitor.swift`.

## Structure

| Folder | Role |
| --- | --- |
| `DocumentsKit/Sources/DocCore` | Model (blocks with stable identifiers, hybrid clock, registers), editing, merging, pagination, letter templates, Word, Markdown and HTML conversions |
| `DocumentsKit/Sources/DocStore` | Document archive, images, history, local storage, CloudKit sync |
| `DocumentsKit/Sources/DocAgent` | Tools given to assistants, reading of their arguments, conversion from Markdown to blocks |
| `Documents` | App: SwiftUI window, AppKit editor (TextKit 1), sidebar, toolbar |
| `DocumentsTests`, `DocumentsKit/Tests` | Tests |

The app's Swift module is called `DocumentsApp`. Choices made along the way are in `DECISIONS.md`.

## Tests

```sh
cd DocumentsKit && swift test
xcodebuild -project Documents.xcodeproj -scheme Documents -derivedDataPath build/DerivedData CODE_SIGNING_ALLOWED=NO test
```

## Assistants (MCP)

`Documents.app/Contents/MacOS/Documents mcp` speaks MCP over standard input and output. This process forwards each call to the app through a Unix socket in its container (`Data/agent.sock`), and opens the app in the background if it is closed. Only the app touches the documents.

```sh
claude mcp add --scope user documents -- /Applications/Documents.app/Contents/MacOS/Documents mcp
```

- Access is off by default: Settings → Assistants. "Connect" asks for access to Claude's folder, then adds the server to `claude_desktop_config.json`.
- One call is one undo step. No tool can move a document to the trash.
- Whatever an assistant reads is sent to its provider.
- Tool descriptions and replies to assistants are in French.
- Protocol and transport: the [AgentKit](https://github.com/bee-interactive/agentkit) package.
- Tools: `DocumentTool.swift` (definitions), `AgentDesk.swift` (execution).

## Local storage

Everything is in `~/Library/Containers/swiss.interactive.documents/Data/Library/Application Support/Documents/`:

| Path | Contents |
| --- | --- |
| `Documents/<uuid>.document` | A document: compact JSON compressed with LZFSE, prefixed with `DCMT` and a version number |
| `Images/<uuid>` | An image, referenced by its identifier |
| `History/<uuid>/` | The versions of a document, 50 at most, prefixed with `DCHV`. They stay on this Mac |
| `Sync/ledger.plist` | The sync state |
| `instance.lock` | Held by the running app, so that two instances never open the documents together |

## iCloud sync

- Container `iCloud.swiss.interactive.documents`, private database, `Documents` zone, managed by `CKSyncEngine`.
- One `Document` record per document, named after the document's UUID:

| Field | Type | Contents |
| --- | --- | --- |
| `title` | Encrypted String | Title |
| `created` | Date/Time | Creation date |
| `modified` | Date/Time | Last change |
| `trashed` | Date/Time | Date it was moved to the trash, absent otherwise |
| `version` | Int(64) | Version of the archive format |
| `content` | Asset | Full archive of the document |

- One `Image` record per image, named `image-<uuid>`:

| Field | Type | Contents |
| --- | --- | --- |
| `content` | Asset | Image file |

- Block by block merging: each block is a last-writer-wins register, dated by a hybrid logical clock. Title, order, page format, font and trash state merge the same way, with tombstones for deletions.
- Same paragraph changed on both sides: the latest change wins, the other version goes to the history.
- A remote change to the paragraph being typed waits until typing stops.
- An image is only deleted when no document uses it, trash and history included.
- Changes are sent about 2 s after the last keystroke. A conflict returned by the server is merged, then sent again.
- Switching iCloud accounts: nothing is mixed or erased without an explicit choice ("Merge" or "Replace" in the sidebar).
- Without the iCloud entitlement, the app works entirely locally.

Deploying the schema to production: [docs/cloudkit.md](docs/cloudkit.md).

## Icon

Open and edit `Documents/AppIcon.icon` in Icon Composer.

## Translations

Interface texts are in `Documents/Localizable.xcstrings`, with French as the source language. Letters and sample documents are in `DocumentsKit/Sources/DocCore/Templates`.

## Release build

```sh
scripts/release.sh
```

The script archives, signs, notarizes and checks `build/release/Documents.app`. The team and the notarization profile come from `Local.xcconfig`.

## License

[MIT](LICENSE). The Bee Interactive name and logo (`BeeMark`, `BeeWordmark`) are not covered.

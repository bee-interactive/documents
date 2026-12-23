import DocCore
import DocStore
import SwiftUI

struct HistoryLayer: View {
    let library: Library

    var body: some View {
        if let controller = library.history {
            ModalLayer(dismiss: close) {
                HistoryCard(controller: controller, images: library.images, close: close)
                    .padding(36)
            }
        }
    }

    func close() {
        library.history = nil
        library.selected?.editor?.focusText()
    }
}

struct HistoryCard: View {
    let controller: DocumentController
    let images: ImageLibrary
    let close: () -> Void
    @State private var versions: [HistoryVersion] = []
    @State private var selected: HistoryVersion?
    @State private var preview: DocumentController?

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Historique")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(Palette.text))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 18)
                    .frame(height: 52)
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(versions) { version in
                            HistoryRow(version: version, isSelected: version == selected) { show(version) }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.never)
            }
            .frame(width: 210)
            .background(Color(Palette.sidebarBackground))
            .overlay(alignment: .trailing) {
                Rectangle()
                    .fill(Color(Palette.sidebarBorder))
                    .frame(width: 1)
            }
            VStack(spacing: 0) {
                ZStack {
                    Color(Palette.deskBackground)
                    if let preview {
                        PagePreview(controller: preview)
                            .id(selected?.id)
                    } else if versions.isEmpty {
                        Text("Aucune version")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(Palette.secondaryText))
                    }
                }
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    TextButton(title: String(localized: "Fermer"), role: .quiet, isLarge: true, action: close)
                    TextButton(title: String(localized: "Restaurer"), isLarge: true, action: restore)
                        .disabled(preview == nil || controller.isTrashed)
                }
                .padding(.horizontal, 14)
                .frame(height: 54)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(Palette.toolbarLine))
                        .frame(height: 1)
                }
            }
        }
        .frame(maxWidth: 900, maxHeight: 680)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .modalCard()
        .onAppear {
            versions = controller.history?.versions ?? []
            if let first = versions.first {
                show(first)
            }
        }
    }

    func show(_ version: HistoryVersion) {
        selected = version
        preview = controller.history?.store.document(for: version).map { Self.preview(of: $0, images: images) }
    }

    static func preview(of document: TextDocument, images: ImageLibrary) -> DocumentController {
        let preview = DocumentController(document: document, node: UUID(), images: images)
        preview.trash(at: Date())
        return preview
    }

    func restore() {
        guard let selected, let document = controller.history?.store.document(for: selected) else {
            return
        }
        close()
        controller.restoreVersion(document)
    }
}

struct HistoryRow: View {
    let version: HistoryVersion
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(DateLabel.moment(version.date))
                    .font(.system(size: 13, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Color(Palette.text))
                if let detail = version.reason.label {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color(Palette.secondaryText))
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 42, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color(Palette.sidebarSelection) : isHovering ? Color(Palette.sidebarHover) : .clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { isHovering = $0 }
    }
}

extension HistoryVersion.Reason {
    var label: String? {
        switch self {
        case .writing: nil
        case .conflict: String(localized: "Autre version")
        case .restoration: String(localized: "Avant restauration")
        case .assistant: String(localized: "Avant assistant")
        }
    }
}

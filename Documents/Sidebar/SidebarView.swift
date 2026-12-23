import DocCore
import SwiftUI

struct SidebarView: View {
    @Bindable var library: Library
    @Environment(PopupCenter.self) private var popups
    @Environment(WindowBox.self) private var window
    @State private var clicks = SecondaryClicks()

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                TrafficLights()
                Spacer(minLength: 0)
                SidebarActions(library: library)
            }
            .padding(.leading, 15)
            .padding(.trailing, 13)
            .frame(height: 52)
            .background(WindowDragArea(color: Palette.sidebarBackground))

            SearchField(text: $library.query, focusRequest: library.searchRequest)
                .padding(.horizontal, 12)

            ScrollView {
                LazyVStack(spacing: 3) {
                    ForEach(library.visible) { controller in
                        SidebarRow(controller: controller, isSelected: controller.id == library.selectedID) {
                            library.select(controller)
                        }
                        .secondaryClickTarget(controller.id, in: clicks)
                    }
                    let trashed = library.trashed
                    if !trashed.isEmpty {
                        TrashHeader(count: trashed.count, isExpanded: library.isTrashExpanded) {
                            library.isTrashExpanded.toggle()
                        }
                        if library.isTrashExpanded {
                            ForEach(trashed) { controller in
                                SidebarRow(controller: controller, isSelected: controller.id == library.selectedID) {
                                    library.select(controller)
                                }
                                .secondaryClickTarget(controller.id, in: clicks)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(PopupCenter.space)) }) { clicks.clip = $0 }
            .onAppear {
                clicks.handler = { id, point in
                    if let controller = library.documents.first(where: { AnyHashable($0.id) == id }) {
                        showMenu(for: controller, at: point)
                    }
                }
                clicks.start(in: window)
            }
            .onDisappear { clicks.stop() }

            CloudStatusView(library: library)
        }
        .frame(width: 248)
        .background(Color(Palette.sidebarBackground))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(Palette.sidebarBorder))
                .frame(width: 1)
        }
    }
}

extension SidebarView {
    func showMenu(for controller: DocumentController, at point: CGPoint) {
        controller.editor?.commitEditing()
        popups.toggle("document-\(controller.id)", anchor: CGRect(origin: point, size: .zero), edge: .leading) {
            MoreMenu(controller: controller, library: library, popups: popups)
        }
    }
}

struct SidebarActions: View {
    let library: Library

    var body: some View {
        HStack(spacing: 2) {
            ToolButton(tint: Palette.sidebarIcon, action: library.toggleSidebar) {
                SidebarIcon()
            }
            .accessibilityLabel("Masquer la barre latérale")
            ToolButton(tint: Palette.sidebarIcon, action: { library.create() }) {
                SymbolIcon(name: "square.and.pencil", size: 15)
                    .offset(y: -1)
            }
            .accessibilityLabel("Nouveau document")
        }
    }
}

struct SidebarRow: View {
    let controller: DocumentController
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(controller.title.isEmpty ? String(localized: "Sans titre") : controller.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(Palette.text))
                HStack(spacing: 6) {
                    Text(DateLabel.text(for: controller.modified))
                        .foregroundStyle(Color(Palette.text))
                    Text(controller.preview)
                        .foregroundStyle(Color(Palette.secondaryText))
                        .truncationMode(.tail)
                }
                .font(.system(size: 12))
                .monospacedDigit()
            }
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 49, maxHeight: 49, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(background)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { isHovering = $0 }
    }

    var background: Color {
        if isSelected {
            return Color(Palette.sidebarSelection)
        }
        return isHovering ? Color(Palette.sidebarHover) : .clear
    }
}

struct TrashHeader: View {
    let count: Int
    let isExpanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 10)
                Text("Supprimés récemment")
                Spacer(minLength: 0)
                Text("\(count)")
                    .monospacedDigit()
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Color(Palette.secondaryText))
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .padding(.top, 12)
    }
}

struct SearchField: View {
    @Binding var text: String
    var focusRequest = 0
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(Palette.searchPlaceholder))
                .frame(width: 18)
                .accessibilityHidden(true)
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text("Rechercher")
                        .foregroundStyle(Color(Palette.searchPlaceholder))
                        .accessibilityHidden(true)
                }
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Rechercher")
                    .foregroundStyle(Color(Palette.text))
                    .focused($isFocused)
                    .onExitCommand {
                        text = ""
                        isFocused = false
                    }
            }
            .font(.system(size: 13))
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color(Palette.searchPlaceholder))
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Effacer la recherche")
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(height: 30)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(Palette.searchField))
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onChange(of: focusRequest) { isFocused = true }
        .onAppear {
            if focusRequest > 0 {
                isFocused = true
            }
        }
    }
}

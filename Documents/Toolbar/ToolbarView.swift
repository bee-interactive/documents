import DocCore
import SwiftUI

struct ToolbarView: View {
    let library: Library
    let controller: DocumentController?
    @State private var width = 932.0

    var body: some View {
        HStack(spacing: 0) {
            if !library.isSidebarVisible {
                TrafficLights()
                    .padding(.leading, 15)
                    .padding(.trailing, 14)
                SidebarActions(library: library)
                    .padding(.trailing, 12)
            }
            if let controller {
                TitleField(controller: controller)
                    .id(controller.id)
            }
            Spacer(minLength: 16)
            FormatControls(controller: controller, library: library, hidden: ToolbarLayout.hidden(in: width, sidebar: library.isSidebarVisible))
                .layoutPriority(1)
        }
        .padding(.leading, library.isSidebarVisible ? 18 : 0)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .background(WindowDragArea(color: Palette.toolbarBackground))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(Palette.toolbarLine))
                .frame(height: 1)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

struct FormatControls: View {
    let controller: DocumentController?
    let library: Library
    let hidden: [ToolbarGroup]
    @Environment(PopupCenter.self) private var popups

    var body: some View {
        let style = controller?.activeStyle ?? .plain
        let locked = controller?.isTrashed ?? true
        HStack(spacing: 0) {
            StyleMenuButton(controller: controller)
                .padding(.trailing, 14)
                .disabled(locked)
            HStack(spacing: 2) {
                ToolButton(isActive: style.traits.contains(.bold), action: { controller?.toggle(.bold) }) {
                    SymbolIcon(name: "bold", size: 16, weight: .medium)
                }
                .accessibilityLabel("Gras")
                ToolButton(isActive: style.traits.contains(.italic), action: { controller?.toggle(.italic) }) {
                    SymbolIcon(name: "italic", size: 16, weight: .light)
                }
                .accessibilityLabel("Italique")
                ToolButton(isActive: style.traits.contains(.underline), action: { controller?.toggle(.underline) }) {
                    SymbolIcon(name: "underline", size: 16, weight: .light)
                }
                .accessibilityLabel("Souligné")
                ColorButton(kind: .text, controller: controller, color: style.color)
                ColorButton(kind: .highlight, controller: controller, color: style.highlight)
            }
            .padding(.trailing, 14)
            .disabled(locked)
            if !hidden.contains(.alignment) {
                alignment
                    .padding(.trailing, 14)
                    .disabled(locked)
            }
            HStack(spacing: 2) {
                if !hidden.contains(.lists) {
                    PanelButton(id: "lists", symbol: "list.bullet", label: String(localized: "Listes"), isActive: controller?.activeKind?.isList == true) {
                        if let controller {
                            ListRows(controller: controller, popups: popups)
                        }
                    }
                    .disabled(locked)
                }
                if !hidden.contains(.insertion) {
                    PanelButton(id: "insertion", symbol: "plus", label: String(localized: "Insérer")) {
                        if let controller {
                            InsertionRows(controller: controller, popups: popups)
                        }
                    }
                    .padding(.trailing, 12)
                    .disabled(locked)
                }
                MoreMenuButton(controller: controller, library: library, collapsed: locked ? [] : hidden)
                    .disabled(controller == nil)
            }
        }
    }

    var alignment: some View {
        HStack(spacing: 2) {
            ForEach(ParagraphAlignment.allCases, id: \.self) { alignment in
                ToolButton(isActive: (controller?.activeAlignment ?? .left) == alignment, action: { controller?.align(alignment) }) {
                    AlignIcon(alignment: alignment)
                }
                .accessibilityLabel(alignment.label)
            }
        }
    }
}

struct TitleField: View {
    let controller: DocumentController
    @State private var isEditing = false
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        ZStack(alignment: .leading) {
            if isEditing {
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Titre")
                    .focused($isFocused)
                    .onSubmit(commit)
                    .onExitCommand(perform: cancel)
                    .onChange(of: isFocused) {
                        if !isFocused {
                            commit()
                        }
                    }
                    .task {
                        try? await Task.sleep(for: .milliseconds(40))
                        isFocused = true
                    }
            } else {
                Button(action: edit) {
                    Text(controller.title.isEmpty ? String(localized: "Sans titre") : controller.title)
                        .foregroundStyle(Color(controller.title.isEmpty ? Palette.secondaryText : Palette.text))
                        .lineLimit(1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Titre")
                .accessibilityValue(controller.title)
            }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Color(Palette.text))
        .frame(minWidth: 40, maxWidth: 360, alignment: .leading)
    }

    func edit() {
        guard !controller.isTrashed else {
            return
        }
        text = controller.title
        isEditing = true
    }

    func commit() {
        guard isEditing else {
            return
        }
        isEditing = false
        controller.setTitle(text)
        controller.editor?.focusText()
    }

    func cancel() {
        isEditing = false
        controller.editor?.focusText()
    }
}

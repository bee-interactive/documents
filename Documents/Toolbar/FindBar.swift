import SwiftUI

struct FindBar: View {
    let controller: DocumentController

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                query
                replacement
                close
            }
            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    query
                    close
                }
                replacement
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color(Palette.toolbarBackground))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color(Palette.toolbarLine))
                .frame(height: 1)
        }
        .onChange(of: controller.search.query) { controller.refreshSearch() }
    }

    var query: some View {
        @Bindable var search = controller.search
        return HStack(spacing: 4) {
            BarField(label: String(localized: "Rechercher"), text: $search.query, trailing: search.label, focusRequest: search.focusRequest) {
                controller.findNext()
            } onCancel: {
                controller.closeSearch()
            }
            ToolButton(action: { controller.findNext(backward: true) }) {
                SymbolIcon(name: "chevron.up", size: 12, weight: .medium)
            }
            .accessibilityLabel("Résultat précédent")
            ToolButton(action: { controller.findNext() }) {
                SymbolIcon(name: "chevron.down", size: 12, weight: .medium)
            }
            .accessibilityLabel("Résultat suivant")
        }
        .frame(minWidth: 250)
    }

    var replacement: some View {
        @Bindable var search = controller.search
        return HStack(spacing: 6) {
            BarField(label: String(localized: "Remplacer par"), text: $search.replacement) {
                controller.replaceMatch()
            } onCancel: {
                controller.closeSearch()
            }
            TextButton(title: String(localized: "Remplacer"), role: .secondary) { controller.replaceMatch() }
                .fixedSize()
            TextButton(title: String(localized: "Tout"), role: .secondary) { controller.replaceAll() }
                .fixedSize()
                .accessibilityLabel("Tout remplacer")
        }
        .frame(minWidth: 270)
        .disabled(controller.isTrashed || search.matches.isEmpty)
    }

    var close: some View {
        ToolButton(action: { controller.closeSearch() }) {
            SymbolIcon(name: "xmark", size: 11, weight: .semibold)
        }
        .accessibilityLabel("Fermer la recherche")
    }
}

struct BarField: View {
    let label: String
    @Binding var text: String
    var trailing = ""
    var focusRequest = 0
    let onSubmit: () -> Void
    let onCancel: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    Text(label)
                        .foregroundStyle(Color(Palette.searchPlaceholder))
                        .lineLimit(1)
                        .accessibilityHidden(true)
                }
                TextField("", text: $text)
                    .textFieldStyle(.plain)
                    .foregroundStyle(Color(Palette.text))
                    .focused($isFocused)
                    .accessibilityLabel(label)
                    .onSubmit {
                        onSubmit()
                        isFocused = true
                    }
                    .onExitCommand(perform: onCancel)
            }
            .font(.system(size: 13))
            if !trailing.isEmpty {
                Text(trailing)
                    .font(.system(size: 11.5))
                    .monospacedDigit()
                    .foregroundStyle(Color(Palette.secondaryText))
                    .fixedSize()
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 28)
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

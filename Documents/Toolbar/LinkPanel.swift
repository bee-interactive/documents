import AppKit
import SwiftUI

struct LinkPanel: View {
    let controller: DocumentController
    let popups: PopupCenter
    @State private var text = ""
    @State private var isInvalid = false
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Color(Palette.text))
                .focused($isFocused)
                .accessibilityLabel("Adresse du lien")
                .onSubmit(apply)
                .padding(.horizontal, 9)
                .frame(height: 28)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(Palette.searchField))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color(Palette.destructive))
                        .opacity(isInvalid ? 1 : 0)
                }
            HStack(spacing: 6) {
                if controller.activeLink != nil {
                    TextButton(title: String(localized: "Retirer"), role: .destructive) {
                        close()
                        controller.removeLink()
                    }
                    TextButton(title: String(localized: "Ouvrir"), role: .secondary) {
                        if let url = controller.activeLink.flatMap(URL.init(string:)) {
                            NSWorkspace.shared.open(url)
                        }
                        close()
                    }
                }
                Spacer(minLength: 0)
                TextButton(title: controller.activeLink == nil ? String(localized: "Ajouter") : String(localized: "Modifier"), action: apply)
            }
        }
        .padding(10)
        .frame(width: 300)
        .panelBackground()
        .onAppear {
            text = controller.activeLink ?? ""
            isFocused = true
        }
        .onChange(of: text) { isInvalid = false }
    }

    func apply() {
        guard controller.setLink(text) else {
            isInvalid = true
            return
        }
        close()
    }

    func close() {
        popups.dismiss()
        controller.editor?.focusText()
    }
}

struct ImageNamePanel: View {
    let controller: DocumentController
    let index: Int
    let popups: PopupCenter
    @State var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            BarField(label: String(localized: "Description"), text: $text, focusRequest: 1, onSubmit: apply) {
                popups.dismiss()
            }
            TextButton(title: String(localized: "Valider"), action: apply)
        }
        .padding(10)
        .frame(width: 320)
        .panelBackground()
    }

    func apply() {
        popups.dismiss()
        controller.setImageName(text, at: index)
        controller.editor?.focusText()
    }
}

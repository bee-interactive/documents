import DocStore
import SwiftUI

struct CloudStatusView: View {
    let library: Library

    var body: some View {
        if library.cloudStatus == .accountChanged {
            AccountChoiceBlock(library: library)
        } else if let label {
            HStack(spacing: 6) {
                Image(systemName: label.symbol)
                    .font(.system(size: 11, weight: .medium))
                Text(label.text)
            }
            .font(.system(size: 11.5))
            .foregroundStyle(Color(Palette.secondaryText))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .frame(height: 34)
            .accessibilityElement(children: .combine)
        }
    }

    var label: (symbol: String, text: String)? {
        switch library.cloudStatus {
        case .signedOut: ("icloud.slash", String(localized: "iCloud déconnecté"))
        case .unavailable: ("exclamationmark.icloud", String(localized: "iCloud indisponible"))
        case .full: ("exclamationmark.icloud", String(localized: "iCloud plein"))
        case .available where library.isOffline: ("icloud.slash", String(localized: "Hors ligne"))
        default: nil
        }
    }
}

struct AccountChoiceBlock: View {
    let library: Library
    @State private var confirmsReplace = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Autre compte iCloud")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(Color(Palette.text))
            Text("Ce Mac contient les documents d’un autre compte.")
                .font(.system(size: 11.5))
                .foregroundStyle(Color(Palette.secondaryText))
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                TextButton(title: String(localized: "Fusionner")) {
                    library.resolveAccountChange(.merge)
                }
                TextButton(title: confirmsReplace ? String(localized: "Confirmer") : String(localized: "Remplacer"), role: .destructive) {
                    if confirmsReplace {
                        library.resolveAccountChange(.replace)
                    } else {
                        confirmsReplace = true
                    }
                }
            }
            .padding(.top, 6)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(Palette.windowBackground))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color(Palette.sidebarBorder))
        }
        .padding(10)
    }
}

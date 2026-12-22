import DocCore
import SwiftUI

struct BlankHint: View {
    let open: (LetterTemplate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Commencez à écrire")
                .font(.custom("Helvetica Neue", fixedSize: TextKind.body.fontSize))
                .foregroundStyle(Color(Palette.secondaryText))
                .frame(height: TextKind.body.lineHeight)
                .padding(.bottom, 14)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            ForEach(LetterTemplate.allCases, id: \.self) { template in
                HintLink(title: template.title) { open(template) }
            }
        }
        .padding(.leading, 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct HintLink: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(Color(isHovering ? Palette.accent : Palette.secondaryText))
                .underline(isHovering)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(.isLink)
        .onHover { hovering in
            isHovering = hovering
            hovering ? NSCursor.pointingHand.set() : NSCursor.iBeam.set()
        }
    }
}

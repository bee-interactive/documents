import SwiftUI

struct NoticeBanner: View {
    let library: Library

    var body: some View {
        if let notice = library.notice {
            Text(notice)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(Palette.text))
                .padding(.horizontal, 16)
                .frame(height: 34)
                .panelBackground()
                .padding(.top, 64)
                .transition(.opacity)
                .accessibilityAddTraits(.isStaticText)
                .task(id: notice) {
                    try? await Task.sleep(for: .seconds(3))
                    library.notice = nil
                }
                .onTapGesture { library.notice = nil }
        }
    }
}

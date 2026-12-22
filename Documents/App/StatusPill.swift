import SwiftUI

struct StatusPill: View {
    let controller: DocumentController

    var body: some View {
        Text(Self.text(page: controller.currentPage, of: controller.pageCount, words: controller.wordCount))
            .font(.system(size: 11.5))
            .monospacedDigit()
            .foregroundStyle(Color(Palette.secondaryText))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color(Palette.deskBackground).opacity(0.92))
            }
            .padding(10)
            .allowsHitTesting(false)
    }

    static func text(page: Int, of pages: Int, words: Int) -> String {
        "Page \(page) sur \(pages) · \(words < 2 ? "\(words) mot" : "\(grouped(words)) mots")"
    }

    static func grouped(_ number: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "’"
        return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
    }
}

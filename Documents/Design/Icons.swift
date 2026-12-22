import DocCore
import SwiftUI

struct AlignIcon: View {
    let alignment: ParagraphAlignment

    var body: some View {
        Canvas { context, size in
            let long: CGFloat = 13
            let short: CGFloat = 8
            let left = (size.width - long) / 2
            for (index, width) in [long, short, long].enumerated() {
                let y = size.height / 2 + CGFloat(index - 1) * 4.5
                let x: CGFloat = switch alignment {
                case .center: left + (long - width) / 2
                case .right: left + long - width
                case .left: left
                }
                var line = Path()
                line.move(to: CGPoint(x: x, y: y))
                line.addLine(to: CGPoint(x: x + width, y: y))
                context.stroke(line, with: .foreground, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        }
        .frame(width: 16, height: 16)
    }
}

struct SidebarIcon: View {
    var body: some View {
        Canvas { context, size in
            let frame = CGRect(x: (size.width - 16) / 2, y: (size.height - 13) / 2, width: 16, height: 13).insetBy(dx: 0.65, dy: 0.65)
            context.stroke(Path(roundedRect: frame, cornerRadius: 3), with: .foreground, lineWidth: 1.3)
            var divider = Path()
            divider.move(to: CGPoint(x: frame.minX + 5.5, y: frame.minY))
            divider.addLine(to: CGPoint(x: frame.minX + 5.5, y: frame.maxY))
            context.stroke(divider, with: .foreground, lineWidth: 1.3)
        }
        .frame(width: 18, height: 16)
    }
}

import AppKit
import DocCore

nonisolated struct TextFace: Hashable {
    enum Weight: Hashable {
        case regular
        case semibold
        case bold
    }

    let font: DocumentFont
    let size: Double
    let weight: Weight
    let isItalic: Bool

    init(font: DocumentFont, size: Double, weight: Weight = .regular, isItalic: Bool = false) {
        self.font = font
        self.size = size
        self.weight = weight
        self.isItalic = isItalic
    }

    var name: String {
        switch (font, weight, isItalic) {
        case (.helveticaNeue, .regular, false): "HelveticaNeue"
        case (.helveticaNeue, .regular, true): "HelveticaNeue-Italic"
        case (.helveticaNeue, .semibold, false): "HelveticaNeue-Medium"
        case (.helveticaNeue, .semibold, true): "HelveticaNeue-MediumItalic"
        case (.helveticaNeue, .bold, false): "HelveticaNeue-Bold"
        case (.helveticaNeue, .bold, true): "HelveticaNeue-BoldItalic"
        case (.avenirNext, .regular, false): "AvenirNext-Regular"
        case (.avenirNext, .regular, true): "AvenirNext-Italic"
        case (.avenirNext, .semibold, false): "AvenirNext-DemiBold"
        case (.avenirNext, .semibold, true): "AvenirNext-DemiBoldItalic"
        case (.avenirNext, .bold, false): "AvenirNext-Bold"
        case (.avenirNext, .bold, true): "AvenirNext-BoldItalic"
        case (.georgia, .regular, false): "Georgia"
        case (.georgia, .regular, true): "Georgia-Italic"
        case (.georgia, _, false): "Georgia-Bold"
        case (.georgia, _, true): "Georgia-BoldItalic"
        case (.timesNewRoman, .regular, false): "TimesNewRomanPSMT"
        case (.timesNewRoman, .regular, true): "TimesNewRomanPS-ItalicMT"
        case (.timesNewRoman, _, false): "TimesNewRomanPS-BoldMT"
        case (.timesNewRoman, _, true): "TimesNewRomanPS-BoldItalicMT"
        }
    }

    nonisolated(unsafe) static let cache = NSCache<NSString, NSFont>()

    var resolved: NSFont {
        let key = "\(name) \(size)" as NSString
        if let cached = Self.cache.object(forKey: key) {
            return cached
        }
        let resolved = NSFont(name: name, size: size) ?? .systemFont(ofSize: size)
        Self.cache.setObject(resolved, forKey: key)
        return resolved
    }
}

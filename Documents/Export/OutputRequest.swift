enum OutputRequest: Hashable, CaseIterable {
    case print
    case word
    case pdf
    case markdown

    var title: String {
        switch self {
        case .print: String(localized: "Imprimer…")
        case .word: String(localized: "Exporter en Word…")
        case .pdf: String(localized: "Exporter en PDF…")
        case .markdown: String(localized: "Exporter en Markdown…")
        }
    }

    var format: String {
        switch self {
        case .print, .pdf: "PDF"
        case .word: "Word"
        case .markdown: "Markdown"
        }
    }

    var confirmation: String {
        self == .print ? String(localized: "Imprimer ainsi") : String(localized: "Exporter ainsi")
    }
}

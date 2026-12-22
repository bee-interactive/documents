enum OutputRequest: Hashable, CaseIterable {
    case print
    case word
    case pdf
    case markdown

    var title: String {
        switch self {
        case .print: "Imprimer…"
        case .word: "Exporter en Word…"
        case .pdf: "Exporter en PDF…"
        case .markdown: "Exporter en Markdown…"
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
        self == .print ? "Imprimer ainsi" : "Exporter ainsi"
    }
}

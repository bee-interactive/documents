enum OutputRequest: Hashable {
    case print
    case word
    case pdf
    case markdown

    var title: String {
        switch self {
        case .print: "Imprimer"
        case .word: "Exporter en Word"
        case .pdf: "Exporter en PDF"
        case .markdown: "Exporter en Markdown"
        }
    }
}

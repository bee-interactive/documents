public enum Typography {
    public static let space = "\u{A0}"

    public static func replacement(for typed: String, after previous: Character?, language: DocumentLanguage = .current) -> String? {
        switch typed {
        case "\"" where language == .french:
            opens(after: previous, language: language) ? "«" + space : space + "»"
        case "\"":
            opens(after: previous, language: language) ? "“" : "”"
        case "'":
            language == .english && opens(after: previous, language: language) ? "‘" : "’"
        default:
            nil
        }
    }

    public static func applied(to content: StyledText, language: DocumentLanguage = .current) -> StyledText {
        var result = StyledText()
        var previous: Character?
        for run in content.runs {
            var text = ""
            for character in content.text(in: run.range) {
                let replacement = run.style.isPlaceholder ? nil : replacement(for: String(character), after: previous, language: language)
                text += replacement ?? String(character)
                previous = replacement?.last ?? character
            }
            result.append(StyledText(text, style: run.style))
        }
        return result
    }

    static func opens(after previous: Character?, language: DocumentLanguage) -> Bool {
        guard let previous else {
            return true
        }
        return previous.isWhitespace || (language == .french ? "([{«—–-/’" : "([{“‘—–-/").contains(previous)
    }
}

public enum Typography {
    public static let space = "\u{A0}"

    public static func replacement(for typed: String, after previous: Character?) -> String? {
        switch typed {
        case "\"":
            opens(after: previous) ? "«" + space : space + "»"
        case "'":
            "’"
        default:
            nil
        }
    }

    public static func applied(to content: StyledText) -> StyledText {
        var result = StyledText()
        var previous: Character?
        for run in content.runs {
            var text = ""
            for character in content.text(in: run.range) {
                let replacement = run.style.isPlaceholder ? nil : replacement(for: String(character), after: previous)
                text += replacement ?? String(character)
                previous = character
            }
            result.append(StyledText(text, style: run.style))
        }
        return result
    }

    static func opens(after previous: Character?) -> Bool {
        guard let previous else {
            return true
        }
        return previous.isWhitespace || "([{«—–-/’".contains(previous)
    }
}

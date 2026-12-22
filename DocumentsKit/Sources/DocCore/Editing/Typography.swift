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

    static func opens(after previous: Character?) -> Bool {
        guard let previous else {
            return true
        }
        return previous.isWhitespace || "([{«—–-/’".contains(previous)
    }
}

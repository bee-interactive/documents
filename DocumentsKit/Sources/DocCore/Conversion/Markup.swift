import Foundation

enum Markup {
    static let entities: [String: String] = {
        let latin = "nbsp iexcl cent pound curren yen brvbar sect uml copy ordf laquo not shy reg macr deg plusmn sup2 sup3 acute micro para middot cedil sup1 ordm raquo frac14 frac12 frac34 iquest Agrave Aacute Acirc Atilde Auml Aring AElig Ccedil Egrave Eacute Ecirc Euml Igrave Iacute Icirc Iuml ETH Ntilde Ograve Oacute Ocirc Otilde Ouml times Oslash Ugrave Uacute Ucirc Uuml Yacute THORN szlig agrave aacute acirc atilde auml aring aelig ccedil egrave eacute ecirc euml igrave iacute icirc iuml eth ntilde ograve oacute ocirc otilde ouml divide oslash ugrave uacute ucirc uuml yacute thorn yuml"
        var table = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "OElig": "Œ", "oelig": "œ", "hellip": "…", "ndash": "–", "mdash": "—", "lsquo": "‘", "rsquo": "’", "sbquo": "‚", "ldquo": "“", "rdquo": "”", "bdquo": "„", "lsaquo": "‹", "rsaquo": "›", "euro": "€", "trade": "™", "bull": "•", "ensp": "\u{2002}", "emsp": "\u{2003}", "thinsp": "\u{2009}", "zwnj": "\u{200C}", "zwj": "\u{200D}", "rarr": "→", "larr": "←", "minus": "−", "check": "✓"]
        for (index, name) in latin.split(separator: " ").enumerated() {
            table[String(name)] = String(UnicodeScalar(UInt8(160 + index)))
        }
        return table
    }()

    static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func xml(_ text: String) -> String {
        escape(String(String.UnicodeScalarView(text.unicodeScalars.filter { scalar in
            scalar.value >= 0x20 || scalar == "\t" || scalar == "\n"
        })))
    }

    static func decode(_ text: String) -> String {
        guard text.contains("&") else {
            return text
        }
        var result = ""
        var rest = text[...]
        while let ampersand = rest.firstIndex(of: "&") {
            result += rest[..<ampersand]
            let after = rest[rest.index(after: ampersand)...]
            guard let semicolon = after.prefix(12).firstIndex(of: ";"), let value = character(String(after[..<semicolon])) else {
                result += "&"
                rest = after
                continue
            }
            result += value
            rest = after[after.index(after: semicolon)...]
        }
        return result + rest
    }

    static func character(_ name: String) -> String? {
        if let value = entities[name] {
            return value
        }
        guard name.hasPrefix("#") else {
            return nil
        }
        let digits = name.dropFirst()
        let code = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
    }

    static func hex(_ color: TextColor) -> String {
        String(format: "%06X", color.rgb)
    }

    static func link(_ target: String?) -> String? {
        guard let target = target?.trimmingCharacters(in: .whitespacesAndNewlines), let scheme = URL(string: target)?.scheme?.lowercased(), ["http", "https", "mailto", "tel"].contains(scheme) else {
            return nil
        }
        return target
    }

    static func image(fromDataURL source: String) -> Data? {
        guard source.hasPrefix("data:image/"), let comma = source.firstIndex(of: ","), source[..<comma].hasSuffix(";base64") else {
            return nil
        }
        return Data(base64Encoded: String(source[source.index(after: comma)...]), options: .ignoreUnknownCharacters)
    }
}

extension XMLElement {
    var kids: [XMLElement] {
        (children ?? []).compactMap { $0 as? XMLElement }
    }

    func kids(_ name: String) -> [XMLElement] {
        kids.filter { $0.localName == name }
    }

    func kid(_ name: String) -> XMLElement? {
        (children ?? []).lazy.compactMap { $0 as? XMLElement }.first { $0.localName == name }
    }

    func attr(_ name: String) -> String? {
        attributes?.first { $0.localName == name }?.stringValue
    }

    func value(_ name: String) -> String? {
        kid(name)?.attr("val")
    }

    func flag(_ name: String) -> Bool? {
        guard let element = kid(name) else {
            return nil
        }
        return !["0", "false", "off", "none"].contains(element.attr("val") ?? "1")
    }

    func descendants(_ name: String) -> [XMLElement] {
        kids.flatMap { ($0.localName == name ? [$0] : []) + $0.descendants(name) }
    }
}

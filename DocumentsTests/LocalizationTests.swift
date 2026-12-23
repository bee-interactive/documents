import AppKit
import DocCore
import Testing

@MainActor
struct LocalizationTests {
    func table(_ language: String, _ name: String = "Localizable") throws -> [String: String] {
        let bundle = Bundle(for: Folder.self)
        let path = try #require(bundle.path(forResource: name, ofType: "strings", inDirectory: nil, forLocalization: language))
        return try #require(NSDictionary(contentsOfFile: path) as? [String: String])
    }

    func placeholders(_ text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|@)/).map { String($0.1) }.sorted()
    }

    @Test
    func everyTextKeepsItsPlaceholders() throws {
        let english = try table("en")
        #expect(english.count > 200)
        for (key, value) in english {
            #expect(!value.isEmpty)
            #expect(placeholders(key) == placeholders(value), "\(key)")
        }
        #expect(english["Réglages…"] == "Settings…")
        #expect(english["menu.undo"] == "Undo")
    }

    @Test
    func anEnglishDateIsWrittenInEnglish() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let date = Date(timeIntervalSince1970: 1_798_801_200)
        #expect(DateLabel.day(date, calendar: calendar, language: .english, locale: Locale(identifier: "en_US")) == "Jan 1, 2027")
        #expect(DateLabel.time(date, calendar: calendar, language: .english, locale: Locale(identifier: "en_GB")) == "12:00")
        #expect(DateLabel.day(date, calendar: calendar, language: .french) == "01.01.27")
    }

    @Test
    func wordsAreGroupedAsTheLanguageWants() {
        #expect(StatusPill.grouped(12_345, language: .french) == "12’345")
        #expect(StatusPill.grouped(12_345, language: .english).filter(\.isNumber) == "12345")
    }

    @Test
    func theLanguageIsKeptForTheNextLaunch() throws {
        let folder = try Folder()
        func preferences(_ system: [String] = ["fr-CH"]) -> Preferences {
            Preferences(defaults: folder.defaults, domain: folder.suite, systemLanguages: system) { _ in }
        }
        #expect(preferences().language == .automatic)
        #expect(!preferences().needsRelaunch(running: .french))
        for (choice, code) in [(LanguageChoice.english, "en"), (.french, "fr")] {
            preferences().language = choice
            #expect(folder.defaults.persistentDomain(forName: folder.suite)?["AppleLanguages"] as? [String] == [code])
            #expect(preferences().language == choice)
        }
        #expect(preferences(["en"]).needsRelaunch(running: .english))
        preferences().language = .automatic
        #expect(folder.defaults.persistentDomain(forName: folder.suite)?["AppleLanguages"] == nil)
        #expect(preferences().language == .automatic)
        folder.defaults.set(["en-CH", "fr-CH"], forKey: "AppleLanguages")
        #expect(preferences().language == .english)
        folder.defaults.set(["de-CH"], forKey: "AppleLanguages")
        #expect(preferences().language == .automatic)
    }

    @Test
    func anyOtherSystemLanguageGivesEnglish() {
        #expect(LanguageChoice.allCases.map(\.title) == ["Automatique", "Français", "English"])
        for (system, language) in [(["fr-CH"], DocumentLanguage.french), (["en-US"], .english), (["de-CH"], .english), (["ja", "it"], .english), ([], .english), (["de-CH", "fr-CH"], .french)] {
            #expect(LanguageChoice.automatic.resolved(system: system) == language, "\(system)")
            #expect(LanguageChoice.french.resolved(system: system) == .french)
        }
        #expect(!LanguageChoice.languages().isEmpty)
        #expect(LanguageChoice.languages(of: "test.absent" as CFString).isEmpty)
    }

    @Test
    func theSpellCheckerFollowsTheLanguage() throws {
        let folder = try Folder()
        let checker = NSSpellChecker.shared
        let language = checker.language()
        defer {
            checker.setLanguage(language)
        }
        folder.defaults.set(true, forKey: SpellChecking.preparedKey)
        checker.setLanguage("de")
        SpellChecking.prepare(defaults: folder.defaults, language: .french)
        #expect(checker.language().hasPrefix("de"))
        SpellChecking.prepare(defaults: folder.defaults, language: .english)
        #expect(checker.language().hasPrefix("en"))
    }
}

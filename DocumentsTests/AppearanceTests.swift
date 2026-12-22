import AgentKit
import AppKit
import DocAgent
import DocCore
import DocStore
import SwiftUI
import Testing

@MainActor
struct AppearanceTests {
    let dark = NSAppearance(named: .darkAqua)!
    let light = NSAppearance(named: .aqua)!

    func resolved(_ color: NSColor, in appearance: NSAppearance) -> UInt32 {
        var value: UInt32 = 0
        appearance.performAsCurrentDrawingAppearance {
            value = NSColor(cgColor: color.cgColor)!.rgb
        }
        return value
    }

    @Test
    func paletteFollowsTheAppearance() {
        #expect(resolved(Palette.accent, in: light) == 0x1F5A9E)
        #expect(resolved(Palette.accent, in: dark) == 0x5B9BE0)
        #expect(resolved(Palette.deskBackground, in: light) == 0xF0F0F2)
        #expect(resolved(Palette.pageBorder, in: light) == 0xE1E1E3)
        #expect(resolved(Palette.pageBackground, in: light) == 0xFFFFFF)
        #expect(resolved(Palette.pageBackground, in: dark) == 0x2A2A2C)
        #expect(resolved(Palette.text, in: dark) == 0xF2F2F4)
    }

    @Test
    func everyInkHasADarkCounterpart() {
        for color in TextColor.inks {
            #expect(Swatches.darkInks[color.rgb] != nil)
            #expect(resolved(Swatches.ink(color), in: light) == color.rgb)
        }
        for color in TextColor.highlights {
            #expect(Swatches.darkHighlights[color.rgb] != nil)
        }
        #expect(Swatches.textNames.count == Swatches.texts.count)
        #expect(Swatches.highlightNames.count == Swatches.highlights.count)
        #expect(Swatches.ink(nil) === Palette.text)
        #expect(resolved(Swatches.ink(TextColor(rgb: 0x123456)), in: dark) != 0x123456)
        #expect(NSColor(hex: Swatches.darkened(0xFFD0D0)).brightnessComponent < 0.3)
        #expect(Swatches.lightened(0xFFEE88) == 0xFFEE88)
        #expect(resolved(Swatches.bar(forHighlight: nil), in: dark) == 0x3C3C3F)
        #expect(resolved(Swatches.bar(forHighlight: Swatches.highlights[0]), in: light) != Swatches.highlights[0].rgb)
        #expect(resolved(Swatches.highlight(TextColor(rgb: 0xFFD0D0)), in: dark) == Swatches.darkened(0xFFD0D0))
        #expect(ColorButton.Kind.text.name(of: nil) == "Automatique")
        #expect(ColorButton.Kind.highlight.name(of: nil) == "Aucun")
        #expect(ColorButton.Kind.text.name(of: Swatches.texts[1]) == "Rouge")
        #expect(ColorButton.Kind.highlight.name(of: TextColor(rgb: 1)) == "Personnalisée")
    }

    @Test
    func thePageTurnsDarkOnScreen() throws {
        let harness = WindowHarness(dark: true)
        let rep = try #require(harness.snapshot("window-dark"))
        let scale = Double(rep.pixelsWide) / 1180
        let page = try #require(rep.colorAt(x: Int(700 * scale), y: Int(110 * scale)))
        let desk = try #require(rep.colorAt(x: Int(300 * scale), y: Int(400 * scale)))
        #expect(page.brightnessComponent < 0.25)
        #expect(desk.brightnessComponent < page.brightnessComponent)
        harness.popups.toggle("context", anchor: CGRect(x: 520, y: 300, width: 0, height: 0), edge: .leading) {
            EditorContextMenu(controller: harness.library.selected!, editor: harness.editor!, target: .table, popups: harness.popups)
        }
        harness.snapshot("window-dark-context")
        harness.popups.dismiss()
        harness.library.cloudStatus = .accountChanged
        harness.snapshot("window-dark-account")
    }
}

@MainActor
struct SettingsTests {
    @Test
    func preferencesPersist() throws {
        let folder = try Folder()
        var applied: [NSAppearance?] = []
        let preferences = Preferences(defaults: folder.defaults) { applied.append($0) }
        #expect(preferences.appearance == .automatic)
        #expect(preferences.retention == .month)
        #expect(preferences.usesTypography)
        #expect(preferences.sender == Sender())
        #expect(preferences.showsOnboarding)
        preferences.appearance = .dark
        preferences.retention = .never
        preferences.usesTypography = false
        preferences.sender = LetterTests.sender
        preferences.finishOnboarding()
        #expect(applied.last??.isDark == true)
        let again = Preferences(defaults: folder.defaults) { _ in }
        #expect(again.appearance == .dark)
        #expect(again.retention == .never)
        #expect(again.retention.interval == nil)
        #expect(!again.usesTypography)
        #expect(again.sender == LetterTests.sender)
        #expect(!again.showsOnboarding)
        again.replayOnboarding()
        #expect(again.showsOnboarding)
    }

    @Test
    func choicesReadInFrench() {
        #expect(AppearanceChoice.allCases.map(\.title) == ["Automatique", "Clair", "Sombre"])
        #expect(AppearanceChoice.allCases.map { $0.appearance?.isDark } == [nil, false, true])
        #expect(TrashRetention.allCases.map(\.title) == ["7 jours", "30 jours", "90 jours", "Jamais"])
        #expect(SettingsView.statusText(.available, offline: true) == "Hors ligne")
        #expect([CloudStatus.available, .inactive, .signedOut, .unavailable, .full, .accountChanged].map { SettingsView.statusText($0, offline: false) } == ["Connecté", "Inactif", "Déconnecté", "Indisponible", "Espace plein", "Autre compte"])
        #expect([0, 1, 4].map(SettingsView.count) == ["Corbeille vide", "1 document", "4 documents"])
        #expect(SettingsView.version(["CFBundleShortVersionString": "1.0", "CFBundleVersion": "7"]) == "1.0 (7)")
        #expect(SettingsView.version(nil) == "?")
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(SettingsView.describe(nil, now: now) == "Jamais")
        #expect(SettingsView.describe(now.addingTimeInterval(-20), now: now) == "À l’instant")
        #expect(SettingsView.describe(now.addingTimeInterval(-7_200), now: now) == "il y a 2 heures")
    }

    @Test
    func theTypographySettingReachesTheEditor() {
        let harness = EditorHarness()
        harness.controller.smartTypography = { false }
        harness.type("L'\"été\"")
        #expect(harness.text(0) == "L'\"été\"")
    }

    @Test
    func theSidebarExplainsICloud() {
        let library = Library.testing()
        let view = CloudStatusView(library: library)
        #expect(view.label == nil)
        for (status, text) in [(CloudStatus.signedOut, "iCloud déconnecté"), (.unavailable, "iCloud indisponible"), (.full, "iCloud plein")] {
            library.cloudStatus = status
            #expect(view.label?.text == text)
        }
        library.cloudStatus = .available
        #expect(view.label == nil)
        library.isOffline = true
        #expect(view.label?.text == "Hors ligne")
    }

    @Test
    func datesAndCountsAreShort() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(DateLabel.text(for: now, now: now, calendar: calendar) == DateLabel.time(now, calendar: calendar))
        #expect(DateLabel.text(for: now.addingTimeInterval(-86_400), now: now, calendar: calendar) == "Hier")
        #expect(DateLabel.text(for: now.addingTimeInterval(-30 * 86_400), now: now, calendar: calendar) == "22.08.26")
        #expect(DateLabel.moment(now, now: now, calendar: calendar).hasPrefix("Aujourd’hui, "))
        #expect(DateLabel.moment(now.addingTimeInterval(-86_400), now: now, calendar: calendar).hasPrefix("Hier, "))
        #expect(StatusPill.text(page: 1, of: 3, words: 1_234) == "Page 1 sur 3 · 1’234 mots")
        #expect(StatusPill.text(page: 1, of: 1, words: 1) == "Page 1 sur 1 · 1 mot")
        #expect(HistoryVersion.Reason.conflict.label == "Autre version")
        #expect(HistoryVersion.Reason.writing.label == nil)
        #expect(HistoryVersion.Reason.restoration.label == "Avant restauration")
    }

    @Test
    func theSpellCheckerStartsInFrenchOnce() throws {
        let folder = try Folder()
        let checker = NSSpellChecker.shared
        checker.automaticallyIdentifiesLanguages = true
        SpellChecking.prepare(defaults: folder.defaults)
        #expect(checker.language().hasPrefix("fr"))
        #expect(!checker.automaticallyIdentifiesLanguages)
        checker.automaticallyIdentifiesLanguages = true
        SpellChecking.prepare(defaults: folder.defaults)
        #expect(checker.automaticallyIdentifiesLanguages)
    }

    @Test
    func undoGoesToTheFieldBeingEdited() throws {
        let harness = EditorHarness()
        harness.type("Bonjour")
        EditRouter.undo(harness.controller, window: harness.window)
        #expect(harness.controller.isBlank)
        EditRouter.redo(harness.controller, window: harness.window)
        #expect(harness.text(0) == "Bonjour")
        let field = NSTextView(frame: NSRect(x: 0, y: 0, width: 50, height: 20))
        field.allowsUndo = true
        harness.editor.scroll.addSubview(field)
        harness.window.makeFirstResponder(field)
        EditRouter.undo(harness.controller, window: harness.window)
        EditRouter.redo(harness.controller, window: harness.window)
        #expect(harness.text(0) == "Bonjour")
    }

    @Test
    func settingsRenderInBothAppearances() {
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let library = Library.testing()
            library.delete(library.visible[0])
            let hosting = NSHostingView(rootView: SettingsView(library: library, preferences: .testing(), claude: ClaudeLink(app: DocumentTool.app, folder: URL(fileURLWithPath: "/nulle/part"))))
            hosting.frame = CGRect(x: 0, y: 0, width: 560, height: 640)
            hosting.appearance = NSAppearance(named: name)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            #expect(hosting.snapshot(name == .aqua ? "settings" : "settings-dark") != nil)
        }
    }
}

@MainActor
struct OnboardingTests {
    @Test
    func stepsReadInOrder() {
        #expect(OnboardingStep.allCases.map(\.title) == ["Des textes, sans fichiers.", "Tout s’enregistre pendant que vous tapez.", "Des lettres prêtes à compléter.", "Sur tous vos Macs, via iCloud."])
        #expect(OnboardingStep.allCases.map(\.label) == ["Bienvenue dans Documents", "01 · Écrire", "02 · Lettres", "03 · Partout"])
        #expect(OnboardingStep.allCases.allSatisfy { !$0.paragraph.isEmpty })
        #expect(OnboardingStep.welcome.previous == nil)
        #expect(OnboardingStep.everywhere.next == nil)
    }

    @Test
    func theTourMovesWithTheKeyboard() {
        var finished = 0
        let tour = OnboardingTour { finished += 1 }
        tour.back()
        #expect(tour.step == .welcome)
        #expect(!tour.consume(keyCode: 36, command: true))
        #expect(tour.consume(keyCode: 36, command: false))
        #expect(tour.consume(keyCode: 124, command: false))
        #expect(tour.step == .letters)
        #expect(tour.consume(keyCode: 123, command: false))
        #expect(tour.step == .typing)
        #expect(tour.consume(keyCode: 0, command: false))
        tour.advance()
        tour.advance()
        #expect(tour.consume(keyCode: 124, command: false))
        #expect(tour.step == .everywhere)
        #expect(finished == 0)
        #expect(tour.consume(keyCode: 76, command: false))
        #expect(tour.isDone)
        #expect(finished == 1)
        let skipped = OnboardingTour { finished += 1 }
        #expect(skipped.consume(keyCode: 53, command: false))
        #expect(finished == 2)
    }

    @Test
    func thePresentationCoversTheWindowThenLeaves() {
        let preferences = Preferences.testing(onboarding: true)
        let harness = WindowHarness(preferences: preferences)
        harness.snapshot("window-onboarding")
        for _ in 0..<4 {
            harness.key(36, "\r")
        }
        #expect(!preferences.showsOnboarding)
        harness.settle()
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
    }
}

import AppKit
import DocCore
import Testing
@testable import DocumentsApp

@MainActor
struct AccessibilityTests {
    static var sample: [BlockContent] {
        var table = TableBlock(rowCount: 2, columnCount: 2)
        table[CellPosition(row: 1, column: 1)].content = "Nyon"
        return [
            .block(.title, "Voyage"),
            .body("Texte"),
            .block(.numbered, "Un"),
            .text(TextBlock(.bullet, "Deux", level: 1)),
            .text(TextBlock(.checkbox, "Billets", isChecked: true)),
            .block(.checkbox, "Valise"),
            .table(table),
            .divider,
            .image(ImageBlock(image: ImageID(), width: 100, height: 50, name: "Plage")),
            .pageBreak,
            .block(.heading, "Retour"),
            .block(.bullet, "Fin"),
        ]
    }

    func attributes(_ harness: EditorHarness, _ block: Int, offset: Int = 0) -> [NSAttributedString.Key: Any] {
        let start = harness.editor.layout.characters(of: block).location + offset
        return harness.view.accessibilityAttributedString(for: NSRange(location: start, length: 1))?.attributes(at: 0, effectiveRange: nil) ?? [:]
    }

    @Test
    func paragraphsAnnounceWhatTheyAre() {
        let harness = EditorHarness(Self.sample)
        let notes = [0, 1, 7, 8, 9, 10].map { attributes(harness, $0)[.accessibilityCustomText] as? [String] }
        #expect(notes == [["Titre"], nil, ["Séparateur"], ["Image, Plage"], ["Saut de page"], ["Intertitre"]])
        let prefixes = [2, 3, 4, 5].map { (attributes(harness, $0)[.accessibilityListItemPrefix] as? NSAttributedString)?.string }
        #expect(prefixes == ["1.", "•", "Case cochée", "Case non cochée"])
        #expect([2, 3, 4, 5].map { attributes(harness, $0)[.accessibilityListItemIndex] as? Int } == [0, 1, 2, 3])
        #expect([2, 3].map { attributes(harness, $0)[.accessibilityListItemLevel] as? Int } == [1, 2])
    }

    @Test
    func tableCellsAnnounceTheirPosition() {
        let harness = EditorHarness(Self.sample)
        #expect(attributes(harness, 6)[.accessibilityCustomText] as? [String] == ["Ligne 1, colonne 1"])
        #expect(attributes(harness, 6, offset: 3)[.accessibilityCustomText] as? [String] == ["Ligne 2, colonne 2"])
    }

    @Test
    func aRangeCanCoverSeveralParagraphs() {
        let harness = EditorHarness(Self.sample)
        let whole = NSRange(location: 0, length: harness.editor.layout.storage.length)
        let text = harness.view.accessibilityAttributedString(for: whole)
        #expect(text?.string == harness.editor.layout.storage.string)
        #expect(harness.view.accessibilityAttributedString(for: NSRange(location: 0, length: 0))?.length ?? 0 == 0)
    }

    @Test
    func rotorsWalkThroughTheDocument() {
        let harness = EditorHarness(Self.sample)
        let editor = harness.editor
        #expect(editor.accessibleItems(.heading).map(\.label) == ["Voyage", "Retour"])
        #expect(editor.accessibleItems(.list).map(\.label) == ["Un", "Fin"])
        #expect(editor.accessibleItems(.table).map(\.label) == ["Tableau, 2 lignes, 2 colonnes"])
        #expect(editor.accessibleItems(.image).map(\.label) == ["Image, Plage"])
        #expect(editor.accessibleItems(.link).isEmpty)
        #expect(harness.view.accessibilityCustomRotors().map(\.type).suffix(4) == [.heading, .list, .table, .image])

        let parameters = NSAccessibilityCustomRotor.SearchParameters()
        parameters.searchDirection = .next
        let heading = NSAccessibilityCustomRotor(rotorType: .heading, itemSearchDelegate: editor.rotors)
        let first = editor.rotors.rotor(heading, resultFor: parameters)
        #expect(first?.customLabel == "Voyage")
        parameters.currentItem = first
        let second = editor.rotors.rotor(heading, resultFor: parameters)
        #expect(second?.customLabel == "Retour")
        #expect(second?.targetElement === editor.pages[1].text)
        parameters.currentItem = second
        #expect(editor.rotors.rotor(heading, resultFor: parameters) == nil)
        parameters.searchDirection = .previous
        #expect(editor.rotors.rotor(heading, resultFor: parameters)?.customLabel == "Voyage")
        parameters.currentItem = nil
        #expect(editor.rotors.rotor(heading, resultFor: parameters)?.customLabel == "Retour")
        parameters.filterString = "voy"
        #expect(editor.rotors.rotor(heading, resultFor: parameters)?.customLabel == "Voyage")
    }

    @Test
    func aCheckboxOffersItsAction() throws {
        let harness = EditorHarness(Self.sample)
        harness.select(1, 0)
        #expect(harness.view.accessibilityCustomActions()?.contains { $0.name == "Cocher ou décocher" } != true)
        harness.select(5, 0)
        let action = try #require(harness.view.accessibilityCustomActions()?.first { $0.name == "Cocher ou décocher" })
        #expect(action.handler?() == true)
        #expect(harness.controller.engine.content(at: 5).textBlock?.isChecked == true)
        #expect((attributes(harness, 5)[.accessibilityListItemPrefix] as? NSAttributedString)?.string == "Case cochée")
    }

    @Test
    func pagesAreNumbered() {
        let harness = EditorHarness(Self.sample)
        #expect(harness.editor.pages.map { $0.accessibilityLabel() } == ["Page 1 sur 2", "Page 2 sur 2"])
        #expect(harness.editor.pages.allSatisfy { $0.isAccessibilityElement() && $0.accessibilityRole() == .group })
        #expect(harness.view.accessibilityLabel() == "Texte")
    }
}

import DocCore
import Foundation
import Testing
@testable import DocStore

struct ArchiveTests {
    @Test func samplesRoundTrip() throws {
        for document in [TravelDocument.make(now: Date(timeIntervalSinceReferenceDate: 800_000_000.25)), SampleLetter.make()] {
            #expect(try DocumentArchive.decode(DocumentArchive.encode(document)) == document)
        }
    }

    @Test func editedDocumentsRoundTrip() throws {
        let engine = DocumentEngine(document: TextDocument(title: "Notes"), clock: HybridLogicalClock(node: UUID()))
        engine.insert([.text(TextBlock(.checkbox, "Pain", isChecked: true)), .divider, .image(ImageBlock(image: ImageID(), width: 40, height: 30))], at: 1)
        engine.remove(0..<1)
        engine.setTrashed(Date(timeIntervalSinceReferenceDate: 5))
        #expect(try DocumentArchive.decode(DocumentArchive.encode(engine.document)) == engine.document)
    }

    @Test func rejectsForeignData() {
        #expect(throws: DocumentArchive.Failure.unrecognized) { try DocumentArchive.decode(Data("hello".utf8)) }
        #expect(throws: DocumentArchive.Failure.unsupportedVersion(9)) { try DocumentArchive.decode(Data("DCMT".utf8) + Data([9, 1, 2])) }
        #expect(throws: (any Error).self) { try DocumentArchive.decode(Data("DCMT".utf8) + Data([1, 1, 2])) }
    }

    @Test func aHundredPagesStayCompactAndFast() throws {
        let line = StyledText(String(repeating: "Une phrase assez longue pour remplir la ligne. ", count: 8))
        let document = TextDocument(contents: Array(repeating: .text(TextBlock(.body, line)), count: 900))
        let clock = ContinuousClock()
        var data = Data()
        let elapsed = try clock.measure {
            data = try DocumentArchive.encode(document)
            #expect(try DocumentArchive.decode(data).blocks.count == 900)
        }
        #expect(data.count < 200_000)
        #expect(elapsed < .seconds(1))
    }
}

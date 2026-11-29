import Foundation
import StudyCore
import SwiftData
import Testing

@testable import StudyData

@MainActor
@Suite("Farblegende speichern")
struct ColorLegendStoreTests {
    private let yellow = RGBColor(red: 1, green: 1, blue: 0)

    private func makeRepo() throws -> StudyRepository {
        StudyRepository(container: try ModelContainerFactory.makeContainer(inMemory: true))
    }

    @Test("Ohne Legende leer, Setzen ersetzt die Legende, ein Datensatz pro Fach")
    func upsert() throws {
        let repo = try makeRepo()
        let physik = try repo.createSubject(name: "Physik")
        let chemie = try repo.createSubject(name: "Chemie")
        #expect(repo.colorLegend(for: physik).entries.isEmpty)

        let first = ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)])
        try repo.setColorLegend(first, for: physik)
        let second = ColorLegend(entries: [.init(color: yellow, scope: .both, meaning: .important)])
        try repo.setColorLegend(second, for: physik)
        #expect(repo.colorLegend(for: physik) == second)
        #expect(repo.colorLegend(for: chemie).entries.isEmpty)
        #expect(try repo.context.fetchCount(FetchDescriptor<SubjectColorLegend>()) == 1)
    }

    @Test("Löschen eines Fachs löscht seine Legende")
    func deletedWithSubject() throws {
        let repo = try makeRepo()
        let physik = try repo.createSubject(name: "Physik")
        let chemie = try repo.createSubject(name: "Chemie")
        let legend = ColorLegend(entries: [.init(color: yellow, scope: .pen, meaning: .heading)])
        try repo.setColorLegend(legend, for: physik)
        try repo.setColorLegend(legend, for: chemie)
        try repo.deleteSubject(physik)
        let left = try repo.context.fetch(FetchDescriptor<SubjectColorLegend>())
        #expect(left.map(\.subjectID) == [chemie.id])
    }

    @Test("Eigene Bedeutungen: geänderte Bedeutung und hinzugefügte mit Bedeutung, nicht Farbänderung")
    func userSetMeaningIDs() throws {
        let repo = try makeRepo()
        let subject = try repo.createSubject(name: "Bio")
        let batch = try repo.createBatch(
            in: subject, kind: .photo, pages: [SourceInput(pageSize: PageSize(width: 100, height: 100))])
        let source = batch.sources[0]
        let words = ["Zelle", "Kern", "Membran", "Plasma"].enumerated().map { i, w in
            RecognizedWord(text: w, rect: NormalizedRect(x: 0.1 + 0.2 * Double(i), y: 0.1, width: 0.15, height: 0.04))
        }
        let line = RecognizedLine(
            text: "Zelle Kern Membran Plasma", rect: NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.04),
            words: words, order: 0)
        func auto(_ i: Int) -> RecognizedHighlight {
            RecognizedHighlight(
                text: words[i].text, kind: .highlighter, color: yellow, rect: words[i].rect,
                suggestedMeaning: .term, source: .goodnotesShape, words: [WordReference(lineID: line.id, wordIndex: i)])
        }
        let meaningChanged = auto(0), colorChanged = auto(1)
        let result = DigitizationResult(
            lines: [line], highlights: [meaningChanged, colorChanged],
            metadata: RecognitionMetadata(method: .vision, osVersion: "t", deviceModel: "t"),
            originalMarkdown: "", pageSize: PageSize(width: 100, height: 100))
        try repo.saveDigitization(result, for: source)
        #expect(repo.userSetMeaningIDs(for: source).isEmpty)

        try repo.setHighlightMeaning(nil, id: meaningChanged.id, in: source)
        try repo.setHighlightColor(.black, id: colorChanged.id, in: source)
        let withMeaning = try repo.addHighlight(
            in: source, words: [WordReference(lineID: line.id, wordIndex: 2)], kind: .bold, meaning: .rule)
        try repo.addHighlight(in: source, words: [WordReference(lineID: line.id, wordIndex: 3)], kind: .bold)
        #expect(repo.userSetMeaningIDs(for: source) == [meaningChanged.id, withMeaning.id])
    }
}

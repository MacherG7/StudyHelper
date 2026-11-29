import Foundation
import SwiftData
import StudyCore
import Testing

@testable import StudyData

private let rectMetadata = RecognitionMetadata(method: .vision, osVersion: "test", deviceModel: "test")
private let rectPageSize = PageSize(width: 595, height: 842)

/// A line whose words are 0.09 wide, 0.1 apart, starting at x = 0.1 (shifted by `dx`).
private func rectLine(_ text: String, y: Double, order: Int, dx: Double = 0, id: UUID = UUID()) -> RecognizedLine {
    let words = text.split(separator: " ").enumerated().map { i, w in
        RecognizedWord(
            text: String(w), rect: NormalizedRect(x: 0.1 + dx + 0.1 * Double(i), y: y, width: 0.09, height: 0.04))
    }
    return RecognizedLine(
        id: id, text: text, rect: NormalizedRect(x: 0.1 + dx, y: y, width: 0.8, height: 0.04),
        words: words, order: order)
}

private func rectResult(_ lines: [RecognizedLine], highlights: [RecognizedHighlight] = []) -> DigitizationResult {
    DigitizationResult(
        lines: lines, highlights: highlights, metadata: rectMetadata,
        originalMarkdown: OriginalTextMarkdown.build(lines: lines, highlights: highlights), pageSize: rectPageSize)
}

@MainActor
private func makeRectSource() throws -> (StudyRepository, Source, ModelContainer) {
    let container = try ModelContainerFactory.makeContainer(inMemory: true)
    let repo = StudyRepository(container: container)
    let subject = try repo.createSubject(name: "Biologie")
    let batch = try repo.createBatch(
        in: subject, kind: .photo, pages: [SourceInput(imageData: Data([1, 2, 3]), pageSize: rectPageSize)])
    return (repo, batch.sources[0], container)
}

@MainActor
private func reRecognizeRect(_ repo: StudyRepository, _ source: Source, _ result: DigitizationResult) throws {
    try repo.prepareReRecognition(for: [source])
    try repo.saveDigitization(result, for: source)
}

@MainActor
@Suite("Hervorhebungen verschieben")
struct HighlightRectTests {
    /// Frame around words 2 and 3 ("teilt sich") of a line at y = 0.1.
    private let movedRect = NormalizedRect(x: 0.3, y: 0.1, width: 0.19, height: 0.04)

    @Test("Automatische Hervorhebung verschieben: Wörter neu zugeordnet, Schlüssel bleibt der alte Rahmen")
    func moveAutomatic() throws {
        let (repo, source, _) = try makeRectSource()
        let l = rectLine("Die Zelle teilt sich", y: 0.1, order: 0)
        let h = RecognizedHighlight(
            text: "Zelle", kind: .highlighter, rect: l.words[1].rect, status: .uncertain,
            source: .goodnotesAnnotation, words: [WordReference(lineID: l.id, wordIndex: 1)])
        try repo.saveDigitization(rectResult([l], highlights: [h]), for: source)

        try repo.setHighlightRect(movedRect, id: h.id, in: source)
        let moved = try #require(source.currentDigitization?.highlights.first)
        #expect(moved.rect == movedRect)
        #expect(moved.text == "teilt sich")
        #expect(moved.words == [WordReference(lineID: l.id, wordIndex: 2), WordReference(lineID: l.id, wordIndex: 3)])
        #expect(moved.source == .user)
        #expect(moved.status == .confident)

        let record = try #require(source.highlightCorrections.first)
        let value = try record.decodedValue()
        #expect(source.highlightCorrections.count == 1)
        #expect(value.action == .modify)
        #expect(value.changedFields == [.rect])
        #expect(value.rect == l.words[1].rect)
        #expect(value.newRect == movedRect)
        #expect(value.text == "Zelle")

        // Moving again and changing the kind keeps the automatic frame as the key.
        let again = NormalizedRect(x: 0.2, y: 0.1, width: 0.29, height: 0.04)
        try repo.setHighlightRect(again, id: h.id, in: source)
        try repo.setHighlightKind(.underline, id: h.id, in: source)
        let updated = try record.decodedValue()
        #expect(updated.rect == l.words[1].rect)
        #expect(updated.newRect == again)
        #expect(Set(updated.changedFields) == [.rect, .kind])
        #expect(source.currentDigitization?.highlights.first?.text == "Zelle teilt sich")
    }

    @Test("Verschoben, dann neu erkannt mit leicht versetztem Rahmen: die Position bleibt (geändert)")
    func modifySurvivesReRecognition() throws {
        let (repo, source, _) = try makeRectSource()
        let l = rectLine("Die Zelle teilt sich", y: 0.1, order: 0)
        let h = RecognizedHighlight(
            text: "Zelle", kind: .highlighter, rect: l.words[1].rect, source: .goodnotesAnnotation,
            words: [WordReference(lineID: l.id, wordIndex: 1)])
        try repo.saveDigitization(rectResult([l], highlights: [h]), for: source)
        try repo.setHighlightRect(movedRect, id: h.id, in: source)

        // New recognition: everything about 0.005 to the right, a new highlight id.
        let l2 = rectLine("Die Zelle teilt sich", y: 0.1, order: 0, dx: 0.005)
        let h2 = RecognizedHighlight(
            text: "Zelle", kind: .highlighter, rect: l2.words[1].rect, source: .goodnotesAnnotation,
            words: [WordReference(lineID: l2.id, wordIndex: 1)])
        try reRecognizeRect(repo, source, rectResult([l2], highlights: [h2]))

        let highlights = try #require(source.currentDigitization?.highlights)
        #expect(highlights.count == 1)
        let kept = try #require(highlights.first)
        #expect(kept.rect == movedRect)
        #expect(kept.text == "teilt sich")
        let lineID = try #require(source.currentDigitization?.lines.first?.id)
        #expect(kept.words == [WordReference(lineID: lineID, wordIndex: 2), WordReference(lineID: lineID, wordIndex: 3)])
        #expect(source.highlightCorrections.allSatisfy { !$0.isUnmatched })
        // The key was not moved.
        #expect(try source.highlightCorrections.first?.decodedValue().rect == l.words[1].rect)
    }

    @Test("Hinzugefügte Hervorhebung verschieben: der neue Rahmen ersetzt rect und bleibt beim Neu-Erkennen")
    func addSurvivesReRecognition() throws {
        let (repo, source, _) = try makeRectSource()
        let l = rectLine("Die Zelle teilt sich", y: 0.1, order: 0)
        try repo.saveDigitization(rectResult([l]), for: source)
        let added = try repo.addHighlight(
            in: source, words: [WordReference(lineID: l.id, wordIndex: 0)], kind: .highlighter, meaning: .important)

        try repo.setHighlightRect(movedRect, id: added.id, in: source)
        let record = try #require(source.highlightCorrections.first)
        let value = try record.decodedValue()
        #expect(value.action == .add)
        #expect(value.rect == movedRect)
        #expect(value.newRect == nil)
        #expect(value.text == "teilt sich")
        #expect(value.meaning == .important)

        let l2 = rectLine("Die Zelle teilt sich", y: 0.1, order: 0, dx: 0.005)
        try reRecognizeRect(repo, source, rectResult([l2]))
        let kept = try #require(source.currentDigitization?.highlights.first)
        #expect(kept.id == added.id)
        #expect(kept.rect == movedRect)
        #expect(kept.text == "teilt sich")
        #expect(kept.words.map(\.wordIndex) == [2, 3])
    }

    @Test("Ein Rahmen ohne Wörter wird abgelehnt und ändert nichts")
    func emptyFrameRejected() throws {
        let (repo, source, _) = try makeRectSource()
        let l = rectLine("Die Zelle", y: 0.1, order: 0)
        let h = RecognizedHighlight(
            text: "Zelle", kind: .underline, rect: l.words[1].rect, source: .goodnotesShape,
            words: [WordReference(lineID: l.id, wordIndex: 1)])
        try repo.saveDigitization(rectResult([l], highlights: [h]), for: source)
        #expect(throws: StudyDataError.noWordsSelected) {
            try repo.setHighlightRect(NormalizedRect(x: 0.5, y: 0.7, width: 0.1, height: 0.04), id: h.id, in: source)
        }
        #expect(source.currentDigitization?.highlights.first?.rect == l.words[1].rect)
        #expect(source.highlightCorrections.isEmpty)
    }
}

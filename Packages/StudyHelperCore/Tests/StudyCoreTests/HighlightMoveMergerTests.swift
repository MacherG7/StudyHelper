import Foundation
import Testing

@testable import StudyCore

private func wordLine(_ text: String, y: Double, dx: Double = 0) -> RecognizedLine {
    let words = text.split(separator: " ").enumerated().map { i, w in
        RecognizedWord(text: String(w), rect: NormalizedRect(x: 0.1 + dx + 0.1 * Double(i), y: y, width: 0.09, height: 0.04))
    }
    return RecognizedLine(
        text: text, rect: NormalizedRect(x: 0.1 + dx, y: y, width: 0.8, height: 0.04), words: words, order: 0)
}

@Suite("Hervorhebungs-Korrektur: Position")
struct HighlightMoveMergerTests {
    private let moved = NormalizedRect(x: 0.3, y: 0.1, width: 0.19, height: 0.04)

    @Test("Geändert: rect ist der Schlüssel, newRect wird nach dem Abgleich angewandt, Wörter neu zugeordnet")
    func modifyAppliesNewRect() {
        let line = wordLine("Die Zelle teilt sich", y: 0.1, dx: 0.004)
        let automatic = RecognizedHighlight(
            text: "Zelle", kind: .highlighter, rect: line.words[1].rect, status: .uncertain,
            source: .goodnotesAnnotation, words: [WordReference(lineID: line.id, wordIndex: 1)])
        let correction = HighlightCorrectionValue(
            action: .modify, rect: NormalizedRect(x: 0.2, y: 0.1, width: 0.09, height: 0.04), text: "Zelle",
            originalKind: .highlighter, changedFields: [.rect], newRect: moved)
        let outcome = HighlightCorrectionMerger.apply([correction], to: [automatic], lines: [line])
        #expect(outcome.unmatchedIndices.isEmpty)
        let h = outcome.highlights[0]
        #expect(h.rect == moved)
        #expect(h.text == "teilt sich")
        #expect(h.words.map(\.wordIndex) == [2, 3])
        #expect(h.kind == .highlighter)
        #expect(h.source == .user)
        #expect(h.correctionID == correction.id)
    }

    @Test("Geändert ohne newRect: Position bleibt die automatische")
    func modifyWithoutNewRect() {
        let line = wordLine("Die Zelle", y: 0.1)
        let automatic = RecognizedHighlight(
            text: "Zelle", kind: .underline, rect: line.words[1].rect, source: .goodnotesShape,
            words: [WordReference(lineID: line.id, wordIndex: 1)])
        let correction = HighlightCorrectionValue(
            action: .modify, rect: line.words[1].rect, text: "Zelle", originalKind: .underline,
            changedFields: [.rect, .kind], kind: .boxed)
        let h = HighlightCorrectionMerger.apply([correction], to: [automatic], lines: [line]).highlights[0]
        #expect(h.rect == line.words[1].rect)
        #expect(h.kind == .boxed)
        #expect(h.text == "Zelle")
    }

    @Test("Hinzugefügt: Wörter kommen aus rect (≥ 50 % Abdeckung)")
    func addUsesRect() {
        let line = wordLine("Die Zelle teilt sich", y: 0.1, dx: 0.005)
        let correction = HighlightCorrectionValue(
            action: .add, rect: moved, text: "teilt sich", changedFields: [.kind, .color, .meaning], kind: .highlighter)
        let h = HighlightCorrectionMerger.apply([correction], to: [], lines: [line]).highlights[0]
        #expect(h.rect == moved)
        #expect(h.text == "teilt sich")
        #expect(h.words.map(\.wordIndex) == [2, 3])
    }

    @Test("Wortsuche: halb abgedeckte Wörter zählen, knapp angeschnittene nicht")
    func wordCoverage() {
        let line = wordLine("a b c", y: 0.1)
        // Covers word 0 fully, word 1 to 0.05/0.09 (> 50 %), word 2 not at all.
        let rect = NormalizedRect(x: 0.1, y: 0.1, width: 0.15, height: 0.04)
        let found = HighlightCorrectionMerger.words(in: rect, lines: [line])
        #expect(found.references.map(\.wordIndex) == [0, 1])
        #expect(found.text == "a b")
        let narrow = NormalizedRect(x: 0.1, y: 0.1, width: 0.13, height: 0.04)
        #expect(HighlightCorrectionMerger.words(in: narrow, lines: [line]).text == "a")
    }

    @Test("Verschieben auf eine Stelle ohne Wörter behält Wörter und Text")
    func moveWithoutWords() {
        let line = wordLine("Die Zelle", y: 0.1)
        var h = RecognizedHighlight(
            text: "Zelle", kind: .underline, rect: line.words[1].rect, source: .goodnotesShape,
            words: [WordReference(lineID: line.id, wordIndex: 1)])
        let empty = NormalizedRect(x: 0.5, y: 0.8, width: 0.1, height: 0.04)
        HighlightCorrectionMerger.move(&h, to: empty, lines: [line])
        #expect(h.rect == empty)
        #expect(h.text == "Zelle")
        #expect(h.words.count == 1)
    }
}

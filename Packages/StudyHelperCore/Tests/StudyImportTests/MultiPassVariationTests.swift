import Foundation
import StudyCore
import Testing
@testable import StudyImport

@Suite("Mehrfacherkennung: weniger Fehlalarme")
struct MultiPassVariationTests {
    private func word(_ text: String, x: Double, width: Double = 0.1) -> RecognizedWord {
        RecognizedWord(text: text, rect: NormalizedRect(x: x, y: 0.1, width: width, height: 0.03))
    }

    private func line(_ words: [RecognizedWord]) -> RecognizedLine {
        RecognizedLine(text: words.map(\.text).joined(separator: " "), rect: NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.03), words: words)
    }

    private func flagged(first: [RecognizedWord], second: [RecognizedWord]) -> [String] {
        let result = LineMerging.markVariation(first: [line(first)], second: [line(second)])
        return result.lines[0].words.filter { $0.reviewReasons.contains(.variesBetweenPasses) }.map(\.text)
    }

    @Test("Verschobener oder kleinerer Rahmen bei gleichem Text ist stabil")
    func shiftedBoxIsStable() {
        let first = [word("Chlorophyll", x: 0.1, width: 0.2), word("grün", x: 0.35)]
        let second = [word("Chlorophyll", x: 0.15, width: 0.1), word("grün", x: 0.37, width: 0.06)]
        #expect(flagged(first: first, second: second).isEmpty)
    }

    @Test("Anders getrennte Wörter (zwei statt eins und umgekehrt) sind stabil")
    func splitAndJoinedWords() {
        let joined = [word("Bodenschätze", x: 0.1, width: 0.25)]
        let split = [word("Boden", x: 0.1, width: 0.1), word("schätze", x: 0.22, width: 0.13)]
        #expect(flagged(first: joined, second: split).isEmpty)
        #expect(flagged(first: split, second: joined).isEmpty)
    }

    @Test("Ein Wort ohne Gegenstück im zweiten Durchlauf bleibt unmarkiert, gleich wie lang")
    func missingWordIsNoEvidence() {
        let first = [word("baut", x: 0.1), word("ab", x: 0.25, width: 0.03), word("Bodenschätze", x: 0.3, width: 0.2)]
        let second = [word("baut", x: 0.1)]
        #expect(flagged(first: first, second: second).isEmpty)
    }

    @Test("Anders gelesenes Wort bleibt markiert, auch ein kurzes, und die zweite Lesung wird gespeichert")
    func differentReadingStaysMarked() {
        let first = [word("Das", x: 0.1), word("grüne", x: 0.25)]
        let second = [word("Dos", x: 0.1), word("grune", x: 0.25)]
        #expect(flagged(first: first, second: second) == ["Das", "grüne"])
        let marked = LineMerging.markVariation(first: [line(first)], second: [line(second)])
        #expect(marked.lines[0].words.map(\.secondReading) == ["Dos", "grune"])
        #expect(marked.lines[0].words.map(\.text) == ["Das", "grüne"], "der Text des ersten Durchlaufs bleibt")
        #expect(marked.variedWords == 2)
    }

    @Test("Eine ganz andere Lesung am ähnlichen Ort ist keine Lesung des Wortes")
    func farReadingIsIgnored() {
        let first = [word("Klima", x: 0.1)]
        let second = [word("Boden", x: 0.1)]
        #expect(flagged(first: first, second: second).isEmpty)
    }

    @Test("Nur ein anhängendes Symbol oder Satzzeichen unterscheidet die Lesungen: dasselbe Wort")
    func symbolOnlyDifferenceIsSameWord() {
        #expect(flagged(first: [word("Summe=", x: 0.1)], second: [word("Summe", x: 0.1)]).isEmpty)
        #expect(flagged(first: [word("Boden", x: 0.1)], second: [word("Boden→", x: 0.1)]).isEmpty)
        #expect(flagged(first: [word("Wasser+", x: 0.1)], second: [word("Wasser", x: 0.1)]).isEmpty)
    }

    @Test("Ein Stück eines anders getrennten Wortes ist keine zweite Lesung")
    func pieceOfWordIsIgnored() {
        let first = [word("Bodenschätze", x: 0.1, width: 0.25)]
        let second = [word("schätze", x: 0.22, width: 0.13)]
        #expect(flagged(first: first, second: second).isEmpty)
    }

    @Test("Anders getrennt und anders gelesen: die zusammengesetzte Lesung ist die zweite Lesung")
    func joinedReading() {
        let first = [word("Bodenschätze", x: 0.1, width: 0.25)]
        let second = [word("Boden", x: 0.1, width: 0.1), word("schatze", x: 0.22, width: 0.13)]
        let marked = LineMerging.markVariation(first: [line(first)], second: [line(second)])
        #expect(marked.lines[0].words[0].secondReading == "Bodenschatze")
    }

    @Test("Ohne Abweichung bleibt das Wort unverändert, auch im gespeicherten Format")
    func untouchedWordKeepsItsFormat() throws {
        let first = [word("Chlorophyll", x: 0.1, width: 0.2)]
        let marked = LineMerging.markVariation(first: [line(first)], second: [line(first)])
        #expect(marked.lines[0].words[0] == first[0])
        let json = String(decoding: try JSONEncoder().encode(marked.lines[0].words[0]), as: UTF8.self)
        #expect(!json.contains("secondReading"))
    }
}

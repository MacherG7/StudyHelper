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

    @Test("Ein kurzes Wort ohne Gegenstück im zweiten Durchlauf bleibt unmarkiert, ein langes wird markiert")
    func tinyWordMissing() {
        let first = [word("baut", x: 0.1), word("ab", x: 0.25, width: 0.03), word("Bodenschätze", x: 0.3, width: 0.2)]
        let second = [word("baut", x: 0.1)]
        #expect(flagged(first: first, second: second) == ["Bodenschätze"])
    }

    @Test("Anders gelesenes Wort bleibt markiert, auch ein kurzes")
    func differentReadingStaysMarked() {
        let first = [word("Das", x: 0.1), word("grüne", x: 0.25)]
        let second = [word("Dos", x: 0.1), word("grune", x: 0.25)]
        #expect(flagged(first: first, second: second) == ["Das", "grüne"])
    }
}

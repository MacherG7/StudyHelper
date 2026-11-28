import Foundation
import StudyCore
import Testing
@testable import StudyImport

@Suite("Goodnotes: einzelne unterstrichene Wörter")
struct GoodnotesSingleWordUnderlineTests {
    /// One line "Das ist gut" (y 100…120 pt from the top) on a 400 × 600 pt page.
    private func fixture(strokes: [InkStroke]) -> (GoodnotesPage, [RecognizedLine]) {
        func word(_ text: String, x0: Double, x1: Double) -> RecognizedWord {
            RecognizedWord(text: text, rect: NormalizedRect(x: x0 / 400, y: 100.0 / 600, width: (x1 - x0) / 400, height: 20.0 / 600))
        }
        let words = [word("Das", x0: 50, x1: 80), word("ist", x0: 90, x1: 105), word("gut", x0: 115, x1: 145)]
        let line = RecognizedLine(
            text: "Das ist gut", rect: NormalizedRect(x: 50.0 / 400, y: 100.0 / 600, width: 95.0 / 400, height: 20.0 / 600),
            words: words)
        return (GoodnotesPage(index: 0, size: PageSize(width: 400, height: 600), strokes: strokes), [line])
    }

    /// Straight pen stroke; `y` is measured from the top, the PDF space has its origin at the bottom.
    private func stroke(x0: Double, x1: Double, y: Double) -> InkStroke {
        InkStroke(
            points: [PDFPoint(x: x0, y: 600 - y), PDFPoint(x: (x0 + x1) / 2, y: 600 - y), PDFPoint(x: x1, y: 600 - y)],
            color: RGBColor(red: 0, green: 0, blue: 0), width: 1.5)
    }

    @Test("Kurzes Wort mit kurzem Strich darunter wird als unsichere Unterstreichung erkannt")
    func shortWordUnderlined() {
        let (page, lines) = fixture(strokes: [stroke(x0: 89, x1: 106, y: 124)])
        let found = GoodnotesEmphasisDetection.detect(page: page, lines: lines).filter { $0.kind == .underline }
        #expect(found.count == 1)
        #expect(found.first?.text == "ist")
        #expect(found.first?.words == [WordReference(lineID: lines[0].id, wordIndex: 1)])
        #expect(found.first?.status == .uncertain)
    }

    @Test("Kurzer Strich mitten im Wort (Bindestrich, Querstrich) ist keine Unterstreichung")
    func shortDashInsideWord() {
        let (page, lines) = fixture(strokes: [stroke(x0: 89, x1: 106, y: 110)])
        #expect(GoodnotesEmphasisDetection.detect(page: page, lines: lines).filter { $0.kind == .underline }.isEmpty)
    }

    @Test("Kurzer Strich, der zwei Wörter berührt, ist keine Einwort-Unterstreichung")
    func shortStrokeBetweenWords() {
        let (page, lines) = fixture(strokes: [stroke(x0: 100, x1: 118, y: 124)])
        #expect(GoodnotesEmphasisDetection.detect(page: page, lines: lines).filter { $0.kind == .underline }.isEmpty)
    }
}

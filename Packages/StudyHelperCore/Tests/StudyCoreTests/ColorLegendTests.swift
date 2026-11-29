import Foundation
import Testing

@testable import StudyCore

@Suite("Farblegende abgleichen")
struct ColorLegendTests {
    private let yellow = RGBColor(hex: "#FFEB3B")!
    private let orange = RGBColor(hex: "#FF9800")!
    private let red = RGBColor(hex: "#D32F2F")!
    private let pink = RGBColor(hex: "#F06292")!
    private let green = RGBColor(hex: "#4CAF50")!
    private let blue = RGBColor(hex: "#1976D2")!
    private let rect = NormalizedRect(x: 0.1, y: 0.1, width: 0.3, height: 0.04)

    private func highlight(
        _ text: String = "Wort", kind: HighlightKind, color: RGBColor?, meaning: HighlightMeaning? = nil,
        words: Int = 1
    ) -> RecognizedHighlight {
        let line = UUID()
        return RecognizedHighlight(
            text: text, kind: kind, color: color, rect: rect, suggestedMeaning: meaning, source: .goodnotesAnnotation,
            words: (0..<words).map { WordReference(lineID: line, wordIndex: $0) })
    }

    private func resolved(
        _ h: RecognizedHighlight, _ legend: ColorLegend?, userSet: Bool, wholeLine: Bool = true
    ) -> (HighlightMeaning?, MeaningSource) {
        let r = h.resolvedMeaningWithSource(legend: legend, userSet: userSet, coversWholeLine: wholeLine)
        return (r.meaning, r.source)
    }

    // MARK: match

    @Test("Gleiche und ähnliche Farbe passen, Toleranz trennt Gelb von Orange und Rot von Rosa")
    func tolerance() {
        let legend = ColorLegend(entries: [
            .init(color: yellow, scope: .highlighter, meaning: .term),
            .init(color: red, scope: .pen, meaning: .important),
        ])
        #expect(legend.match(highlight(kind: .highlighter, color: yellow))?.meaning == .term)
        // A slightly different yellow (scan, blending) still matches.
        let scanned = RGBColor(red: 0.97, green: 0.9, blue: 0.3)
        #expect(yellow.perceptualDistance(to: scanned) <= ColorLegend.tolerance)
        #expect(legend.match(highlight(kind: .highlighter, color: scanned))?.meaning == .term)
        // Neighboring palette colors stay apart.
        #expect(yellow.perceptualDistance(to: orange) > ColorLegend.tolerance)
        #expect(red.perceptualDistance(to: pink) > ColorLegend.tolerance)
        #expect(legend.match(highlight(kind: .highlighter, color: orange)) == nil)
        #expect(legend.match(highlight(kind: .coloredPen, color: pink)) == nil)
        #expect(legend.match(highlight(kind: .coloredPen, color: green)) == nil)
    }

    @Test("Geltung: Stift nur für farbigen Stift, Textmarker nur für Textmarker, beides für beide")
    func scope() {
        let penOnly = ColorLegend(entries: [.init(color: blue, scope: .pen, meaning: .definition)])
        #expect(penOnly.match(highlight(kind: .coloredPen, color: blue))?.meaning == .definition)
        #expect(penOnly.match(highlight(kind: .highlighter, color: blue)) == nil)

        let markerOnly = ColorLegend(entries: [.init(color: blue, scope: .highlighter, meaning: .rule)])
        #expect(markerOnly.match(highlight(kind: .highlighter, color: blue))?.meaning == .rule)
        #expect(markerOnly.match(highlight(kind: .coloredPen, color: blue)) == nil)

        let both = ColorLegend(entries: [.init(color: blue, scope: .both, meaning: .formula)])
        #expect(both.match(highlight(kind: .highlighter, color: blue))?.meaning == .formula)
        #expect(both.match(highlight(kind: .coloredPen, color: blue))?.meaning == .formula)
    }

    @Test("Unterstreichung, Fett, Rahmen, Kreis und Großbuchstaben bekommen nie eine Bedeutung aus der Legende")
    func neverOtherKinds() {
        let legend = ColorLegend(entries: [.init(color: red, scope: .both, meaning: .heading)])
        for kind in [HighlightKind.underline, .doubleUnderline, .bold, .boxed, .circled, .uppercase] {
            let h = highlight(kind: kind, color: red)
            #expect(legend.match(h) == nil)
            let r = resolved(h, legend, userSet: false)
            #expect(r.0 == nil)
            #expect(r.1 == .guess)
        }
        // Without a color nothing matches either.
        #expect(legend.match(highlight(kind: .coloredPen, color: nil)) == nil)
    }

    @Test("Bei mehreren passenden Einträgen gewinnt die nächste Farbe")
    func nearestWins() {
        let legend = ColorLegend(entries: [
            .init(color: RGBColor(red: 1, green: 0.95, blue: 0.4), scope: .both, meaning: .term),
            .init(color: RGBColor(red: 0.99, green: 0.9, blue: 0.25), scope: .highlighter, meaning: .important),
        ])
        let h = highlight(kind: .highlighter, color: RGBColor(red: 0.99, green: 0.9, blue: 0.26))
        #expect(legend.match(h)?.meaning == .important)
    }

    // MARK: Precedence

    @Test("Rangfolge: eigene Bedeutung vor Legende vor Vermutung")
    func precedence() {
        let legend = ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)])
        let h = highlight(kind: .highlighter, color: yellow, meaning: .important)
        var r = resolved(h, legend, userSet: false)
        #expect(r.0 == .term && r.1 == .legend)
        r = resolved(h, legend, userSet: true)
        #expect(r.0 == .important && r.1 == .user)
        r = resolved(h, nil, userSet: false)
        #expect(r.0 == .important && r.1 == .guess)
        r = resolved(h, ColorLegend(), userSet: false)
        #expect(r.0 == .important && r.1 == .guess)
    }

    @Test("„Offen“ vom Nutzer schlägt die Legende")
    func userOpenBeatsLegend() {
        let legend = ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)])
        let h = highlight(kind: .highlighter, color: yellow, meaning: nil)
        let r = resolved(h, legend, userSet: true)
        #expect(r.0 == nil)
        #expect(r.1 == .user)
        #expect(h.resolvedMeaning(legend: legend, userSet: false) == .term)
    }

    @Test("Überschrift per Stift nur, wenn die ganze Zeile hervorgehoben ist")
    func penHeadingWholeLine() {
        let legend = ColorLegend(entries: [.init(color: red, scope: .both, meaning: .heading)])
        let pen = highlight(kind: .coloredPen, color: red, meaning: .important)
        var r = resolved(pen, legend, userSet: false, wholeLine: true)
        #expect(r.0 == .heading && r.1 == .legend)
        // Part of a line: the guess stays.
        r = resolved(pen, legend, userSet: false, wholeLine: false)
        #expect(r.0 == .important && r.1 == .guess)
        // The highlighter is not affected by the whole-line rule.
        let marker = highlight(kind: .highlighter, color: red)
        #expect(marker.resolvedMeaning(legend: legend, userSet: false, coversWholeLine: false) == .heading)
    }

    // MARK: Suggestions

    @Test("Vorschläge: nach Farbe und Art gruppiert, gezählt, höchstens drei Beispiele, nach Anzahl sortiert")
    func suggestions() {
        let highlights = [
            highlight("Zelle", kind: .highlighter, color: yellow),
            highlight("Kern", kind: .highlighter, color: RGBColor(red: 0.98, green: 0.91, blue: 0.27)),
            highlight("Membran", kind: .highlighter, color: yellow),
            highlight("Zelle", kind: .highlighter, color: yellow),
            highlight("Plasma", kind: .highlighter, color: yellow),
            highlight("Achtung", kind: .coloredPen, color: red),
            highlight("Merke", kind: .coloredPen, color: red),
            highlight("Grün", kind: .highlighter, color: green),
            highlight("unterstrichen", kind: .underline, color: red),
            highlight("ohne Farbe", kind: .highlighter, color: nil),
        ]
        let result = ColorLegend.suggestions(from: highlights, wordCount: 100)
        #expect(result.count == 3)
        #expect(result[0].scope == .highlighter)
        #expect(result[0].count == 5)
        #expect(result[0].examples == ["Zelle", "Kern", "Membran"])
        #expect(result[1].scope == .pen)
        #expect(result[1].count == 2)
        #expect(result[2].count == 1)
        #expect(result.allSatisfy { $0.scope != .both })
    }

    @Test("Gleiche Farbe als Stift und als Textmarker sind getrennte Vorschläge")
    func suggestionsPerKind() {
        let result = ColorLegend.suggestions(
            from: [highlight(kind: .coloredPen, color: blue), highlight(kind: .highlighter, color: blue)], wordCount: 50)
        #expect(Set(result.map(\.scope)) == [.pen, .highlighter])
    }

    @Test("Die Schreibfarbe (über 40 % der Wörter) wird nicht vorgeschlagen")
    func writingColorExcluded() {
        // Blue pen covers 45 of 100 words: the writing color. Red pen 5 words: a highlight color.
        let highlights = [
            highlight("Text", kind: .coloredPen, color: blue, words: 30),
            highlight("mehr Text", kind: .coloredPen, color: blue, words: 15),
            highlight("Wichtig", kind: .coloredPen, color: red, words: 5),
        ]
        let result = ColorLegend.suggestions(from: highlights, wordCount: 100)
        #expect(result.count == 1)
        #expect(result.first?.color == red)
        // A highlighter is never treated as the writing color.
        let marker = ColorLegend.suggestions(
            from: [highlight(kind: .highlighter, color: yellow, words: 80)], wordCount: 100)
        #expect(marker.count == 1)
    }
}

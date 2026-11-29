import Foundation
import StudyCore
import StudyData
import SwiftData
import Testing
@testable import StudyHelper

/// Phase 3c-1: the color legend where the app shows or uses a highlight's meaning.
@Suite("Farblegende in der App: Beschriftungen, Themen-Vorschläge, Abschnitt im Fach")
@MainActor
struct ColorLegendAppTests {
    private let yellow = RGBColor(hex: "#FFEB3B")!
    private let red = RGBColor(hex: "#D32F2F")!

    private func line(_ text: String, order: Int = 0) -> RecognizedLine {
        let rect = NormalizedRect(x: 0.1, y: 0.1 + 0.1 * Double(order), width: 0.6, height: 0.05)
        let parts = text.split(separator: " ").map(String.init)
        let width = rect.width / Double(parts.count)
        let words = parts.enumerated().map { i, part in
            RecognizedWord(text: part, rect: NormalizedRect(x: rect.x + Double(i) * width, y: rect.y, width: width * 0.9, height: rect.height))
        }
        return RecognizedLine(text: text, rect: rect, words: words, order: order)
    }

    private func highlight(
        _ text: String, kind: HighlightKind, color: RGBColor?, meaning: HighlightMeaning? = nil,
        in l: RecognizedLine, words: [Int]
    ) -> RecognizedHighlight {
        RecognizedHighlight(
            text: text, kind: kind, color: color, rect: l.rect, suggestedMeaning: meaning, source: .goodnotesAnnotation,
            words: words.map { WordReference(lineID: l.id, wordIndex: $0) })
    }

    @Test("Beschriftung und VoiceOver zeigen die Bedeutung aus der Legende")
    func descriptionsUseLegend() {
        let l = line("Ort: Chloroplasten")
        let h = highlight("Chloroplasten", kind: .highlighter, color: yellow, meaning: .important, in: l, words: [1])
        let resolver = HighlightMeaningResolver(
            legend: ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]),
            userSetIDs: [], lines: [l])
        #expect(h.visibleDescription == "Textmarker · Wichtig")
        #expect(h.visibleDescription(resolver) == "Textmarker · Fachbegriff")
        #expect(h.spokenDescription(resolver).hasSuffix("Fachbegriff"))
        #expect(l.spokenLabel(highlights: [h], meanings: resolver).contains("Chloroplasten, Textmarker, gelb, Fachbegriff"))
        // A meaning the user chose wins.
        let own = HighlightMeaningResolver(legend: resolver.legend, userSetIDs: [h.id], lines: [l])
        #expect(h.visibleDescription(own) == "Textmarker · Wichtig")
    }

    @Test("Themen-Vorschläge folgen der Legende, eigene Wahl und Unterstreichung bleiben")
    func suggestionsUseLegend() {
        let l = line("Ort: Chloroplasten Stroma", order: 0)
        let term = highlight("Chloroplasten", kind: .highlighter, color: yellow, meaning: .important, in: l, words: [1])
        let chosen = highlight("Stroma", kind: .highlighter, color: yellow, meaning: .important, in: l, words: [2])
        let underline = highlight("Ort", kind: .underline, color: yellow, in: l, words: [0])
        let resolver = HighlightMeaningResolver(
            legend: ColorLegend(entries: [.init(color: yellow, scope: .both, meaning: .term)]),
            userSetIDs: [chosen.id], lines: [l])
        let result = HighlightSuggestions.make(
            lines: [l], highlights: [underline, term, chosen], sourceID: UUID(), digitizationID: UUID(),
            digitizationVersion: 1, meanings: resolver)
        let roles = Dictionary(uniqueKeysWithValues: result.map { ($0.text, $0.role) })
        #expect(roles["Chloroplasten"] == .term)
        #expect(roles["Stroma"] == .statement)
        #expect(roles["Ort"] == .open)
        // Without a legend the guesses stay.
        let plain = HighlightSuggestions.make(
            lines: [l], highlights: [term], sourceID: UUID(), digitizationID: UUID(), digitizationVersion: 1)
        #expect(plain.first?.role == .statement)
    }

    @Test("Überschrift per Stift nur, wenn er die ganze Zeile abdeckt")
    func penHeadingNeedsWholeLine() {
        let l = line("Die Zelle")
        let whole = highlight("Die Zelle", kind: .coloredPen, color: red, in: l, words: [0, 1])
        let part = highlight("Zelle", kind: .coloredPen, color: red, in: l, words: [1])
        #expect(HighlightMeaningResolver.coversWholeLine(whole, lines: [l]))
        #expect(!HighlightMeaningResolver.coversWholeLine(part, lines: [l]))
        let resolver = HighlightMeaningResolver(
            legend: ColorLegend(entries: [.init(color: red, scope: .pen, meaning: .heading)]), userSetIDs: [], lines: [l])
        #expect(resolver.meaning(for: whole) == .heading)
        #expect(resolver.meaning(for: part) == nil)
    }

    @Test("Bedeutung eines Vorschlags setzen, ändern und mit „Keine“ entfernen")
    func setMeaningForSuggestion() {
        let suggestion = ColorLegend.Suggestion(color: yellow, scope: .highlighter, count: 3, examples: ["Zelle"])
        var legend = ColorLegend()
        legend.setMeaning(.term, for: suggestion)
        #expect(legend.entries.count == 1)
        #expect(legend.entry(for: suggestion)?.meaning == .term)
        // A slightly different yellow still finds the same entry.
        let similar = ColorLegend.Suggestion(color: RGBColor(red: 0.97, green: 0.9, blue: 0.3), scope: .highlighter, count: 1, examples: [])
        legend.setMeaning(.definition, for: similar)
        #expect(legend.entries.count == 1)
        #expect(legend.entries.first?.meaning == .definition)
        // The pen of the same color is a different suggestion.
        let pen = ColorLegend.Suggestion(color: yellow, scope: .pen, count: 1, examples: [])
        #expect(legend.entry(for: pen) == nil)
        legend.setMeaning(nil, for: suggestion)
        #expect(legend.entries.isEmpty)
    }

    @Test("Legenden-Speicher liefert nach dem Setzen die neue Legende, die Seite die aufgelöste Bedeutung")
    func cacheAndResolverFromRepository() throws {
        let repository = StudyRepository(container: try ModelContainerFactory.makeContainer(inMemory: true))
        let subject = try repository.createSubject(name: "Biologie")
        let pageSize = PageSize(width: 600, height: 800)
        let batch = try repository.createBatch(
            in: subject, kind: .photo, pages: [SourceInput(imageData: Data([1]), pageSize: pageSize)])
        let source = try #require(batch.sortedSources.first)
        let l = line("Ort: Chloroplasten")
        let h = highlight("Chloroplasten", kind: .highlighter, color: yellow, meaning: .important, in: l, words: [1])
        try repository.saveDigitization(DigitizationResult(
            lines: [l], highlights: [h],
            metadata: RecognitionMetadata(method: .vision, osVersion: "Test", deviceModel: "Test"),
            originalMarkdown: OriginalTextMarkdown.build(lines: [l], highlights: [h]), pageSize: pageSize), for: source)

        let cache = ColorLegendCache()
        #expect(cache.legend(for: subject, repository: repository).entries.isEmpty)
        let meanings = HighlightMeaningsCache()
        #expect(meanings.resolver(for: source, lines: [l], repository: repository).legend == nil)

        try cache.set(ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]), for: subject, repository: repository)
        #expect(cache.legend(for: subject, repository: repository).entries.count == 1)
        #expect(repository.colorLegend(for: subject).entries.count == 1)

        try ColorLegendCache.shared.set(repository.colorLegend(for: subject), for: subject, repository: repository)
        let stored = try #require(source.currentDigitization?.highlights.first)
        let resolved = meanings.resolver(for: source, lines: [l], repository: repository).resolved(stored)
        #expect(resolved.meaning == .term && resolved.source == .legend)
        // The stored Markdown has no legend meaning.
        #expect(source.currentDigitization?.originalMarkdown.contains("Fachbegriff") == false)
    }
}

import Foundation
import StudyCore
import SwiftData
import Testing

@testable import StudyData

/// The legend together with stored highlight edits: which meanings count as chosen by the user.
@MainActor
@Suite("Farblegende und Korrekturen")
struct ColorLegendResolutionTests {
    private let yellow = RGBColor(hex: "#FFEB3B")!
    private let green = RGBColor(hex: "#4CAF50")!
    private let pageSize = PageSize(width: 595, height: 842)

    private struct Fixture {
        var repo: StudyRepository
        var subject: Subject
        var source: Source
        var lineID: UUID
    }

    /// One page with the line "Ort der Fotosynthese" and an automatic yellow highlighter on "Ort" (guess: Wichtig).
    private func makeFixture() throws -> Fixture {
        let repo = StudyRepository(container: try ModelContainerFactory.makeContainer(inMemory: true))
        let subject = try repo.createSubject(name: "Biologie")
        let batch = try repo.createBatch(
            in: subject, kind: .photo, pages: [SourceInput(imageData: Data([1]), pageSize: pageSize)])
        let source = try #require(batch.sortedSources.first)
        let text = "Ort der Fotosynthese"
        let words = text.split(separator: " ").enumerated().map { i, w in
            RecognizedWord(text: String(w), rect: NormalizedRect(x: 0.1 + 0.1 * Double(i), y: 0.1, width: 0.09, height: 0.04))
        }
        let line = RecognizedLine(text: text, rect: NormalizedRect(x: 0.1, y: 0.1, width: 0.8, height: 0.04), words: words)
        let highlight = RecognizedHighlight(
            text: "Ort", kind: .highlighter, color: yellow, rect: words[0].rect, suggestedMeaning: .important,
            source: .goodnotesAnnotation, words: [WordReference(lineID: line.id, wordIndex: 0)])
        let result = DigitizationResult(
            lines: [line], highlights: [highlight],
            metadata: RecognitionMetadata(method: .vision, osVersion: "test", deviceModel: "test"),
            originalMarkdown: OriginalTextMarkdown.build(lines: [line], highlights: [highlight]), pageSize: pageSize)
        try repo.saveDigitization(result, for: source)
        return Fixture(repo: repo, subject: subject, source: source, lineID: line.id)
    }

    private func meanings(_ f: Fixture) throws -> [String: (HighlightMeaning?, MeaningSource)] {
        let legend = f.repo.colorLegend(for: f.subject)
        let userSet = f.repo.userSetMeaningIDs(for: f.source)
        let highlights = try #require(f.source.currentDigitization).highlights
        var result: [String: (HighlightMeaning?, MeaningSource)] = [:]
        for h in highlights {
            let r = h.resolvedMeaningWithSource(legend: legend, userSet: userSet.contains(h.id))
            result[h.text] = (r.meaning, r.source)
        }
        return result
    }

    @Test("Die Legende gilt für automatische Hervorhebungen, das gespeicherte Markdown bleibt ohne Legende")
    func legendAppliesToAutomatic() throws {
        let f = try makeFixture()
        let markdownBefore = f.source.currentDigitization?.originalMarkdown
        try f.repo.setColorLegend(ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]), for: f.subject)
        let r = try #require(try meanings(f)["Ort"])
        #expect(r.0 == .term && r.1 == .legend)
        #expect(f.source.currentDigitization?.originalMarkdown == markdownBefore)
    }

    @Test("Eigene Bedeutung schlägt die Legende, auch „Offen“")
    func userMeaningBeatsLegend() throws {
        let f = try makeFixture()
        try f.repo.setColorLegend(ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]), for: f.subject)
        let id = try #require(f.source.currentDigitization?.highlights.first?.id)
        try f.repo.setHighlightMeaning(.definition, id: id, in: f.source)
        var r = try #require(try meanings(f)["Ort"])
        #expect(r.0 == .definition && r.1 == .user)

        let changedID = try #require(f.source.currentDigitization?.highlights.first?.id)
        try f.repo.setHighlightMeaning(nil, id: changedID, in: f.source)
        r = try #require(try meanings(f)["Ort"])
        #expect(r.0 == nil && r.1 == .user)
    }

    @Test("Direkt „Offen“ oder die vermutete Bedeutung zu wählen zählt als eigene Wahl")
    func choosingWithoutChangeCountsAsUserChoice() throws {
        let f = try makeFixture()
        try f.repo.setColorLegend(ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]), for: f.subject)
        // The guess is "Wichtig"; the legend shows "Fachbegriff". Picking "Wichtig" must win over the legend.
        let id = try #require(f.source.currentDigitization?.highlights.first?.id)
        try f.repo.setHighlightMeaning(.important, id: id, in: f.source)
        var r = try #require(try meanings(f)["Ort"])
        #expect(r.0 == .important && r.1 == .user)

        // Fresh page: "Offen" picked directly beats the legend.
        let g = try makeFixture()
        try g.repo.setColorLegend(ColorLegend(entries: [.init(color: yellow, scope: .highlighter, meaning: .term)]), for: g.subject)
        let other = try #require(g.source.currentDigitization?.highlights.first?.id)
        try g.repo.setHighlightMeaning(nil, id: other, in: g.source)
        r = try #require(try meanings(g)["Ort"])
        #expect(r.0 == nil && r.1 == .user)
    }

    @Test("Farbänderung allein lässt die Legende gelten (für die neue Farbe)")
    func colorChangeKeepsLegend() throws {
        let f = try makeFixture()
        try f.repo.setColorLegend(ColorLegend(entries: [
            .init(color: yellow, scope: .highlighter, meaning: .term),
            .init(color: green, scope: .highlighter, meaning: .rule),
        ]), for: f.subject)
        let id = try #require(f.source.currentDigitization?.highlights.first?.id)
        try f.repo.setHighlightColor(green, id: id, in: f.source)
        #expect(f.repo.userSetMeaningIDs(for: f.source).isEmpty)
        let r = try #require(try meanings(f)["Ort"])
        #expect(r.0 == .rule && r.1 == .legend)
    }

    @Test("Hinzugefügte Hervorhebung ohne Bedeutung folgt der Legende, mit Bedeutung nicht")
    func addedHighlight() throws {
        let f = try makeFixture()
        try f.repo.setColorLegend(ColorLegend(entries: [.init(color: green, scope: .both, meaning: .formula)]), for: f.subject)
        try f.repo.addHighlight(
            in: f.source, words: [WordReference(lineID: f.lineID, wordIndex: 1)], kind: .coloredPen, color: green)
        try f.repo.addHighlight(
            in: f.source, words: [WordReference(lineID: f.lineID, wordIndex: 2)], kind: .highlighter, color: green,
            meaning: .important)
        let all = try meanings(f)
        let plain = try #require(all["der"])
        #expect(plain.0 == .formula && plain.1 == .legend)
        let chosen = try #require(all["Fotosynthese"])
        #expect(chosen.0 == .important && chosen.1 == .user)
    }

    @Test("Unterstreichung bleibt ohne Bedeutung aus der Legende")
    func underlineNever() throws {
        let f = try makeFixture()
        try f.repo.setColorLegend(ColorLegend(entries: [.init(color: green, scope: .both, meaning: .heading)]), for: f.subject)
        try f.repo.addHighlight(
            in: f.source, words: [WordReference(lineID: f.lineID, wordIndex: 1)], kind: .underline, color: green)
        let r = try #require(try meanings(f)["der"])
        #expect(r.0 == nil && r.1 == .guess)
    }

    @Test("Vorschläge des Fachs zählen die Farben aller Seiten")
    func subjectSuggestions() throws {
        let f = try makeFixture()
        let suggestions = f.repo.legendSuggestions(for: f.subject)
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.scope == .highlighter)
        #expect(suggestions.first?.count == 1)
        #expect(suggestions.first?.examples == ["Ort"])
    }
}

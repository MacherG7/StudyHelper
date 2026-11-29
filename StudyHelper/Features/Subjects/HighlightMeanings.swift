import Observation
import StudyCore
import StudyData
import SwiftUI

// Phase 3c-1: highlight meanings as shown to the user – the user's choice, then the subject's color legend, then the
// recognition's guess (`RecognizedHighlight.resolvedMeaningWithSource`). Applied only for display and topic
// suggestions; the stored highlights and `originalMarkdown` never contain legend meanings.

/// Resolves the meanings of one page's highlights. `.none` (no legend, nothing chosen) shows the stored meanings.
struct HighlightMeaningResolver: Sendable {
    var legend: ColorLegend?
    /// Highlights whose meaning the user chose (`StudyRepository.userSetMeaningIDs`).
    var userSetIDs: Set<UUID>
    /// The page's lines, for "a pen heading must cover its whole line".
    var lines: [RecognizedLine]

    static let none = HighlightMeaningResolver(legend: nil, userSetIDs: [], lines: [])

    func resolved(_ highlight: RecognizedHighlight) -> (meaning: HighlightMeaning?, source: MeaningSource) {
        highlight.resolvedMeaningWithSource(
            legend: legend, userSet: userSetIDs.contains(highlight.id),
            coversWholeLine: legend == nil ? true : Self.coversWholeLine(highlight, lines: lines))
    }

    func meaning(for highlight: RecognizedHighlight) -> HighlightMeaning? {
        resolved(highlight).meaning
    }

    /// True if the highlight covers every word of each line it belongs to (by word references, else by area).
    /// Unknown lines count as covered.
    static func coversWholeLine(_ highlight: RecognizedHighlight, lines: [RecognizedLine]) -> Bool {
        if !highlight.words.isEmpty {
            let byLine = Dictionary(grouping: highlight.words, by: \.lineID)
            for (lineID, references) in byLine {
                guard let line = lines.first(where: { $0.id == lineID }), !line.words.isEmpty else { continue }
                if Set(references.map(\.wordIndex)).count < line.words.count { return false }
            }
            return true
        }
        let owners = lines.filter { highlight.applies(to: $0) }
        return owners.allSatisfy { $0.rect.coverage(by: highlight.rect) >= 0.8 }
    }
}

extension EnvironmentValues {
    /// Meanings for the highlights of the page shown (set by the review page and the topic source panel).
    @Entry var highlightMeanings: HighlightMeaningResolver = .none
}

/// The color legends of the subjects, read once and kept until changed through `set`. Views reading a legend
/// re-render after `set` (the store is observable through `revision`).
@MainActor
@Observable
final class ColorLegendCache {
    static let shared = ColorLegendCache()

    private var revision = 0
    @ObservationIgnored private var legends: [UUID: ColorLegend] = [:]

    func legend(for subject: Subject, repository: StudyRepository?) -> ColorLegend {
        _ = revision
        if let cached = legends[subject.id] { return cached }
        guard let repository else { return ColorLegend() }
        let legend = repository.colorLegend(for: subject)
        legends[subject.id] = legend
        return legend
    }

    func set(_ legend: ColorLegend, for subject: Subject, repository: StudyRepository) throws {
        try repository.setColorLegend(legend, for: subject)
        legends[subject.id] = legend
        revision += 1
    }
}

/// Builds the resolver of a page for a view; the ids of meanings the user chose are cached until the page's
/// highlights or corrections change.
///
///     @State private var meanings = HighlightMeaningsCache()
///     … meanings.resolver(for: source, lines: lines, repository: repository)
@MainActor
final class HighlightMeaningsCache {
    private let userSet = DerivedValue<Set<UUID>>()

    nonisolated init() {}

    func resolver(for source: Source, lines: [RecognizedLine], repository: StudyRepository?) -> HighlightMeaningResolver {
        guard let repository, let subject = source.batch?.subject else { return .none }
        let legend = ColorLegendCache.shared.legend(for: subject, repository: repository)
        guard !legend.entries.isEmpty else { return .none }
        let ids = userSet.value(key: source.id) { repository.userSetMeaningIDs(for: source) }
        return HighlightMeaningResolver(legend: legend, userSetIDs: ids, lines: lines)
    }
}

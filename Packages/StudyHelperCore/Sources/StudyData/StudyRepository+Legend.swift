import Foundation
import StudyCore
import SwiftData

// Color legend of a subject (Phase 3c-1), stored in `SubjectColorLegend` keyed by `Subject.id`.
extension StudyRepository {
    private func legendRecord(for subjectID: UUID) throws -> SubjectColorLegend? {
        try context.fetch(FetchDescriptor<SubjectColorLegend>(predicate: #Predicate { $0.subjectID == subjectID })).first
    }

    /// The subject's legend; empty if none was set or the stored data is unreadable (logged).
    public func colorLegend(for subject: Subject) -> ColorLegend {
        do {
            guard let record = try legendRecord(for: subject.id) else { return ColorLegend() }
            return try JSONBlob.decode(ColorLegend.self, from: record.legendData)
        } catch {
            JSONBlob.log(error, what: "color legend")
            return ColorLegend()
        }
    }

    /// Replaces the subject's legend (creates the record on first use).
    public func setColorLegend(_ legend: ColorLegend, for subject: Subject) throws {
        let data = JSONBlob.encode(legend)
        if let record = try legendRecord(for: subject.id) {
            record.legendData = data
        } else {
            context.insert(SubjectColorLegend(subjectID: subject.id, legendData: data))
        }
        if context.hasChanges { try context.save() }
    }

    /// Colors used on all current pages of the subject, offered as legend entries (`ColorLegend.suggestions`); the
    /// writing color is judged against the words of all pages. Pages whose stored data cannot be read are skipped.
    /// Decodes every page: callers cache the result.
    public func legendSuggestions(for subject: Subject) -> [ColorLegend.Suggestion] {
        var highlights: [RecognizedHighlight] = []
        var wordCount = 0
        for batch in subject.imports.sorted(by: { $0.createdAt < $1.createdAt }) {
            for source in batch.sortedSources {
                guard let digitization = source.currentDigitization, !digitization.hasUnreadableData else { continue }
                highlights += digitization.highlights
                wordCount += digitization.lines.reduce(0) { total, line in
                    total + (line.words.isEmpty ? line.text.split(whereSeparator: \.isWhitespace).count : line.words.count)
                }
            }
        }
        return ColorLegend.suggestions(from: highlights, wordCount: wordCount)
    }
}

import StudyCore
import StudyData
import SwiftUI

/// The meaning of a highlight in the highlights sheet: shows the resolved meaning (own choice, else the subject's color
/// legend, else the guess) and marks a meaning from the legend with "(Legende)". Choosing a meaning stores it as the
/// user's own choice, which then wins over the legend (Phase 3c-1).
struct HighlightMeaningPicker: View {
    let highlight: RecognizedHighlight
    let source: Source
    let onChange: (HighlightMeaning?) -> Void

    @Environment(\.studyRepository) private var repository
    @State private var meaningsCache = HighlightMeaningsCache()
    @State private var linesCache = DerivedValue<[RecognizedLine]>()

    var body: some View {
        let lines = linesCache.value(key: source.id) { source.currentDigitization?.lines ?? [] }
        let resolved = meaningsCache.resolver(for: source, lines: lines, repository: repository).resolved(highlight)
        Picker(selection: Binding(get: { resolved.meaning }, set: { onChange($0) })) {
            Text("Offen").tag(HighlightMeaning?.none)
            ForEach(HighlightMeaning.allCases, id: \.self) { Text($0.germanName).tag(Optional($0)) }
        } label: {
            Text(resolved.source == .legend ? "Bedeutung (Legende)" : "Bedeutung")
        }
        .accessibilityIdentifier("highlightMeaningPicker")
        if resolved.source == .legend {
            Text("Aus der Farblegende des Fachs. Wählst du selbst eine Bedeutung, gilt deine Wahl.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("highlightMeaningFromLegend")
        }
    }
}

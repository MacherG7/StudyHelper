import StudyCore
import StudyData
import SwiftUI

/// Marks single words of the selected line directly (underline, marker, ...) without opening the
/// highlights sheet. Every mark is stored as a user highlight correction by the repository.
struct WordMarkingBar: View {
    let source: Source
    let line: RecognizedLine
    let disabled: Bool
    let onMore: () -> Void
    let onChanged: () -> Void
    let onError: (String) -> Void

    @Environment(\.studyRepository) private var repository
    @State private var isMarking = false
    @State private var selected: Set<Int> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(isMarking ? "Wörter markieren beenden" : "Wörter markieren", systemImage: "character.cursor.ibeam") {
                isMarking.toggle()
                selected = []
            }
            .buttonStyle(.bordered)
            .disabled(disabled || line.words.isEmpty)
            .accessibilityIdentifier("markWordsButton")

            if isMarking {
                Text("Tippe die Wörter an, die hervorgehoben werden sollen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(Array(line.words.enumerated()), id: \.offset) { index, word in
                        let isSelected = selected.contains(index)
                        Button {
                            if isSelected { selected.remove(index) } else { selected.insert(index) }
                        } label: {
                            Text(word.text)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(
                                    isSelected ? Color.accentColor.opacity(0.25) : Color(.secondarySystemBackground),
                                    in: RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6)
                                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityIdentifier("markWord-\(index)")
                    }
                }
                FlowLayout(spacing: 8) {
                    Button("Unterstreichen", systemImage: "underline") { add(.underline, color: nil) }
                        .accessibilityIdentifier("markUnderlineButton")
                    Button("Textmarker", systemImage: "highlighter") {
                        add(.highlighter, color: HighlightPalette.colors.first?.color)
                    }
                    .accessibilityIdentifier("markHighlighterButton")
                    Button("Mehr …", action: onMore)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(selected.isEmpty || disabled)
            }
        }
        // A new line starts with a clean selection.
        .id(line.id)
    }

    private func add(_ kind: HighlightKind, color: RGBColor?) {
        let refs = selected.sorted().map { WordReference(lineID: line.id, wordIndex: $0) }
        do {
            try repository?.addHighlight(in: source, words: refs, kind: kind, color: color, meaning: nil)
            selected = []
            onChanged()
        } catch {
            onError(error.localizedDescription)
        }
    }
}

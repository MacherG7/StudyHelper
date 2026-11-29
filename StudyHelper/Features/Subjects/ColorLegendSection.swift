import StudyCore
import StudyData
import SwiftUI

// Phase 3c-1: the subject's color legend ("gelber Textmarker = Fachbegriff"). The colors used in the material are
// suggested with a meaning picker each; own colors can be added. The legend applies only when reading (labels, topic
// suggestions); a meaning the user chose for a single highlight always wins (see `HighlightMeanings.swift`).

extension ColorLegend.Entry.Scope {
    var germanName: String {
        switch self {
        case .pen: "Stift"
        case .highlighter: "Textmarker"
        case .both: "Stift und Textmarker"
        }
    }
}

extension ColorLegend {
    /// The entry shown for a suggested color: same kind (or both) and the nearest color within the tolerance.
    func entry(for suggestion: Suggestion) -> Entry? {
        entries
            .filter { $0.scope == suggestion.scope || $0.scope == .both }
            .map { ($0, $0.color.perceptualDistance(to: suggestion.color)) }
            .filter { $0.1 <= Self.tolerance }
            .min { $0.1 < $1.1 }?.0
    }

    /// Sets the meaning of a suggested color: updates its entry, adds one, or removes it for nil ("Keine").
    mutating func setMeaning(_ meaning: HighlightMeaning?, for suggestion: Suggestion) {
        let existing = entry(for: suggestion)
        if let meaning {
            if let existing, let index = entries.firstIndex(where: { $0.id == existing.id }) {
                entries[index].meaning = meaning
            } else {
                entries.append(Entry(color: suggestion.color, scope: suggestion.scope, meaning: meaning))
            }
        } else if let existing {
            entries.removeAll { $0.id == existing.id }
        }
    }

    /// Adds `entry` or replaces the entry with its id.
    mutating func upsert(_ entry: Entry) {
        if let index = entries.firstIndex(where: { $0.id == entry.id }) {
            entries[index] = entry
        } else {
            entries.append(entry)
        }
    }
}

/// Section "Farblegende" of the subject screen.
struct ColorLegendSection: View {
    let subject: Subject

    @Environment(\.studyRepository) private var repository
    /// Decodes every page of the subject: computed once and again only when the pages change.
    @State private var suggestionsCache = DerivedValue<[ColorLegend.Suggestion]>()
    @State private var editing: EditTarget?
    @State private var errorMessage: String?

    private enum EditTarget: Identifiable {
        case new
        case entry(ColorLegend.Entry)
        var id: String {
            switch self {
            case .new: "new"
            case .entry(let entry): entry.id.uuidString
            }
        }
    }

    var body: some View {
        let legend = ColorLegendCache.shared.legend(for: subject, repository: repository)
        let suggestions = suggestionsCache.value(key: subject.id) { repository?.legendSuggestions(for: subject) ?? [] }
        let shownIDs = Set(suggestions.compactMap { legend.entry(for: $0)?.id })
        let ownEntries = legend.entries.filter { !shownIDs.contains($0.id) }
        Section {
            if suggestions.isEmpty, legend.entries.isEmpty {
                Text("In diesem Fach gibt es noch keine Hervorhebungen mit Stift- oder Textmarkerfarbe. Du kannst Farben auch selbst hinzufügen.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(suggestions.enumerated()), id: \.offset) { index, suggestion in
                SuggestionRow(
                    suggestion: suggestion, meaning: legend.entry(for: suggestion)?.meaning, index: index
                ) { meaning in
                    var changed = legend
                    changed.setMeaning(meaning, for: suggestion)
                    save(changed)
                }
            }
            ForEach(Array(ownEntries.enumerated()), id: \.element.id) { index, entry in
                Button { editing = .entry(entry) } label: {
                    HStack(spacing: 12) {
                        ColorSwatch(color: entry.color, scope: entry.scope)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.meaning.germanName).foregroundStyle(.primary)
                            Text("\(entry.scope.germanName) · \(entry.color.germanName)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(entry.scope.germanName) \(entry.color.germanName): \(entry.meaning.germanName)")
                .accessibilityHint("Bearbeitet die Farbe")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("colorLegendEntry-\(index)")
                .swipeActions {
                    Button("Löschen", systemImage: "trash", role: .destructive) {
                        var changed = legend
                        changed.entries.removeAll { $0.id == entry.id }
                        save(changed)
                    }
                }
            }
            Button("Farbe hinzufügen", systemImage: "plus.circle") { editing = .new }
                .accessibilityIdentifier("addLegendColorButton")
        } header: {
            Text("Farblegende")
        } footer: {
            Text("Lege fest, was eine Stift- oder Textmarkerfarbe bedeutet. Das gilt für alle Seiten des Fachs. Unterstreichungen bekommen keine Bedeutung aus der Legende, und eine Bedeutung, die du bei einer Hervorhebung selbst wählst, gilt immer.")
        }
        .sheet(item: $editing) { target in
            switch target {
            case .new:
                LegendEntryEditor(entry: nil) { save(upserting: $0) } onDelete: {}
            case .entry(let entry):
                LegendEntryEditor(entry: entry) { save(upserting: $0) } onDelete: { delete(entry) }
            }
        }
        .errorAlert($errorMessage)
    }

    /// The current legend (read again: a sheet may outlive the render it was opened from).
    private var currentLegend: ColorLegend {
        ColorLegendCache.shared.legend(for: subject, repository: repository)
    }

    private func save(upserting entry: ColorLegend.Entry) {
        var changed = currentLegend
        changed.upsert(entry)
        save(changed)
    }

    private func delete(_ entry: ColorLegend.Entry) {
        var changed = currentLegend
        changed.entries.removeAll { $0.id == entry.id }
        save(changed)
    }

    private func save(_ legend: ColorLegend) {
        guard let repository else { return }
        do { try ColorLegendCache.shared.set(legend, for: subject, repository: repository) } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A suggested color: swatch, kind, count, examples and the meaning picker ("Keine" removes the entry).
private struct SuggestionRow: View {
    let suggestion: ColorLegend.Suggestion
    let meaning: HighlightMeaning?
    let index: Int
    let onChange: (HighlightMeaning?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                ColorSwatch(color: suggestion.color, scope: suggestion.scope)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(suggestion.scope.germanName) · \(suggestion.color.germanName)")
                    Text(suggestion.count == 1 ? "1 Hervorhebung" : "\(suggestion.count) Hervorhebungen")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            if !suggestion.examples.isEmpty {
                Text(suggestion.examples.map { "„\($0)“" }.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .accessibilityLabel("Beispiele: \(suggestion.examples.joined(separator: ", "))")
            }
            Picker("Bedeutung", selection: Binding(get: { meaning }, set: { onChange($0) })) {
                Text("Keine").tag(HighlightMeaning?.none)
                ForEach(HighlightMeaning.allCases, id: \.self) { Text($0.germanName).tag(Optional($0)) }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("colorLegendSuggestion-\(index)")
        }
        .padding(.vertical, 2)
    }
}

/// A highlighter is drawn as a broad stroke, a pen as a filled circle.
private struct ColorSwatch: View {
    let color: RGBColor
    let scope: ColorLegend.Entry.Scope

    var body: some View {
        Group {
            if scope == .highlighter {
                RoundedRectangle(cornerRadius: 4)
                    .fill(color.swiftUIColor.opacity(0.75))
                    .frame(width: 30, height: 16)
            } else {
                Circle()
                    .fill(color.swiftUIColor)
                    .overlay(Circle().strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1))
                    .frame(width: 22, height: 22)
            }
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

/// Add or edit a legend color: color, scope and meaning.
private struct LegendEntryEditor: View {
    let entry: ColorLegend.Entry?
    let onSave: (ColorLegend.Entry) -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var color: Color
    @State private var scope: ColorLegend.Entry.Scope
    @State private var meaning: HighlightMeaning

    init(entry: ColorLegend.Entry?, onSave: @escaping (ColorLegend.Entry) -> Void, onDelete: @escaping () -> Void) {
        self.entry = entry
        self.onSave = onSave
        self.onDelete = onDelete
        let start = entry?.color ?? HighlightPalette.colors.first?.color ?? .white
        _color = State(initialValue: start.swiftUIColor)
        _scope = State(initialValue: entry?.scope ?? .highlighter)
        _meaning = State(initialValue: entry?.meaning ?? .term)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ColorPicker("Farbe", selection: $color, supportsOpacity: false)
                        .accessibilityIdentifier("legendColorPicker")
                    Picker("Gilt für", selection: $scope) {
                        ForEach(ColorLegend.Entry.Scope.allCases, id: \.self) { Text($0.germanName).tag($0) }
                    }
                    .accessibilityIdentifier("legendScopePicker")
                    Picker("Bedeutung", selection: $meaning) {
                        ForEach(HighlightMeaning.allCases, id: \.self) { Text($0.germanName).tag($0) }
                    }
                    .accessibilityIdentifier("legendMeaningPicker")
                } footer: {
                    Text("Hervorhebungen in einer ähnlichen Farbe bekommen diese Bedeutung. „Überschrift“ gilt beim Stift nur, wenn die ganze Zeile in der Farbe geschrieben ist.")
                }
                if entry != nil {
                    Section {
                        Button("Farbe löschen", systemImage: "trash", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                        .accessibilityIdentifier("legendDeleteButton")
                    }
                }
            }
            .navigationTitle(entry == nil ? "Farbe hinzufügen" : "Farbe bearbeiten")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Sichern") {
                        onSave(ColorLegend.Entry(
                            id: entry?.id ?? UUID(), color: RGBColor(color), scope: scope, meaning: meaning))
                        dismiss()
                    }
                    .accessibilityIdentifier("legendSaveButton")
                }
            }
        }
    }
}

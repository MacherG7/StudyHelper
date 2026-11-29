import Foundation

/// Color legend of a subject (Phase 3c-1): which pen or highlighter color means what ("gelber Textmarker = Begriff").
/// Stored per subject (`SubjectColorLegend`) and applied only when reading (display, topic suggestions); the stored
/// `originalMarkdown` never contains legend meanings.
///
/// Order of meanings at read time (`RecognizedHighlight.resolvedMeaning`): the user's explicit choice, then the
/// legend (pen and highlighter only, never underlines, D-026), then the recognition's guess.
public struct ColorLegend: Codable, Hashable, Sendable {
    public struct Entry: Codable, Hashable, Sendable, Identifiable {
        /// Which highlights an entry applies to.
        public enum Scope: String, Codable, Hashable, Sendable, CaseIterable {
            /// Colored pen (`HighlightKind.coloredPen`).
            case pen
            /// Highlighter (`HighlightKind.highlighter`).
            case highlighter
            case both
        }

        public var id: UUID
        public var color: RGBColor
        public var scope: Scope
        public var meaning: HighlightMeaning

        public init(id: UUID = UUID(), color: RGBColor, scope: Scope, meaning: HighlightMeaning) {
            self.id = id
            self.color = color
            self.scope = scope
            self.meaning = meaning
        }
    }

    /// A color used in the material, offered as a new legend entry.
    public struct Suggestion: Hashable, Sendable {
        public var color: RGBColor
        public var scope: Entry.Scope
        /// Number of highlights with this color.
        public var count: Int
        /// A few highlighted texts as examples.
        public var examples: [String]

        public init(color: RGBColor, scope: Entry.Scope, count: Int, examples: [String]) {
            self.color = color
            self.scope = scope
            self.count = count
            self.examples = examples
        }
    }

    public var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    /// Largest perceptual color distance (CIELAB ΔE76, `RGBColor.perceptualDistance`) at which a highlight counts as
    /// the legend's color. Scanned or blended highlighter colors differ by about 5–10 from the pen's color; the
    /// closest colors of the app's palette (red/pink, yellow/orange) are more than 40 apart.
    public static let tolerance: Double = 20

    /// Share of a page's words above which a pen color counts as the writing color (not suggested).
    public static let writingColorShare: Double = 0.4

    /// Most example texts per suggestion.
    public static let maxExamples = 3

    /// The entry whose color and scope fit `highlight`, nil if none. Only colored pen and highlighter are matched –
    /// underlines, bold, boxes, circles and capitals never get a meaning from the legend (D-026). Of several entries
    /// within `tolerance` the nearest color wins. The whole-line rule for headings is applied by
    /// `RecognizedHighlight.resolvedMeaningWithSource`, not here.
    public func match(_ highlight: RecognizedHighlight) -> Entry? {
        guard let color = highlight.color, let scope = Entry.Scope(highlight.kind) else { return nil }
        var best: (entry: Entry, distance: Double)?
        for entry in entries where entry.scope == scope || entry.scope == .both {
            let distance = entry.color.perceptualDistance(to: color)
            guard distance <= Self.tolerance else { continue }
            if best == nil || distance < best!.distance { best = (entry, distance) }
        }
        return best?.entry
    }

    /// Colors used by `highlights` (colored pen and highlighter only, separately per kind) with their count and up to
    /// `maxExamples` example texts, most used first. Similar colors (within `tolerance` of the first one seen) form one
    /// suggestion. A pen color whose highlights cover more than `writingColorShare` of `wordCount` is the writing
    /// color and is not suggested; a highlighter never is.
    public static func suggestions(from highlights: [RecognizedHighlight], wordCount: Int) -> [Suggestion] {
        struct Group {
            var suggestion: Suggestion
            var words = 0
            var order: Int
        }
        var groups: [Group] = []
        for highlight in highlights {
            guard let color = highlight.color, let scope = Entry.Scope(highlight.kind) else { continue }
            let words = highlight.words.isEmpty
                ? highlight.text.split(whereSeparator: \.isWhitespace).count : highlight.words.count
            let text = highlight.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let index = groups.firstIndex {
                $0.suggestion.scope == scope && $0.suggestion.color.perceptualDistance(to: color) <= tolerance
            }
            if let index {
                groups[index].suggestion.count += 1
                groups[index].words += words
                if !text.isEmpty, groups[index].suggestion.examples.count < maxExamples,
                   !groups[index].suggestion.examples.contains(text) {
                    groups[index].suggestion.examples.append(text)
                }
            } else {
                groups.append(Group(
                    suggestion: Suggestion(color: color, scope: scope, count: 1, examples: text.isEmpty ? [] : [text]),
                    words: words, order: groups.count))
            }
        }
        return groups
            .filter { group in
                !(group.suggestion.scope == .pen && wordCount > 0
                    && Double(group.words) > writingColorShare * Double(wordCount))
            }
            .sorted { ($0.suggestion.count, -$0.order) > ($1.suggestion.count, -$1.order) }
            .map(\.suggestion)
    }
}

extension ColorLegend.Entry.Scope {
    /// The scope a highlight of `kind` belongs to; nil for kinds the legend never applies to.
    public init?(_ kind: HighlightKind) {
        switch kind {
        case .coloredPen: self = .pen
        case .highlighter: self = .highlighter
        case .underline, .doubleUnderline, .bold, .boxed, .circled, .uppercase: return nil
        }
    }

    /// True if an entry with this scope applies to highlights of `kind`.
    public func applies(to kind: HighlightKind) -> Bool {
        guard let own = Self(kind) else { return false }
        return self == .both || self == own
    }
}

extension RGBColor {
    /// Perceptual distance (CIELAB ΔE76, D65): about 2 is barely visible, palette neighbors are 40 or more apart.
    public func perceptualDistance(to other: RGBColor) -> Double {
        let a = lab, b = other.lab
        let dl = a.l - b.l, da = a.a - b.a, db = a.b - b.b
        return (dl * dl + da * da + db * db).squareRoot()
    }

    private var lab: (l: Double, a: Double, b: Double) {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let r = linear(red), g = linear(green), b = linear(blue)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
        let fx = f(x), fy = f(y), fz = f(z)
        return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz))
    }
}

/// Where a resolved highlight meaning comes from.
public enum MeaningSource: String, Codable, Hashable, Sendable {
    /// Chosen explicitly by the user (`HighlightCorrectionValue.setsMeaning`).
    case user
    /// From the subject's color legend.
    case legend
    /// The recognition's guess (`suggestedMeaning`).
    case guess
}

extension RecognizedHighlight {
    /// The meaning to show for this highlight (see `ColorLegend` for the order).
    /// - Parameters:
    ///   - userSet: the user chose the meaning explicitly (`StudyRepository.userSetMeaningIDs`).
    ///   - coversWholeLine: the highlight covers every word of its line(s). A legend entry "Überschrift" applies to a
    ///     colored pen only then (a colored word inside a sentence is no heading); other meanings and highlighters
    ///     are not affected. Default true, for callers that do not know the lines.
    public func resolvedMeaning(legend: ColorLegend?, userSet: Bool, coversWholeLine: Bool = true) -> HighlightMeaning? {
        resolvedMeaningWithSource(legend: legend, userSet: userSet, coversWholeLine: coversWholeLine).meaning
    }

    /// Like `resolvedMeaning`, plus where the meaning comes from (nil meaning: "Offen").
    public func resolvedMeaningWithSource(
        legend: ColorLegend?, userSet: Bool, coversWholeLine: Bool = true
    ) -> (meaning: HighlightMeaning?, source: MeaningSource) {
        if userSet { return (suggestedMeaning, .user) }
        if let entry = legend?.match(self),
           !(entry.meaning == .heading && kind == .coloredPen && !coversWholeLine) {
            return (entry.meaning, .legend)
        }
        return (suggestedMeaning, .guess)
    }
}

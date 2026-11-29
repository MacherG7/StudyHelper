import Foundation

/// Properties of a highlight a user edit can override.
public enum HighlightField: String, Codable, Hashable, Sendable {
    case kind, color, meaning
    /// The position was moved by the user (value in `HighlightCorrectionValue.newRect` for `.modify`; for `.add`
    /// the new frame replaces `rect`). Phase 3c-1.
    case rect
}

/// A manual edit of the highlights of a source, independent of storage. Identified
/// by position and text (not by the highlight's UUID, which changes with every
/// recognition run), so it can be re-applied after re-recognition (SPEC §2).
public struct HighlightCorrectionValue: Codable, Hashable, Sendable, Identifiable {
    public enum Action: String, Codable, Hashable, Sendable {
        /// The user created a highlight.
        case add
        /// The user changed kind/color/meaning of an automatic highlight.
        case modify
        /// The user removed an automatic highlight.
        case delete
    }

    /// Stable id of this correction (also the id of the highlight an `.add` creates).
    public var id: UUID
    public var action: Action
    /// Area of the highlight: of the automatic one (`modify`, `delete`) or of the
    /// created one (`add`, then covering the selected words).
    public var rect: NormalizedRect
    /// Text of the highlight when edited (automatic text for `modify`/`delete`).
    public var text: String
    /// Kind of the automatic highlight at the time of the edit (`modify`, `delete`).
    public var originalKind: HighlightKind?
    /// Fields the user changed (`modify`); `add` carries all three.
    public var changedFields: [HighlightField]
    public var kind: HighlightKind?
    public var color: RGBColor?
    public var meaning: HighlightMeaning?
    /// Position set by the user for a `.modify` (`rect` stays the key for matching the automatic highlight; the new
    /// position is applied after the match). nil: not moved. `.add` stores a moved frame directly in `rect`.
    public var newRect: NormalizedRect?

    public init(
        id: UUID = UUID(), action: Action, rect: NormalizedRect, text: String,
        originalKind: HighlightKind? = nil, changedFields: [HighlightField] = [],
        kind: HighlightKind? = nil, color: RGBColor? = nil, meaning: HighlightMeaning? = nil,
        newRect: NormalizedRect? = nil
    ) {
        self.id = id
        self.action = action
        self.rect = rect
        self.text = text
        self.originalKind = originalKind
        self.changedFields = changedFields
        self.kind = kind
        self.color = color
        self.meaning = meaning
        self.newRect = newRect
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        action = try c.decode(Action.self, forKey: .action)
        rect = try c.decode(NormalizedRect.self, forKey: .rect)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        originalKind = try c.decodeIfPresent(HighlightKind.self, forKey: .originalKind)
        // Lenient: fields written by a newer version are dropped instead of failing the whole correction.
        changedFields = ((try? c.decodeIfPresent([String].self, forKey: .changedFields)) ?? nil)?
            .compactMap(HighlightField.init(rawValue:)) ?? []
        kind = try c.decodeIfPresent(HighlightKind.self, forKey: .kind)
        color = try c.decodeIfPresent(RGBColor.self, forKey: .color)
        meaning = try c.decodeIfPresent(HighlightMeaning.self, forKey: .meaning)
        newRect = try c.decodeIfPresent(NormalizedRect.self, forKey: .newRect)
    }

    /// True if the user explicitly chose the meaning: a `.modify` that changed the meaning (also to "Offen", nil),
    /// or an `.add` with a meaning. Such a meaning wins over the color legend (see `RecognizedHighlight.resolvedMeaning`).
    /// `.add` always lists all fields in `changedFields`, so only its value counts.
    public var setsMeaning: Bool {
        switch action {
        case .modify: changedFields.contains(.meaning)
        case .add: meaning != nil
        case .delete: false
        }
    }

    /// Records that `field` was changed to the value held in `kind`/`color`/`meaning`.
    public mutating func markChanged(_ field: HighlightField) {
        if !changedFields.contains(field) { changedFields.append(field) }
    }
}

/// Re-applies manual highlight edits to a recognition result.
public enum HighlightCorrectionMerger {
    public struct Outcome: Hashable, Sendable {
        public var highlights: [RecognizedHighlight]
        /// Indices (into the `corrections` argument) that found no counterpart.
        public var unmatchedIndices: [Int]
    }

    /// Minimum IoU of the highlight rects for a match.
    public static let minimumOverlap = 0.5
    /// Looser overlap that is accepted when the highlighted text is the same.
    public static let minimumOverlapWithSameText = 0.2
    /// Minimum share of a word's area that must lie inside an added highlight's rect.
    public static let minimumWordCoverage = 0.5

    /// One-to-one best match of `modify`/`delete` corrections to `highlights`:
    /// correction index → highlight index. Same original kind wins over a bigger overlap.
    public static func matching(
        _ corrections: [HighlightCorrectionValue], _ highlights: [RecognizedHighlight]
    ) -> [Int: Int] {
        Matching.oneToOne(leftCount: corrections.count, rightCount: highlights.count) { c, h in
            let correction = corrections[c]
            guard correction.action != .add else { return nil }
            let highlight = highlights[h]
            let iou = highlight.rect.iou(correction.rect)
            let sameText = Matching.normalizedText(highlight.text) == Matching.normalizedText(correction.text)
            guard iou >= minimumOverlap || (sameText && iou >= minimumOverlapWithSameText) else { return nil }
            let sameKind = correction.originalKind == highlight.kind
            return iou + (sameKind ? 1 : 0) + (sameText ? 0.1 : 0)
        }
    }

    /// - Parameters:
    ///   - highlights: the automatic highlights (raw recognition result).
    ///   - lines: the final lines (ids already carried over), used to resolve words of added highlights.
    public static func apply(
        _ corrections: [HighlightCorrectionValue], to highlights: [RecognizedHighlight],
        lines: [RecognizedLine]
    ) -> Outcome {
        // Never duplicate a highlight a correction created earlier.
        let addIDs = Set(corrections.filter { $0.action == .add }.map(\.id))
        var result = highlights.filter { !addIDs.contains($0.id) }
        let matches = matching(corrections, result)
        var unmatched: [Int] = []
        var removed: Set<Int> = []
        var additions: [RecognizedHighlight] = []

        for (index, correction) in corrections.enumerated() {
            switch correction.action {
            case .add:
                guard let highlight = makeHighlight(from: correction, lines: lines) else {
                    unmatched.append(index)
                    continue
                }
                additions.append(highlight)
            case .modify, .delete:
                guard let h = matches[index] else {
                    unmatched.append(index)
                    continue
                }
                if correction.action == .delete {
                    removed.insert(h)
                    continue
                }
                var highlight = result[h]
                for field in correction.changedFields {
                    switch field {
                    case .kind: if let kind = correction.kind { highlight.kind = kind }
                    case .color: highlight.color = correction.color
                    case .meaning: highlight.suggestedMeaning = correction.meaning
                    case .rect:
                        // `rect` was the key for the match; the moved frame is applied afterwards.
                        if let newRect = correction.newRect { move(&highlight, to: newRect, lines: lines) }
                    }
                }
                highlight.source = .user
                highlight.status = .confident
                highlight.correctionID = correction.id
                result[h] = highlight
            }
        }
        let kept = result.enumerated().filter { !removed.contains($0.offset) }.map(\.element)
        return Outcome(highlights: kept + additions, unmatchedIndices: unmatched)
    }

    /// The words of `lines` (in reading order) that lie at least `minimumWordCoverage` inside `rect`, and their
    /// text joined by spaces. Used for added and moved highlights.
    public static func words(
        in rect: NormalizedRect, lines: [RecognizedLine]
    ) -> (references: [WordReference], text: String) {
        var refs: [WordReference] = []
        var texts: [String] = []
        for line in lines.sorted(by: { $0.order < $1.order }) {
            for (index, word) in line.words.enumerated()
            where word.rect.coverage(by: rect) >= minimumWordCoverage {
                refs.append(WordReference(lineID: line.id, wordIndex: index))
                texts.append(word.text)
            }
        }
        return (refs, texts.joined(separator: " "))
    }

    /// Moves `highlight` to `rect` and reassigns its words. A frame that covers no word keeps the old words and
    /// text (the highlight still shows at the new position).
    public static func move(_ highlight: inout RecognizedHighlight, to rect: NormalizedRect, lines: [RecognizedLine]) {
        highlight.rect = rect
        let found = words(in: rect, lines: lines)
        guard !found.references.isEmpty else { return }
        highlight.words = found.references
        highlight.text = found.text
    }

    private static func makeHighlight(
        from correction: HighlightCorrectionValue, lines: [RecognizedLine]
    ) -> RecognizedHighlight? {
        guard let kind = correction.kind else { return nil }
        let found = words(in: correction.rect, lines: lines)
        guard !found.references.isEmpty else { return nil }
        return RecognizedHighlight(
            id: correction.id, text: found.text, kind: kind, color: correction.color,
            rect: correction.rect, status: .confident, suggestedMeaning: correction.meaning,
            source: .user, words: found.references, correctionID: correction.id)
    }
}

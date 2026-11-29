import Foundation
import Testing

@testable import StudyCore

private let area = NormalizedRect(x: 0.1, y: 0.1, width: 0.2, height: 0.04)

@Suite("Hervorhebungs-Korrektur: Felder und eigene Bedeutung")
struct HighlightCorrectionFieldTests {
    @Test("Unbekannte Felder werden beim Lesen verworfen")
    func unknownFieldsDropped() throws {
        let json = #"""
        {"action":"modify","rect":{"x":0.1,"y":0.1,"width":0.2,"height":0.04},"text":"Mol",
         "changedFields":["meaning","zukunft","rect"],"meaning":"term"}
        """#
        let value = try JSONDecoder().decode(HighlightCorrectionValue.self, from: Data(json.utf8))
        #expect(value.changedFields == [.meaning, .rect])
        #expect(value.newRect == nil)
        #expect(value.meaning == .term)
    }

    @Test("Ohne newRect gelesen ist es nil, mit newRect bleibt es beim Speichern erhalten")
    func newRectRoundTrip() throws {
        let old = #"{"action":"delete","rect":{"x":0.1,"y":0.1,"width":0.2,"height":0.04},"text":"Mol"}"#
        let decoded = try JSONDecoder().decode(HighlightCorrectionValue.self, from: Data(old.utf8))
        #expect(decoded.newRect == nil)
        #expect(decoded.changedFields.isEmpty)

        let moved = NormalizedRect(x: 0.15, y: 0.12, width: 0.2, height: 0.04)
        let value = HighlightCorrectionValue(
            action: .modify, rect: area, text: "Mol", changedFields: [.rect], newRect: moved)
        let again = try JSONDecoder().decode(HighlightCorrectionValue.self, from: JSONEncoder().encode(value))
        #expect(again == value)
        #expect(again.newRect == moved)
    }

    @Test("Eigene Bedeutung: nur ausdrücklich gewählte Bedeutungen zählen")
    func setsMeaning() {
        let colorOnly = HighlightCorrectionValue(
            action: .modify, rect: area, text: "Mol", changedFields: [.color], color: .black)
        #expect(!colorOnly.setsMeaning)
        let open = HighlightCorrectionValue(
            action: .modify, rect: area, text: "Mol", changedFields: [.meaning], meaning: nil)
        #expect(open.setsMeaning)
        let addWithout = HighlightCorrectionValue(
            action: .add, rect: area, text: "Mol", changedFields: [.kind, .color, .meaning], kind: .bold)
        #expect(!addWithout.setsMeaning)
        let addWith = HighlightCorrectionValue(
            action: .add, rect: area, text: "Mol", changedFields: [.kind, .color, .meaning], kind: .bold,
            meaning: .term)
        #expect(addWith.setsMeaning)
        let deleted = HighlightCorrectionValue(
            action: .delete, rect: area, text: "Mol", changedFields: [.meaning], meaning: .term)
        #expect(!deleted.setsMeaning)
    }

    @Test("Farblegende lässt sich als JSON speichern und lesen")
    func legendCodable() throws {
        let legend = ColorLegend(entries: [
            .init(color: RGBColor(red: 1, green: 1, blue: 0), scope: .highlighter, meaning: .term),
            .init(color: RGBColor(red: 1, green: 0, blue: 0), scope: .both, meaning: .rule),
        ])
        let again = try JSONDecoder().decode(ColorLegend.self, from: JSONEncoder().encode(legend))
        #expect(again == legend)
    }
}

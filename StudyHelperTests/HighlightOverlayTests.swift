import Foundation
import StudyCore
import StudyData
import SwiftUI
import Testing
@testable import StudyHelper

@MainActor
@Suite("Hervorhebungen im Seitenbild und in den Themen")
struct HighlightOverlayTests {
    @Test("Der Umschalter „Hervorhebungen“ ist standardmäßig an und wird je Fach gemerkt")
    func overlayPerSubject() throws {
        let defaults = try #require(UserDefaults(suiteName: "StudyHelperTests-\(UUID().uuidString)"))
        let biology = UUID(), german = UUID()
        #expect(HighlightOverlayPreference.isShown(for: biology, defaults: defaults))
        HighlightOverlayPreference.set(false, for: biology, defaults: defaults)
        #expect(!HighlightOverlayPreference.isShown(for: biology, defaults: defaults))
        #expect(HighlightOverlayPreference.isShown(for: german, defaults: defaults))
        #expect(HighlightOverlayPreference.key(for: biology) == "highlightOverlay.\(biology.uuidString)")
        #expect(HighlightOverlayPreference.key(for: biology) != DigitalPageModePreference.key(for: biology))
    }

    @Test("Das Etikett zeigt die Bedeutung, ohne Bedeutung keins")
    func meaningLabel() {
        let view = PageImageView(
            image: UIImage(), lines: [], highlights: [], selectedLineID: .constant(nil), onlyOpen: false)
        let important = RecognizedHighlight(
            text: "Zelle", kind: .highlighter, rect: .zero, suggestedMeaning: .important, source: .user)
        #expect(view.meaningLabel(for: important) == HighlightMeaning.important.germanName)
        var open = important
        open.suggestedMeaning = nil
        #expect(view.meaningLabel(for: open) == nil)
    }

    @Test("Ein hervorgehobener Eintrag wird wie im Zeilentext gestaltet")
    func styledEntryText() {
        let marker = EntryHighlight(kind: .highlighter, color: RGBColor(red: 1, green: 1, blue: 0))
        let styled = marker.styled("Chloroplasten")
        #expect(String(styled.characters) == "Chloroplasten")
        #expect(styled.runs.first?.backgroundColor != nil)

        let bold = EntryHighlight(kind: .bold).styled("Zelle")
        #expect(bold.runs.first?.inlinePresentationIntent == .stronglyEmphasized)

        let underline = EntryHighlight(kind: .underline).styled("Ort: Chloroplasten")
        #expect(String(underline.characters) == "Ort: Chloroplasten")
        #expect(underline.runs.allSatisfy { $0.underlineStyle != nil })
    }
}

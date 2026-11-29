import XCTest

/// Farblegende (Phase 3c-1) mit der Demo-Seite (`-uiTestInMemory -uiTestSeed`): Der gelbe Textmarker
/// „Chloroplasten“ (vermutet: Wichtig) wird als Farbe vorgeschlagen.
final class ColorLegendUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Scrolls until the element can be tapped.
    @MainActor
    private func reveal(
        _ element: XCUIElement, in app: XCUIApplication, up: Bool = true,
        file: StaticString = #filePath, line: UInt = #line
    ) {
        var attempts = 0
        while (!element.exists || !element.isHittable) && attempts < 10 {
            if up { app.swipeUp() } else { app.swipeDown() }
            attempts += 1
        }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) fehlt", file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(element) nicht erreichbar", file: file, line: line)
    }

    @MainActor
    private func choose(_ option: String, from picker: XCUIElement, in app: XCUIApplication) {
        picker.tap()
        let button = app.buttons[option].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Auswahl „\(option)“ fehlt")
        button.tap()
    }

    @MainActor
    func testLegendMeaningChangesHighlightMeaningUntilUserChoosesOwn() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTestInMemory", "-uiTestSeed"]
        app.launch()
        let subject = app.buttons["subject-Biologie"]
        XCTAssertTrue(subject.waitForExistence(timeout: 10))
        subject.tap()

        // The yellow highlighter is suggested; give it the meaning "Fachbegriff".
        let suggestion = app.buttons["colorLegendSuggestion-0"]
        reveal(suggestion, in: app)
        XCTAssertFalse(app.buttons["colorLegendSuggestion-1"].exists, "nur der Textmarker, keine Unterstreichung")
        choose("Fachbegriff", from: suggestion, in: app)
        XCTAssertTrue(app.buttons["colorLegendSuggestion-0"].waitForExistence(timeout: 5))

        // The review shows the legend's meaning for the highlight.
        let row = app.buttons["importRow"].firstMatch
        reveal(row, in: app, up: false)
        row.tap()
        let modePicker = app.segmentedControls["modePicker"]
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "reviewOpenCount").firstMatch.waitForExistence(timeout: 10))
        if modePicker.exists { modePicker.buttons["Text"].tap() }
        let line = app.buttons["reviewLine-1"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        XCTAssertTrue(line.label.contains("Chloroplasten, Textmarker, gelb, Fachbegriff"), "Label: \(line.label)")

        // The highlights sheet marks it as coming from the legend; choosing an own meaning wins.
        line.tap()
        app.buttons["highlightsButton"].tap()
        XCTAssertTrue(app.staticTexts["highlightMeaningFromLegend"].waitForExistence(timeout: 5))
        let picker = app.buttons["highlightMeaningPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        choose("Wichtig", from: picker, in: app)
        XCTAssertTrue(waitForDisappearance(of: app.staticTexts["highlightMeaningFromLegend"]))
        app.buttons["Fertig"].tap()
        XCTAssertTrue(waitForLabel(of: line, containing: "Chloroplasten, Textmarker, gelb, Wichtig"), "Label: \(line.label)")
    }

    private func waitForDisappearance(of element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "exists == false")
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }

    private func waitForLabel(of element: XCUIElement, containing text: String, timeout: TimeInterval = 10) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: element)], timeout: timeout) == .completed
    }
}

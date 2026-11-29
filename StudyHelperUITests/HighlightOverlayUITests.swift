import XCTest

/// Highlight marks over the page image and "Position anpassen", with the seeded demo import
/// (`-uiTestInMemory -uiTestSeed`: "Fotosynthese" underlined, "Chloroplasten" with a marker).
final class HighlightOverlayUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func openSeededPageImage(_ app: XCUIApplication) {
        app.launchArguments = ["-uiTestInMemory", "-uiTestSeed"]
        app.launch()
        let subject = app.buttons["subject-Biologie"]
        XCTAssertTrue(subject.waitForExistence(timeout: 10))
        subject.tap()
        let row = app.buttons["importRow"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        // On iPhone the text and image views are switched with a segmented control.
        let picker = app.segmentedControls["modePicker"]
        if picker.waitForExistence(timeout: 5) { picker.buttons["Bild"].tap() }
        XCTAssertTrue(app.images["pageImageContent"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func marks(_ app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: "highlightMark")
    }

    @MainActor
    private func waitForCount(_ count: Int, of query: XCUIElementQuery, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "count == %d", count)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: query)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    @MainActor
    func testOverlayToggleHidesAndShowsHighlightMarks() throws {
        let app = XCUIApplication()
        openSeededPageImage(app)

        XCTAssertTrue(waitForCount(2, of: marks(app)), "Marken: \(marks(app).count)")
        let toggle = element("highlightOverlayToggle", in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "eingeblendet")

        toggle.tap()
        XCTAssertTrue(waitForCount(0, of: marks(app)), "Marken: \(marks(app).count)")
        XCTAssertEqual(toggle.value as? String, "ausgeblendet")
        // The lines can still be tapped without the marks.
        XCTAssertTrue(app.buttons["imageLine-1"].exists)

        toggle.tap()
        XCTAssertTrue(waitForCount(2, of: marks(app)))
        XCTAssertEqual(toggle.value as? String, "eingeblendet")
    }

    @MainActor
    func testAdjustHighlightPositionSavesTheNewFrame() throws {
        let app = XCUIApplication()
        openSeededPageImage(app)

        let line = app.buttons["imageLine-1"]
        XCTAssertTrue(line.waitForExistence(timeout: 5))
        line.tap()
        let highlightsButton = app.buttons["highlightsButton"]
        XCTAssertTrue(highlightsButton.waitForExistence(timeout: 5))
        highlightsButton.tap()

        let adjust = app.buttons["adjustHighlightRectButton-0"]
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertEqual(adjust.label, "Position anpassen")
        adjust.tap()

        let words = element("highlightRectWords", in: app)
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        // The seeded marker frame spans the whole line "Ort: Chloroplasten".
        XCTAssertEqual(words.label, "Erfasste Wörter: Ort: Chloroplasten")

        // Cancel changes nothing.
        app.buttons["cancelHighlightRectButton"].tap()
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        adjust.tap()
        XCTAssertTrue(words.waitForExistence(timeout: 10))

        // Drag the right edge to the middle of the frame: only "Ort:" stays inside.
        let frame = element("highlightRectFrame", in: app)
        XCTAssertTrue(frame.waitForExistence(timeout: 5))
        let start = frame.coordinate(withNormalizedOffset: CGVector(dx: 0.995, dy: 0.5))
        let end = frame.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.3, thenDragTo: end)
        XCTAssertEqual(words.label, "Erfasste Wörter: Ort:")

        app.buttons["saveHighlightRectButton"].tap()
        XCTAssertTrue(adjust.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["„Ort:“"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Von dir angelegt oder geändert."].exists)
    }
}

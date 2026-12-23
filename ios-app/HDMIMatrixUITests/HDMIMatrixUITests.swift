import XCTest

/// End-to-end UI tests against the demo matrix (`-ui-testing` forces demo
/// mode with throwaway settings, so runs are repeatable).
///
/// `testWalkthrough` doubles as the source of the user guide's screenshots:
/// each `snap("NN-name")` is saved in the test results, and
/// `scripts/capture_screenshots.sh` copies them into docs/ios-guide/images/.
final class HDMIMatrixUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["route-1-3"].waitForExistence(timeout: 15), "demo matrix never loaded")
    }

    // MARK: - Walkthrough (also produces the guide's screenshots)

    func testWalkthrough() throws {
        // Routing
        snap("01-routing")

        let macBookToLeft = app.buttons["route-1-2"]
        macBookToLeft.tap()
        expectSelected(macBookToLeft)
        snap("02-route-input")

        let rightPower = app.switches["output-2-power"]
        toggle(rightPower)
        expectValue(rightPower, "0")
        let preselectedWhileOff = app.buttons["route-2-1"]
        XCTAssertTrue(preselectedWhileOff.isEnabled, "sources should remain selectable while the output is off")
        preselectedWhileOff.tap()
        expectSelected(preselectedWhileOff)
        snap("03-output-power-off")
        toggle(rightPower)
        expectValue(rightPower, "1")

        // Audio
        let arc = app.segmentedControls["audio-arc"]
        scrollTo(arc)
        arc.buttons["Out-B"].tap()
        expectSelected(arc.buttons["Out-B"])
        snap("04-audio")
        app.swipeDown()

        // Rename an output
        app.buttons["output-1-name"].tap()
        let field = app.textFields["rename-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        replaceText(in: field, with: "Projector")
        snap("05-rename")
        app.buttons["Save"].tap()
        expectLabel(app.buttons["output-1-name"], contains: "Projector")

        // Inputs & EDID
        app.tabBars.buttons["Inputs"].tap()
        let edid = app.buttons["input-2-edid"]
        XCTAssertTrue(edid.waitForExistence(timeout: 5))
        snap("06-inputs")
        edid.tap()
        let preset = app.buttons["11  4K HDR 10Bit 2CH"]
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        snap("07-edid-menu")
        preset.tap()
        expectLabel(edid, contains: "4K HDR 10Bit 2CH")

        // Device
        app.tabBars.buttons["Device"].tap()
        let connection = app.buttons["connection-row"]
        XCTAssertTrue(connection.waitForExistence(timeout: 5))
        snap("08-device")
        connection.tap()
        XCTAssertTrue(app.switches["demo-toggle"].waitForExistence(timeout: 5))
        snap("09-connection-settings")
        app.buttons["Cancel"].tap()

        let reboot = app.buttons["Reboot matrix"]
        scrollTo(reboot)
        snap("10-danger-zone")
        reboot.tap()
        let confirm = app.buttons["Reboot"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        snap("11-reboot-confirm")
        confirm.tap()

        // A successful reboot is a heads-up, not an error.
        XCTAssertTrue(app.alerts["Heads up"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts["Couldn't do that"].exists)
        app.alerts["Heads up"].buttons["OK"].tap()
    }

    // MARK: - Focused checks

    func testHolidayThemeIsOptIn() {
        app.tabBars.buttons["Device"].tap()
        let mode = app.buttons["holiday-mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 5))
        // Off by default: no theme picker until a theme is asked for.
        expectLabel(mode, contains: "Off")
        XCTAssertFalse(app.buttons["holiday-preview"].exists)

        mode.tap()
        app.buttons["Always"].tap()
        let preview = app.buttons["holiday-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        preview.tap()
        app.buttons["Halloween"].tap()
        expectLabel(preview, contains: "Halloween")
        XCTAssertTrue(app.staticTexts["Showing the Halloween theme."].waitForExistence(timeout: 5))
        snap("12-holiday-theme")
    }

    /// Demo mode never contacts a device, so a cellular-only path must not block it
    /// or show a network message.
    func testDemoModeIgnoresNetworkIssues() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-network-issue", "cellular"]
        app.launch()
        XCTAssertTrue(app.buttons["route-1-3"].waitForExistence(timeout: 15), "demo matrix never loaded")
        XCTAssertFalse(app.staticTexts["This device is using cellular data. Join the Wi-Fi network the matrix is on."].exists)
        XCTAssertFalse(app.staticTexts["Can't reach the matrix"].exists)
    }

    func testCachedStateShowsWhileReconnecting() {
        app.terminate()
        app.launchArguments = ["-ui-testing", "-ui-testing-cached-state", "-ui-testing-slow-demo"]
        app.launch()
        // The cached copy shows at once, dimmed and read-only.
        XCTAssertTrue(app.staticTexts["Reconnecting…"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Showing the last known state."].exists)
        expectLabel(app.buttons["output-1-name"], contains: "Cached_TV")
        XCTAssertFalse(app.buttons["route-1-2"].isEnabled)
        // Live data replaces it and re-enables the controls.
        let gone = expectation(for: NSPredicate(format: "exists == false"),
                               evaluatedWith: app.staticTexts["Reconnecting…"])
        wait(for: [gone], timeout: 15)
        expectLabel(app.buttons["output-1-name"], contains: "Left")
        XCTAssertTrue(app.buttons["route-1-2"].isEnabled)
    }

    func testRenameRejectsInvalidNames() {
        app.buttons["output-2-name"].tap()
        let field = app.textFields["rename-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))

        replaceText(in: field, with: "TV")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "names under 3 characters are rejected")

        replaceText(in: field, with: "Living Room")
        XCTAssertFalse(app.buttons["Save"].isEnabled, "spaces are rejected")

        replaceText(in: field, with: "Living_Room")
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        app.buttons["Cancel"].tap()
        expectLabel(app.buttons["output-2-name"], contains: "Right")
    }

    func testRoutingSurvivesPolling() {
        let chip = app.buttons["route-2-4"]
        chip.tap()
        expectSelected(chip)
        // Outlive a couple of 3s polls: the route must stick, not flicker back.
        sleep(7)
        XCTAssertTrue(chip.isSelected)
        XCTAssertFalse(app.buttons["route-2-3"].isSelected)
    }

    func testFailedSaveKeepsSettingsOpen() {
        app.terminate()
        app.launchArguments.append("-ui-testing-save-error")
        app.launch()
        XCTAssertTrue(app.buttons["route-1-3"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Device"].tap()
        app.buttons["connection-row"].tap()
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["settings-error"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save"].isEnabled)
        snap("settings-save-error")
        app.buttons["Cancel"].tap()
    }

    func testConnectionAccessoryShowsDemo() {
        XCTAssertTrue(app.staticTexts["Connected"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Demo matrix"].exists)
    }

    // MARK: - Helpers

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func toggle(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        // Tap the switch's thumb end; a centered tap can land on the label area.
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
    }

    private func replaceText(in field: XCUIElement, with text: String) {
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2))
        field.typeText(text)
    }

    private func scrollTo(_ element: XCUIElement, maxSwipes: Int = 6) {
        var swipes = 0
        while !element.isHittable && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "couldn't scroll to \(element)")
        waitUntilStill(element)

        // XCUITest calls a row hittable even while it sits behind the floating
        // tab bar or the connection pill above it, and a tap there hits the pill
        // instead. How far one swipe scrolls varies run to run, so keep swiping
        // until the row is clear or the list can't scroll any further.
        var extra = 0
        while element.frame.maxY > bottomChromeTop() && extra < 3 {
            let before = element.frame
            app.swipeUp(velocity: .slow)
            waitUntilStill(element)
            extra += 1
            if element.frame == before { break }
        }
        if element.frame.maxY > bottomChromeTop() { logLayout(around: element) }
        XCTAssertLessThanOrEqual(element.frame.maxY, bottomChromeTop(),
                                 "\(element) is still behind the tab bar or connection pill with the list scrolled to its end")
    }

    /// The top of whatever floats over the bottom of the screen: the tab bar
    /// and, when it sits above the bar, the connection pill (the tab view's
    /// bottom accessory, about 15 pt taller than its text).
    private func bottomChromeTop() -> CGFloat {
        var top = app.windows.firstMatch.frame.maxY
        let tabBar = app.tabBars.firstMatch
        if tabBar.exists { top = min(top, tabBar.frame.minY) }
        let pill = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH 'Connected' OR label BEGINSWITH 'Connecting' OR label BEGINSWITH 'Connection lost'"
        )).firstMatch
        if pill.exists { top = min(top, pill.frame.minY - 16) }
        return top
    }

    /// Prints where `element` sits next to the bottom chrome, plus the whole
    /// hierarchy, so a failing CI log shows what a tap would hit. The CI
    /// artifacts aren't always reachable.
    private func logLayout(around element: XCUIElement) {
        print("layout: \(element.label) frame=\(element.frame) tabBar=\(app.tabBars.firstMatch.frame) bottomChromeTop=\(bottomChromeTop())")
        print("layout: app hierarchy follows\n\(app.debugDescription)")
    }

    /// Waits until `element` stops moving after a swipe.
    private func waitUntilStill(_ element: XCUIElement, timeout: TimeInterval = 3) {
        let deadline = Date().addingTimeInterval(timeout)
        var last = element.frame
        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.3)
            let now = element.frame
            if now == last { return }
            last = now
        }
    }

    private func expectSelected(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "isSelected == true")
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 5)
        XCTAssertEqual(result, .completed, "\(element) never became selected", file: file, line: line)
    }

    private func expectValue(_ element: XCUIElement, _ value: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "value == %@", value)
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 5)
        XCTAssertEqual(result, .completed, "\(element) value never became \(value)", file: file, line: line)
    }

    private func expectLabel(_ element: XCUIElement, contains text: String, file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let result = XCTWaiter.wait(for: [expectation(for: predicate, evaluatedWith: element)], timeout: 5)
        XCTAssertEqual(result, .completed, "\(element) label never contained \(text)", file: file, line: line)
    }
}

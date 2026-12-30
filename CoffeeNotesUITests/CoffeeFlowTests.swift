import XCTest

/// Runs with iPhone Duo folded. The library is temporary and empty on every launch.
final class CoffeeFlowTests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting"]
        app.launch()
    }

    @MainActor func testAddViewEditDelete() {
        shot("1-empty")
        app.buttons["New Coffee"].firstMatch.tap()
        let save = app.buttons["Save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        shot("2-new")
        type("Kiamutu Peaberry", into: "Name")
        type("Harbour Lane Roasters", into: "Roaster")
        shot("3-typing")
        save.tap()

        let row = app.staticTexts["Kiamutu Peaberry"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        shot("4-list")
        row.tap()
        XCTAssertTrue(text(containing: "Not added").waitForExistence(timeout: 5))
        shot("5-detail")

        app.buttons["Edit"].firstMatch.tap()
        type("Nyeri, Kenya", into: "Origin")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Nyeri, Kenya").waitForExistence(timeout: 5))

        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        shot("6-delete")
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["No Coffees Yet"].waitForExistence(timeout: 5))
    }

    @MainActor func testTastingNotesBecomeTags() {
        app.buttons["New Coffee"].firstMatch.tap()
        type("Kii", into: "Name")
        type("blueberry,", into: "Tasting Notes")
        XCTAssertTrue(app.buttons["Remove Blueberry"].firstMatch.waitForExistence(timeout: 5))
        type("dark chocolate\n", into: "Tasting Notes")
        XCTAssertTrue(app.buttons["Remove Dark Chocolate"].firstMatch.waitForExistence(timeout: 5))
        shot("t1-tags")
        app.buttons["Remove Dark Chocolate"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Dark Chocolate"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Remove Blueberry"].firstMatch.exists)
        // Saved without finishing the tag first.
        type("Jasmine", into: "Tasting Notes")
        app.buttons["Save"].firstMatch.tap()
        app.staticTexts["Kii"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Jasmine"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Blueberry"].exists)
        shot("t2-saved")

        app.buttons["BackButton"].firstMatch.tap()
        app.buttons["New Coffee"].firstMatch.tap()
        type("Halo", into: "Name")
        type("blue", into: "Tasting Notes")
        shot("t3-suggestions")
        app.buttons["Add Blueberry"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Blueberry"].firstMatch.waitForExistence(timeout: 5))
        for _ in 0..<3 where !app.buttons["Add Bag"].isHittable { drag(from: 0.42, to: 0.12) }
        app.buttons["Add Bag"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Bag"].firstMatch.waitForExistence(timeout: 5))
        shot("t4-bags")
        app.buttons["Remove Bag"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Bag"].firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.datePickers.count, 1)
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Halo"].waitForExistence(timeout: 5))
    }

    @MainActor func testRecipeForEveryMethod() {
        app.buttons["New Coffee"].firstMatch.tap()
        type("Kii", into: "Name")
        type("250", into: "Bag Size, g")
        app.buttons["Add Bag"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Bag"].firstMatch.waitForExistence(timeout: 5))
        shot("r1-bag-fields")
        app.buttons["Save"].firstMatch.tap()
        app.staticTexts["Kii"].firstMatch.tap()
        XCTAssertTrue(text(containing: "2 bags · 500 g").waitForExistence(timeout: 5))

        newRecipe()
        shot("r2-v60-empty")
        type("18", into: "Coffee, g")
        type("300", into: "Total Brew Water, g")
        type("24 clicks", into: "Grind Size")
        XCTAssertTrue(text(containing: "16.7").exists || text(containing: "16,7").exists)
        shot("r3-ratio")
        type("45", into: "Bloom Water, g")
        type("93", into: "Bloom Temperature, °C")
        type("40", into: "Bloom Duration, s")
        shot("r3-v60-keyboard")
        type("94", into: "Brew Temperature, °C")
        type("3", into: "Number of Pours")
        type("2", into: "Brew Time, minutes")
        type("45", into: "Brew Time, seconds")
        saveRecipe(showing: "3 pours")

        newRecipe("Hario Switch")
        shot("r4-switch-pours")
        type("92", into: "Brew Temperature, °C")
        type("Closed for the bloom", into: "Switch Usage")
        saveRecipe(showing: "92 °C")

        newRecipe("Hario Switch")
        let toggle = app.switches["Water First, Then Grounds"].firstMatch
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        type("2", into: "Switch Time, minutes")
        type("3", into: "Total Brew Time, minutes")
        shot("r5-switch-water-first")
        saveRecipe(showing: "Water first")

        newRecipe("Fellow Aiden")
        type("Light Roast", into: "Profile Name")
        shot("r6-aiden")
        saveRecipe(showing: "Light Roast")

        newRecipe("Other")
        XCTAssertFalse(app.buttons["Save"].firstMatch.isEnabled)
        type("AeroPress", into: "Name of the Method")
        shot("r7-other")
        saveRecipe(showing: "AeroPress")
        shot("r8-coffee-bottom")

        app.swipeDown()
        shot("r9-coffee-top")
        open("3 pours")
        XCTAssertFalse(app.buttons["Edit"].exists)
        shot("r10-recipe")
        // Tapping a value replaces it.
        type("20", into: "Coffee, g")
        XCTAssertEqual(app.textFields["Coffee, g"].firstMatch.value as? String, "20")
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 5))
        shot("r12-tap-value")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Done"].firstMatch.waitForNonExistence(timeout: 5))
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(text(containing: "20 g · 1:15").waitForExistence(timeout: 5))

        // Changing the method and back again on the page keeps what was typed.
        open("3 pours")
        app.swipeUp()
        shot("r11-method")
        choose("Fellow Aiden")
        XCTAssertTrue(app.staticTexts["Fellow Aiden"].firstMatch.waitForExistence(timeout: 5))
        shot("r13-method-changed")
        choose("V60")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(text(containing: "3 pours · 2:45").waitForExistence(timeout: 5))

        open("Water first")
        app.swipeUp()
        shot("r14-water-first")
        app.buttons["BackButton"].firstMatch.tap()
        open("AeroPress")
        type(" Go", into: "Name of the Method")
        shot("r15-other")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(text(containing: "AeroPress").waitForExistence(timeout: 5))
        XCTAssertTrue(text(containing: " Go").exists || text(containing: "Go").exists)
    }

    /// Someone has to fold, unfold and turn the simulator in Device Hub when the log asks for it, because
    /// a test can't. Set TEST_RUNNER_FOLDS=1 to run it.
    @MainActor func testUnfoldingKeepsPageAndText() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FOLDS"] != nil, "Needs folding by hand")
        for name in ["Kii", "Halo Beriti"] {
            app.buttons["New Coffee"].firstMatch.tap()
            type(name, into: "Name")
            app.buttons["Save"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[name].firstMatch.waitForExistence(timeout: 5))
        }
        pose(.open)
        shot("u1-nothing-chosen")

        // The list stays beside the coffee.
        app.staticTexts["Kii"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Not added").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Halo Beriti"].firstMatch.isHittable)
        shot("u2-coffee")

        newRecipe()
        shot("u3-new-recipe")
        type("18", into: "Coffee, g")
        type("300", into: "Total Brew Water, g")
        saveRecipe(showing: "18 g")
        shot("u4-saved")
        app.staticTexts["V60"].firstMatch.tap()
        XCTAssertTrue(app.textFields["Coffee, g"].waitForExistence(timeout: 5))
        sleep(1)
        shot("u5-brew")
        // Both cards start at the same height, below the name.
        let left = app.cells.containing(.textField, identifier: "Coffee, g").firstMatch
        let right = app.cells.containing(.textField, identifier: "Bloom Water, g").firstMatch
        XCTAssertEqual(left.frame.minY, right.frame.minY, accuracy: 1)
        XCTAssertGreaterThan(left.frame.minY, app.staticTexts["V60"].firstMatch.frame.maxY)
        XCTAssertFalse(app.staticTexts["Halo Beriti"].firstMatch.isHittable)

        // Fold while typing, then unfold again.
        type("24", into: "Grind Size")
        shot("u6-typing")
        pose(.closed)
        XCTAssertEqual(app.textFields["Grind Size"].value as? String, "24")
        XCTAssertEqual(app.textFields["Coffee, g"].value as? String, "18")
        XCTAssertFalse(app.buttons["Done"].exists)
        shot("u7-folded")
        type("5", into: "Grind Size")
        pose(.open)
        shot("u8-unfolded-again")
        let grind = try XCTUnwrap(app.textFields["Grind Size"].value as? String)
        XCTAssertTrue(grind.contains("5") && grind.contains("24"), grind)
        shot("u8-unfolded-again")
        pose(.upright)
        shot("u9-upright")
        pose(.open)

        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Halo Beriti"].firstMatch.waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertTrue(app.staticTexts["Halo Beriti"].firstMatch.isHittable)
        shot("u10-back")

        // Half-filled forms survive too.
        app.buttons["Edit"].firstMatch.tap()
        type("Nyeri", into: "Origin")
        pose(.closed)
        XCTAssertEqual(app.textFields["Origin"].value as? String, "Nyeri")
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Nyeri").waitForExistence(timeout: 5))
        shot("u11-coffee-folded")
        pose(.upright)
        shot("u12-coffee-upright")

        // Deleting the open coffee empties the page beside the list.
        pose(.open)
        shot("u12b-open-again")
        app.cells.containing(.staticText, identifier: "Kii").firstMatch.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        app.alerts.buttons["Delete"].tap()
        XCTAssertTrue(app.staticTexts["Choose a Coffee"].waitForExistence(timeout: 5))
        app.staticTexts["Halo Beriti"].firstMatch.tap()
        XCTAssertTrue(text(containing: "Not added").waitForExistence(timeout: 5))
        shot("u13-deleted")
    }

    @MainActor func testKeyboardUnfolded() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FOLDS"] != nil, "Needs folding by hand")
        app.buttons["New Coffee"].firstMatch.tap()
        type("Kii", into: "Name")
        app.buttons["Save"].firstMatch.tap()
        app.staticTexts["Kii"].firstMatch.tap()
        newRecipe()
        type("18", into: "Coffee, g")
        type("300", into: "Total Brew Water, g")
        saveRecipe(showing: "18 g")
        app.staticTexts["V60"].firstMatch.tap()
        pose(.open)
        type("24", into: "Grind Size")
        assertAboveKeyboard("Grind Size")
        app.buttons["Done"].firstMatch.tap()
        sleep(1)
        type("3", into: "Number of Pours")
        assertAboveKeyboard("Number of Pours")
        app.buttons["Done"].firstMatch.tap()
        pose(.upright)
        type("5", into: "Number of Pours")
        assertAboveKeyboard("Number of Pours")
        XCTAssertGreaterThan(app.textFields["Number of Pours"].frame.minY, app.textFields["Grind Size"].frame.maxY)
    }

    @MainActor private func assertAboveKeyboard(_ field: String) {
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertLessThan(app.textFields[field].frame.maxY, app.keyboards.firstMatch.frame.minY)
        shot("k-\(field)-\(Int(app.windows.firstMatch.frame.width))")
    }

    private enum Pose: String {
        case closed, open, upright

        var size: CGSize {
            switch self {
            case .closed: CGSize(width: 466, height: 678)
            case .open: CGSize(width: 951, height: 669)
            case .upright: CGSize(width: 669, height: 951)
            }
        }
    }

    @MainActor private func pose(_ pose: Pose) {
        print("POSE \(pose.rawValue)")
        fflush(stdout)
        let deadline = Date.now + 60
        while app.windows.firstMatch.frame.size != pose.size, Date.now < deadline { sleep(1) }
        XCTAssertEqual(app.windows.firstMatch.frame.size, pose.size)
        sleep(2)
    }

    @MainActor private func open(_ summary: String) {
        let row = text(containing: summary)
        for _ in 0..<3 where !(row.exists && row.isHittable) { app.swipeUp() }
        for _ in 0..<3 where !(row.exists && row.isHittable) { app.swipeDown() }
        row.tap()
        XCTAssertTrue(app.textFields["Coffee, g"].firstMatch.waitForExistence(timeout: 5), summary)
    }

    @MainActor private func choose(_ method: String) {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Method'")).firstMatch.tap()
        app.buttons[method].firstMatch.tap()
    }

    @MainActor private func newRecipe(_ method: String? = nil) {
        let add = app.buttons["Add Recipe"].firstMatch
        for _ in 0..<4 where !add.exists || !add.isHittable { app.swipeUp() }
        add.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForExistence(timeout: 5))
        if let method {
            choose(method)
        }
    }

    @MainActor private func saveRecipe(showing summary: String) {
        app.buttons["Save"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Save"].firstMatch.waitForNonExistence(timeout: 5))
        for _ in 0..<3 where !text(containing: summary).exists { app.swipeUp() }
        XCTAssertTrue(text(containing: summary).waitForExistence(timeout: 5), summary)
    }

    /// Needs a bag photo as the newest picture in the simulator's photo library.
    @MainActor func testPhotoFillsForm() {
        app.buttons["New Coffee"].firstMatch.tap()
        app.buttons["Choose Photo"].tap()
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20))
        photo.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Found'"))
            .firstMatch.waitForExistence(timeout: 90))
        shot("7-scanned")
        app.swipeUp()
        shot("8-scanned-bottom")
        app.swipeDown()
        if !app.buttons["Save"].firstMatch.isEnabled { type("Kiamutu Peaberry", into: "Name") }
        app.buttons["Save"].firstMatch.tap()
        let row = app.cells.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        shot("9-list-photo")
        row.tap()
        XCTAssertTrue(app.buttons["Edit"].firstMatch.waitForExistence(timeout: 5))
        shot("10-detail-photo")
        app.swipeUp()
        shot("11-detail-bottom")
    }

    @MainActor private func type(_ text: String, into label: String) {
        let field = app.descendants(matching: .any)
            .matching(NSPredicate(format: "(elementType == %d OR elementType == %d) AND label == %@",
                                  XCUIElement.ElementType.textField.rawValue,
                                  XCUIElement.ElementType.textView.rawValue, label)).firstMatch
        // A long form only loads the rows near the screen, so look further down, then further up.
        _ = field.waitForExistence(timeout: 2)
        for step in 0..<14 where !(field.exists && field.isHittable) {
            step < 6 ? drag(from: 0.42, to: 0.12) : drag(from: 0.2, to: 0.45)
        }
        XCTAssertTrue(field.exists, label)
        field.tap()
        field.typeText(text)
    }

    /// Drags above the keyboard, where an ordinary swipe would land on the keys.
    @MainActor private func drag(from start: CGFloat, to end: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: start))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: end)))
    }

    @MainActor private func text(containing text: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    @MainActor private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

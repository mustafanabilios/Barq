import XCTest

/// Chooses files and photos with a real finger, again and again. Whatever is chosen has to reach the next
/// screen every single time. scripts/pick_test.sh puts the files in place and runs it.
final class PickTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-onboarded", "YES", "-sawIntro", "YES", "-deviceName", "Tester", "-nosplash", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
    }

    func testFilesArrive() { repeatPicking("Files", rounds: 10, pick: pickFiles) }
    func testPhotosArrive() { repeatPicking("Photos", rounds: 6, pick: pickPhotos) }

    private func repeatPicking(_ kind: String, rounds: Int, pick: (Int) -> Bool) {
        var lost = 0, tried = 0
        for round in 1...rounds {
            button("Send").tap()
            guard button(kind).waitForExistence(timeout: 10) else { note("\(kind) \(round): no button"); break }
            button(kind).tap()
            guard pick(round % 3 + 1) else {
                note("\(kind) \(round): could not use the picker\n" + String(app.debugDescription.prefix(9000)))
                XCTFail("picker")
                return
            }
            tried += 1
            let began = Date()
            if app.staticTexts["Who gets it?"].waitForExistence(timeout: 15) {
                note(String(format: "%@ %d: %d chosen, arrived after %.1f s", kind, round, round % 3 + 1, Date().timeIntervalSince(began)))
                button("Back").tap()
            } else {
                lost += 1
                note("\(kind) \(round): \(round % 3 + 1) chosen, LOST\n" + (lost == 1 ? String(app.debugDescription.prefix(7000)) : ""))
                look("\(kind)-\(round)-lost")
                // The picker is still there: that was the finger's fault, not the app's.
                if app.buttons["Cancel"].exists, app.buttons["Cancel"].isHittable { app.buttons["Cancel"].tap() }
            }
            if button("Back").waitForExistence(timeout: 5) { button("Back").tap() }
            _ = button("Send").waitForExistence(timeout: 5)
        }
        note("\(kind): \(tried - lost) of \(tried) arrived")
        XCTAssertEqual(lost, 0)
        XCTAssertEqual(tried, rounds)
    }

    private func button(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@ OR label == %@", name, name)).firstMatch
    }

    private func pickFiles(_ count: Int) -> Bool {
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS 'report'"))
        // The first time the picker may open somewhere else.
        if !file.firstMatch.waitForExistence(timeout: 8) {
            for step in ["Browse", "Browse", "On My iPhone", "Barq"] {
                let place = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", step, step + ",")).allElementsBoundByIndex.last { $0.isHittable }
                place?.tap()
                if file.firstMatch.waitForExistence(timeout: 3) { break }
            }
        }
        guard file.firstMatch.waitForExistence(timeout: 5) else { return false }
        sleep(1)
        for index in 0..<count { file.element(boundBy: index).tap() }
        look("Files-\(count)-chosen")
        let open = app.buttons["Open"]
        note("picker: \(file.count) files, open button: \(open.exists)")
        if open.waitForExistence(timeout: 3), open.isEnabled { open.tap() }
        return true
    }

    private func pickPhotos(_ count: Int) -> Bool {
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo' OR identifier == 'PXGGridLayout-Info'"))
        guard photo.firstMatch.waitForExistence(timeout: 25) else { return false }
        sleep(2)
        for index in 0..<count { photo.element(boundBy: index).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        look("Photos-\(count)-chosen")
        let add = app.buttons["Add"]
        guard add.waitForExistence(timeout: 5) else { return false }
        add.tap()
        return true
    }

    /// What the finger saw, for scripts/pick_test.sh.
    private func look(_ name: String) {
        try? FileManager.default.createDirectory(atPath: "/tmp/barq-pick", withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.4)?.write(to: URL(fileURLWithPath: "/tmp/barq-pick/\(name).jpg"))
    }

    private func note(_ text: String) { print("PICK " + text) }
}

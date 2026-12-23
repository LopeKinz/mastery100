import XCTest

/// Walks through the app in the simulator and leaves pictures and an accessibility report in /tmp/preview. Somebody looks
/// at the pictures; what has to be true whatever it looks like is asserted and turns the run red.
@MainActor
final class PreviewTests: XCTestCase {
    private let output = URL(fileURLWithPath: ProcessInfo.processInfo.environment["PREVIEW_OUTPUT"] ?? "/tmp/preview")
    private let states = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("states")
    private var app: XCUIApplication!
    private static let large = "UICTContentSizeCategoryAccessibilityL"

    override func setUp() async throws {
        continueAfterFailure = true
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    }

    /// Starts the app with a prepared profile on a certain screen (the format of Router.save()).
    private func open(_ state: String?, tab: String, _ path: [[String: Any]] = [], sheet: [String: Any]? = nil, textSize: String? = nil, sentence: String? = nil, model: String? = nil, after seconds: Int = 3) throws {
        let progress = FileManager.default.temporaryDirectory.appendingPathComponent("progress-\(UUID().uuidString).json")
        if let state { try FileManager.default.copyItem(at: states.appendingPathComponent(state + ".json"), to: progress) }
        var place: [String: Any] = ["tab": tab, "paths": [tab, path]]
        if let sheet { place["sheet"] = sheet }
        let hex = try JSONSerialization.data(withJSONObject: place).map { String(format: "%02x", $0) }.joined()
        app = XCUIApplication()
        app.launchEnvironment = ["PREVIEW_PROGRESS": progress.path, "PREVIEW_FRESH": "1"]
        app.launchArguments = ["-lastPlace", "<\(hex)>", "-lastPlaceTrying", "NO"]
        if let sentence { app.launchArguments += ["-builderSentence", sentence] }
        if let model { app.launchEnvironment["PREVIEW_MODEL"] = model; app.launchEnvironment["PREVIEW_MODEL_SECONDS"] = "\(seconds)" }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launch()
        XCTAssert(app.wait(for: .runningForeground, timeout: 20))
        sleep(5)  // pictures come from the network
    }

    private func picture(_ name: String) throws { try XCUIScreen.main.screenshot().pngRepresentation.write(to: output.appendingPathComponent(name + ".png")) }

    /// The first view and the next ones further down.
    private func pictures(_ name: String, pages: Int = 1) throws {
        try picture(name + "-1")
        guard pages > 1 else { return }
        for page in 2...pages {
            app.swipeUp(velocity: .slow)
            sleep(2)
            try picture("\(name)-\(page)")
        }
    }

    /// The report is a by-product: on a slow machine the audit gives up with an error, and the pictures after it still count.
    private func audit(_ name: String) {
        var lines: [String] = []
        do {
            try app.performAccessibilityAudit { issue in
                lines.append("\(name): \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame.debugDescription ?? "-")")
                return true
            }
        } catch {
            lines.append("\(name): audit incomplete, \(error.localizedDescription)")
        }
        let file = output.appendingPathComponent("accessibility.txt"), old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (old + lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
    }

    /// Scrolls to a button and taps it.
    @discardableResult private func tap(_ label: String) -> Bool {
        let button = app.buttons[label].firstMatch
        for _ in 0..<8 where !(button.exists && button.isHittable) { app.swipeUp(velocity: .slow) }
        guard button.exists, button.isHittable else { XCTFail("no button “\(label)”"); return false }
        button.tap()
        sleep(1)
        return true
    }

    /// Pulls a row of chips to the left until one of them can be tapped.
    private func reach(_ label: String, inRowOf first: String) {
        let chip = app.buttons[label].firstMatch, row = app.buttons[first].firstMatch
        guard chip.waitForExistence(timeout: 5) else { return XCTFail("no chip “\(label)”") }
        let y = row.frame.midY, screen = app.windows.firstMatch
        for _ in 0..<8 where chip.frame.maxX > screen.frame.width - 8 {
            let start = screen.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: screen.frame.width * 0.8, dy: y))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: -screen.frame.width * 0.5, dy: 0)))
            sleep(1)
        }
        chip.tap()
        sleep(2)
    }

    /// iOS has ended the app. Without the arguments of the first start it finds only what it has saved itself.
    private func restart() {
        app.terminate()
        app.launchArguments = []
        for name in ["PREVIEW_FRESH", "PREVIEW_MODEL"] { app.launchEnvironment[name] = nil }
        app.launch()
        sleep(5)
    }

    private func has(_ text: String) -> Bool { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: 5) }

    // MARK: - What has to be true

    /// iOS ends the app while the game runs. Hours later the same sheet is there with the same numbers, and the match can still be taken back.
    func testComesBackWhereItWas() throws {
        try open("middle", tab: "now")
        tap("Enter result")
        XCTAssert(has("After the match"), "the sheet opens")
        reach("Stormwave 38", inRowOf: "Stormwave 31, as before")
        XCTAssert(has("38 of 50"), "a tap counts at once")
        try picture("restart-before")
        restart()
        try picture("restart-after")
        XCTAssert(has("After the match") && has("38 of 50"), "after the restart the same sheet with the same number")
        XCTAssert(app.buttons["Stormwave 31, as before"].firstMatch.exists, "the row still starts where it started")
        tap("Undo this match")
        XCTAssert(has("31 of 50"), "and the match can be taken back")
    }

    /// What Apple's model would say. GitHub's Macs do not have it, so its answer is played.
    private static let answer = #"{"damage": 0, "range": 0, "accuracy": 3, "mobility": 3, "handling": 2, "wanted": ["suppressor"], "unwanted": []}"#

    /// The finished list of parts is read next to the game, so it has to be there again as well.
    func testBuilderComesBack() throws {
        // By hand and not by a start argument: only what the player opens is written down.
        try open("middle", tab: "weapons", [["weapon": ["_0": "han-86"]]], model: Self.answer)
        app.buttons["Attachments"].firstMatch.tap(); sleep(1); tap("Put one together")
        app.buttons["Fast for small maps, no laser"].firstMatch.tap()
        XCTAssert(app.buttons["No laser"].waitForExistence(timeout: 5) && app.buttons["Close range"].exists, "the sentence is understood")
        XCTAssert(has("I put this on"), "and there is a weapon")
        app.buttons["Close range"].firstMatch.tap(); sleep(1)
        XCTAssertFalse(app.buttons["Close range"].isSelected, "what was meant differently can be struck out")
        XCTAssert(app.buttons["Suppressor"].waitForExistence(timeout: 10) && !app.buttons["Suppressor"].isSelected, "Apple's model only offers what it has read")
        XCTAssertFalse(app.buttons["Close range"].isSelected, "and what was struck out meanwhile stays struck out")
        app.buttons["Suppressor"].firstMatch.tap(); sleep(1)
        tap("Put it together")
        XCTAssert(app.buttons["Suppressor"].isSelected && !app.buttons["Close range"].isSelected, "the button for the same sentence keeps what was chosen")
        restart()
        XCTAssert(app.buttons["No laser"].waitForExistence(timeout: 5) && has("I put this on"), "after the restart the sentence and the weapon are there again")
        XCTAssertFalse(app.buttons["Close range"].isSelected, "and what was struck out still is")
        XCTAssert(app.buttons["Suppressor"].isSelected && !app.buttons["More accuracy"].isSelected, "as is what was taken in from Apple's model")
        try picture("builder-restart")
    }

    /// Apple's model may take long. The weapon is there without it, and after 20 seconds the app no longer waits.
    func testNobodyWaitsForTheModel() throws {
        try open("middle", tab: "weapons", [["builder": ["weapon": "han-86"]]], model: Self.answer, after: 60)
        app.buttons["Fast for small maps, no laser"].firstMatch.tap()
        XCTAssert(has("is reading it"), "it says that Apple's model is still reading")
        XCTAssert(app.buttons["Put it together"].isEnabled && has("I put this on"), "the weapon is there and nothing is locked meanwhile")
        try picture("builder-while-reading")
        XCTAssert(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "is reading it")).firstMatch.waitForNonExistence(timeout: 30), "it does not read forever")
    }

    /// Single words would put the scope on. Only the network in the app knows what "cut" means.
    func testReadsWholeSentences() throws {
        try open("middle", tab: "weapons", [["builder": ["weapon": "m4"]]], sentence: "cut the scope, keep the bipod")
        XCTAssert(app.buttons["No scope"].waitForExistence(timeout: 5) && app.buttons["Bipod"].exists, "the network is in the app and reads the sentence")
        try picture("builder-sentence")
        try open("middle", tab: "weapons", [["builder": ["weapon": "m4"]]], sentence: "my buddy says hello", model: Self.answer)
        XCTAssert(app.buttons["More accuracy"].waitForExistence(timeout: 10) && app.buttons["More accuracy"].isSelected && has("I put this on"), "where the app understands nothing, Apple's model does")
        try picture("builder-model")
    }

    /// The knob of the fader follows the finger, and a tap on it asks for the number.
    func testFader() throws {
        try open("middle", tab: "weapons", [["weapon": ["_0": "han-86"]]])
        app.buttons["Camos"].firstMatch.tap(); sleep(1)
        let knob = app.descendants(matching: .any)["Weapon level"].firstMatch
        for _ in 0..<4 where !(knob.exists && knob.isHittable) { app.swipeUp(velocity: .slow); sleep(1) }
        guard knob.exists, let before = knob.value as? String else { return XCTFail("there is no knob") }
        let place = knob.frame, middle = knob.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: 0, dy: -52)))
        sleep(1)
        try picture("fader")
        XCTAssertNotEqual(knob.value as? String, before, "the level follows the finger")
        XCTAssert(knob.frame.midY < place.midY - 30, "the knob moves, and not the page")
        knob.tap(); sleep(1)
        XCTAssert(app.alerts["Weapon level"].waitForExistence(timeout: 5), "a tap asks for the number")
    }

    /// The first start: choosing a weapon keeps the sheet open, and it says what is still missing.
    func testFirstWeapon() throws {
        try open(nil, tab: "now", sheet: ["start": [String: Any]()])
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Choose a weapon")).firstMatch.tap(); sleep(1)
        app.buttons["Assault rifles"].firstMatch.tap(); sleep(1); app.buttons["Han 86"].firstMatch.tap(); sleep(2)
        XCTAssert(has("Where are you?") && has("Its level is still missing"), "the sheet stays and asks for the level")
        try picture("start-weapon")
        restart()
        XCTAssert(has("Its level is still missing"), "the weapon is still chosen after a restart")
    }

    /// In airplane mode everything but the pictures works. The data is in the app, so nothing here waits for the network.
    func testStartsWithoutWaiting() throws {
        try open(nil, tab: "now")
        XCTAssert(has("Which weapon do you play?"), "the first start asks for a weapon")
        try open("early", tab: "now")
        XCTAssertFalse(app.buttons["Axion"].exists, "a locked weapon is not suggested")
        XCTAssert(has("more weapon levels"), "with nothing to count it says how many levels are missing")
    }

    // MARK: - Pictures

    func testNow() throws {
        try open(nil, tab: "now"); try pictures("now-first-start")
        try open("middle", tab: "now"); XCTAssert(has("Daily: Suppressed"), "the dailies of today count along"); try pictures("now", pages: 3); audit("now")
        try open("gold", tab: "now"); try picture("now-gold")
        try open("one-gold", tab: "now"); try picture("now-next-weapon"); XCTAssert(has("7 more gold ones"), "one gold weapon is not the end")
        try open("mastery", tab: "now"); try picture("now-mastery")
        try open("early", tab: "now"); try picture("now-levels")
        try open("no-level", tab: "now"); try picture("now-question")
        try open("middle", tab: "now", textSize: Self.large); try pictures("now-large-text", pages: 3)
    }

    func testWeapons() throws {
        try open("middle", tab: "weapons"); try pictures("weapons", pages: 3); audit("weapons")
        for part in ["Camos", "Attachments", "Stats"] {
            try open("middle", tab: "weapons", [["weapon": ["_0": "han-86"]]])
            app.buttons[part].firstMatch.tap(); sleep(2)
            try pictures("weapon-\(part.lowercased())", pages: 4); audit("weapon-\(part.lowercased())")
        }
        try open("middle", tab: "weapons", [["weapon": ["_0": "jak-12"]]]); app.buttons["Camos"].firstMatch.tap(); sleep(2); try picture("weapon-jak")
        try open("middle", tab: "weapons", [["weapon": ["_0": "pila"]]]); try pictures("weapon-launcher", pages: 2)
        try open("middle", tab: "weapons", [["camos": [String: Any]()]]); try pictures("camos", pages: 3)
        try open("middle", tab: "weapons", [["attachment": ["_0": "fss-is300"]]]); try pictures("attachment", pages: 2)
        try open("middle", tab: "weapons", [["weapon": ["_0": "han-86"]]], textSize: Self.large); try pictures("weapon-large-text", pages: 4)
    }

    func testBuilder() throws {
        for way in ["In your words", "By what matters", "For a camo", "Improve mine", "Three to compare"] {
            try open("middle", tab: "weapons", [["weapon": ["_0": "han-86"]], ["builder": ["weapon": "han-86"]]])
            reach(way, inRowOf: "In your words")
            if way == "In your words" { app.buttons["Fast for small maps, no laser"].firstMatch.tap(); sleep(3) }
            if way == "By what matters" { app.buttons["Accuracy: Most of all"].firstMatch.tap(); sleep(1) }
            try pictures("builder-\(way.lowercased().replacingOccurrences(of: " ", with: "-"))", pages: 3)
        }
        audit("builder")
        try open("middle", tab: "weapons", [["builder": ["weapon": "m4"]]], textSize: Self.large)
        app.buttons["Fast for small maps, no laser"].firstMatch.tap(); sleep(4)
        try pictures("builder-large-text", pages: 3)
    }

    func testMaps() throws {
        try open("middle", tab: "maps"); try pictures("maps", pages: 3); audit("maps")
        try open("middle", tab: "maps", [["map": ["_0": "cachette"]]]); try pictures("map", pages: 2)
        try open("middle", tab: "maps", [["mode": ["_0": "hardpoint"]]]); try pictures("mode", pages: 2)
    }

    func testProgress() throws {
        try open("middle", tab: "progress"); try pictures("progress", pages: 4); audit("progress")
        try open("mastery", tab: "progress"); try picture("progress-mastery")
        for page in ["operators", "reticles", "levels"] { try open("middle", tab: "progress", [[page: [String: Any]()]]); try pictures(page, pages: 2) }
        try open("middle", tab: "progress", [["cardSets": [String: Any]()], ["cards": ["_0": "objective"]]]); try picture("cards"); app.navigationBars.buttons.firstMatch.tap(); sleep(2); try picture("card-sets")
    }

    func testSearch() throws {
        try open("middle", tab: "search"); try picture("search"); audit("search")
        let field = app.searchFields.firstMatch
        if field.waitForExistence(timeout: 5) { field.tap(); field.typeText("stormwafe"); sleep(3); try picture("search-results") }
        XCTAssert(has("Stormwave"), "one wrong letter is forgiven")
        try open("middle", tab: "search", [["kind": ["_0": "mounted"]]]); try pictures("kind", pages: 3)
        try open("middle", tab: "search", [["event": ["_0": "war-on-christmas"]]]); try pictures("event", pages: 2)
    }

    func testSheets() throws {
        try open("middle", tab: "now", sheet: ["settings": [String: Any]()]); try pictures("settings", pages: 3); audit("settings")
        try open(nil, tab: "now", sheet: ["start": [String: Any]()]); try pictures("start", pages: 2)
        try open("middle", tab: "now", sheet: ["dailies": [String: Any]()]); try pictures("dailies", pages: 2)
        try open("middle", tab: "now", sheet: ["goal": [String: Any]()]); try picture("goal")
        try open("middle", tab: "weapons", sheet: ["enter": ["weapon": "m4"]]); try picture("enter")
        try open("middle", tab: "now"); tap("Enter result"); try picture("match"); audit("match")
    }
}

import XCTest
import ObjectiveC

/// Drives the app like a person would, for the App Review screen recording:
/// launch, watch, swing, switch ballparks, Home Run Derby, settings.
final class DemoWalkthrough: XCTestCase {

    override func setUp() {
        continueAfterFailure = true
        // The game animates nonstop, so never wait for the app to go idle.
        if let cls = NSClassFromString("XCUIApplicationProcess") {
            for name in ["waitForQuiescenceIncludingAnimationsIdle:", "waitForQuiescenceIncludingAnimationsIdle:isPreEvent:"] {
                if let m = class_getInstanceMethod(cls, NSSelectorFromString(name)) {
                    let noop: @convention(block) (AnyObject, Bool, Bool) -> Void = { _, _, _ in }
                    method_setImplementation(m, imp_implementationWithBlock(noop))
                }
            }
        }
    }

    func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    func tapButton(_ app: XCUIApplication, containing words: [String], fallback: CGVector) {
        for w in words {
            let b = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@", w, w)).firstMatch
            if b.exists { b.tap(); print("tapped button '\(w)'"); return }
        }
        print("fallback tap at \(fallback)")
        app.coordinate(withNormalizedOffset: fallback).tap()
    }

    func tapRow(_ app: XCUIApplication, _ text: String) {
        let b = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        var tries = 0
        while !(b.exists && b.isHittable) && tries < 4 { app.swipeUp(); pause(0.8); tries += 1 }
        if b.exists { b.tap(); print("tapped '\(text)'") }
        else { print("NOT FOUND '\(text)'\n" + app.debugDescription) }
    }

    func testWalkthrough() {
        let app = XCUIApplication()
        app.launch()
        pause(9)                                     // the game plays by itself
        print(app.debugDescription)

        let field = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
        for _ in 0..<4 { field.tap(); pause(3.2) }   // tap to swing

        // Menu → switch ballpark
        tapButton(app, containing: ["line.3.horizontal", "Menu", "More"], fallback: CGVector(dx: 0.08, dy: 0.075))
        pause(2.5)
        tapRow(app, "Denver")
        pause(7)
        for _ in 0..<3 { field.tap(); pause(3.2) }

        // Menu → Home Run Derby → pick a hitter
        tapButton(app, containing: ["line.3.horizontal", "Menu", "More"], fallback: CGVector(dx: 0.08, dy: 0.075))
        pause(2.5)
        tapRow(app, "Home Run Derby")
        pause(2.5)
        tapRow(app, "Power")
        pause(4)
        for _ in 0..<6 { field.tap(); pause(3.0) }

        // Menu → back to a regular game at another park
        tapButton(app, containing: ["line.3.horizontal", "Menu", "More"], fallback: CGVector(dx: 0.08, dy: 0.075))
        pause(2.5)
        tapRow(app, "San Francisco")
        pause(6)

        // Settings
        tapButton(app, containing: ["gearshape", "Settings", "gear"], fallback: CGVector(dx: 0.92, dy: 0.075))
        pause(3)
        app.swipeUp(); pause(2.5)
        app.swipeUp(); pause(2.5)
        app.swipeUp(); pause(3)
        app.swipeDown(); pause(1.5)
        let done = app.buttons["Done"]
        if done.exists { done.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))) }
        pause(6)
    }

    /// "Want in? Just tap and you're up": a night game at 10:00, then taps to take over and swing.
    func testTapToSwing() {
        let app = XCUIApplication()
        app.launchArguments = ["-shot", "game", "-shotPark", "la", "-shotSky", "night", "-shotClock", "22:00"]
        app.launch()
        pause(7)
        let field = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80))
        for _ in 0..<6 { field.tap(); pause(2.6) }
        pause(3)
    }
}

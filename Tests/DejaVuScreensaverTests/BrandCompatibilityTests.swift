import AppKit
import XCTest
@testable import DejaVuScreensaver

final class BrandCompatibilityTests: XCTestCase {
    func testRebrandRetainsUpdateIdentity() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let info = try XCTUnwrap(PropertyListSerialization.propertyList(
            from: Data(contentsOf: root.appendingPathComponent("Resources/Info.plist")),
            format: nil
        ) as? [String: Any])
        XCTAssertEqual(info["CFBundleDisplayName"] as? String, "Screen Savor")
        XCTAssertEqual(info["CFBundleIdentifier"] as? String, "io.github.dejavuscreensaver.DejaVuScreensaver")
        XCTAssertEqual(info["SUFeedURL"] as? String,
                       "https://raw.githubusercontent.com/DejaVuScreensaver/DejaVuScreensaver/main/appcast.xml")
        XCTAssertEqual(info["SUPublicEDKey"] as? String, "ZYt3B7eV21fO7j0OZ3NlFPglgEzllxK91ekQ7MnZaVs=")
    }

    @MainActor
    func testExistingPreferencesSurviveAndContinueUsingOriginalKey() throws {
        let domain = "ScreenSavorTests.brand.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        var saved = AppPreferences()
        saved.intervalSeconds = 17
        saved.selectedAlbumIDs = ["existing-album"]
        defaults.set(try JSONEncoder().encode(saved), forKey: "DejaVuScreensaver.preferences.v1")
        let store = PreferencesStore(defaults: defaults)
        XCTAssertEqual(store.value.intervalSeconds, 17)
        XCTAssertEqual(store.value.selectedAlbumIDs, ["existing-album"])
        store.value.intervalSeconds = 23
        XCTAssertEqual(PreferencesStore(defaults: defaults).value.intervalSeconds, 23)
        XCTAssertNil(defaults.data(forKey: "ScreenSavor.preferences.v1"))
    }

    func testMenuBarArtworkIsAnAdaptiveEighteenPointTemplate() {
        XCTAssertTrue(AppBrand.menuBarIcon.isTemplate)
        XCTAssertEqual(AppBrand.menuBarIcon.size.height, 18)
        XCTAssertGreaterThan(AppBrand.menuBarIcon.size.width, 0)
    }

    func testNamedMenuBarResourceHasEighteenPointIntrinsicHeight() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let image = try XCTUnwrap(NSImage(contentsOf: root.appendingPathComponent(
            "Sources/DejaVuScreensaver/MenuBarIconTemplate.png")))
        XCTAssertEqual(image.size.height, 18, accuracy: 0.01)
    }
}

import CoreGraphics
import XCTest
@testable import DejaVuScreensaver

final class PlaybackSequenceTests: XCTestCase {
    func testVisitsEveryItemBeforeRepeating() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 8)

        let firstCycle = (0..<8).compactMap { _ in sequence.next() }
        XCTAssertEqual(Set(firstCycle), Set(0..<8))
    }

    func testPreviousAndForwardFollowHistory() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 5)

        let first = sequence.next()
        let second = sequence.next()
        let third = sequence.next()

        XCTAssertEqual(sequence.previous(), second)
        XCTAssertEqual(sequence.previous(), first)
        XCTAssertEqual(sequence.next(), second)
        XCTAssertEqual(sequence.next(), third)
    }

    func testEmptyAndSingleItemCollections() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 0)
        XCTAssertNil(sequence.next())

        sequence.reset(itemCount: 1)
        XCTAssertEqual(sequence.next(), 0)
        XCTAssertEqual(sequence.next(), 0)
        XCTAssertEqual(sequence.previous(), 0)
    }

    func testChronologicalOrderRepeatsOldestToNewest() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 3, order: .chronological)

        XCTAssertEqual((0..<5).compactMap { _ in sequence.next() }, [0, 1, 2, 0, 1])
    }

    func testReverseChronologicalOrderRepeatsNewestToOldest() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 3, order: .reverseChronological)

        XCTAssertEqual((0..<5).compactMap { _ in sequence.next() }, [2, 1, 0, 2, 1])
    }

    func testRandomOrderRepeatsTheSameShuffleEveryLap() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 20, order: .random)

        let firstLap = (0..<20).compactMap { _ in sequence.next() }
        let secondLap = (0..<20).compactMap { _ in sequence.next() }
        XCTAssertEqual(Set(firstLap), Set(0..<20))
        XCTAssertEqual(secondLap, firstLap)
        XCTAssertEqual(sequence.positionInLap, 20)
        XCTAssertEqual(sequence.lap, 2)
    }

    func testStartingIndexPlaysFirstThenContinuesInOrder() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 5, order: .chronological, startingAt: 3)

        XCTAssertEqual((0..<6).compactMap { _ in sequence.next() }, [3, 4, 0, 1, 2, 3])
        XCTAssertEqual(sequence.lap, 2)
    }

    func testPositionAndLapRestartEachPass() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 3, order: .chronological)

        for expected in 1...3 {
            _ = sequence.next()
            XCTAssertEqual(sequence.positionInLap, expected)
            XCTAssertEqual(sequence.lap, 1)
        }
        _ = sequence.next()
        XCTAssertEqual(sequence.positionInLap, 1)
        XCTAssertEqual(sequence.lap, 2)
        _ = sequence.previous()
        XCTAssertEqual(sequence.positionInLap, 3)
        XCTAssertEqual(sequence.lap, 1)
    }

    func testRemovedItemIsSkippedInHistoryAndLaterLaps() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 4, order: .chronological)
        XCTAssertEqual(sequence.next(), 0)
        XCTAssertEqual(sequence.next(), 1)

        sequence.remove(1)
        XCTAssertEqual(sequence.next(), 2)
        XCTAssertEqual(sequence.positionInLap, 2)
        XCTAssertEqual(sequence.previous(), 0)
        XCTAssertEqual(sequence.next(), 2)
        XCTAssertEqual(sequence.next(), 3)
        XCTAssertEqual(sequence.next(), 0)
        XCTAssertEqual(sequence.lap, 2)
        XCTAssertEqual(sequence.next(), 2)
        XCTAssertEqual(sequence.positionInLap, 2)
    }

    func testRemovingEveryItemEndsTheSequence() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 1)
        _ = sequence.next()
        sequence.remove(0)
        XCTAssertNil(sequence.next())
        XCTAssertNil(sequence.previous())
    }

    func testRestoredItemComesBackInPlace() {
        var sequence = PlaybackSequence()
        sequence.reset(itemCount: 3, order: .chronological)
        _ = sequence.next()
        _ = sequence.next()
        sequence.remove(1)
        XCTAssertTrue(sequence.isRemoved(1))
        XCTAssertEqual(sequence.next(), 2)
        sequence.restore(1)
        XCTAssertFalse(sequence.isRemoved(1))
        XCTAssertEqual(sequence.current, 1)
        XCTAssertEqual(sequence.positionInLap, 2)
        XCTAssertEqual(sequence.next(), 2)
        XCTAssertEqual(sequence.next(), 0)
        XCTAssertEqual(sequence.next(), 1)
    }

    @MainActor
    func testDeleteDuringAPhotoChangeHidesTheLeavingPhoto() {
        XCTAssertEqual(SlideshowController.photoToHide(shown: 5, leaving: 4, sinceChange: 0.3, transition: 1.5), 4)
        XCTAssertEqual(SlideshowController.photoToHide(shown: 5, leaving: 4, sinceChange: 2, transition: 1.5), 5)
        XCTAssertEqual(SlideshowController.photoToHide(shown: 5, leaving: nil, sinceChange: 0.3, transition: 1.5), 5)
    }

    func testUndoKeyOnlyWhileUndoIsOffered() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 6, modifierFlags: [.command], isRepeat: false, canUndoHide: true),
            .control(.undoHide)
        )
        XCTAssertEqual(SlideshowInputPolicy.keyDown(keyCode: 6, modifierFlags: [.command], isRepeat: false), .lock)
        XCTAssertEqual(SlideshowInputPolicy.keyDown(keyCode: 6, modifierFlags: [.command, .shift], isRepeat: false, canUndoHide: true), .lock)
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([.command], canUndoHide: true), .consume)
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([.command]), .lock)
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 6, canUndoHide: true), .consume)
    }

    func testFinderStyleSelection() {
        let ids = ["a", "b", "c", "d", "e"]
        var state = FinderSelection.click("b", in: ids, selection: ["a"], anchor: nil, shift: false, command: false)
        XCTAssertEqual(state.selection, ["b"])
        state = FinderSelection.click("d", in: ids, selection: state.selection, anchor: state.anchor, shift: true, command: false)
        XCTAssertEqual(state.selection, ["b", "c", "d"])
        state = FinderSelection.click("c", in: ids, selection: state.selection, anchor: state.anchor, shift: false, command: true)
        XCTAssertEqual(state.selection, ["b", "d"])
        state = FinderSelection.click("a", in: ids, selection: state.selection, anchor: state.anchor, shift: true, command: false)
        XCTAssertEqual(state.selection, ["a", "b", "c", "d"])
        XCTAssertEqual(
            FinderSelection.click("e", in: ids, selection: [], anchor: nil, shift: true, command: false).selection,
            ["e"]
        )
    }

    func testPlainDeleteHidesCurrentPhotoOnce() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 51, modifierFlags: [], isRepeat: false),
            .control(.hideCurrent)
        )
        XCTAssertEqual(SlideshowInputPolicy.keyDown(keyCode: 51, modifierFlags: [], isRepeat: true), .consume)
        XCTAssertEqual(SlideshowInputPolicy.keyDown(keyCode: 51, modifierFlags: [.command], isRepeat: false), .lock)
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 51), .consume)
    }
}

@MainActor
final class IdleMonitorTests: XCTestCase {
    func testIdleTimeUsesTheMostRecentRealInputEvent() {
        var sampled = Set<CGEventType>()

        let idle = IdleMonitor.secondsSinceLastInput { eventType in
            sampled.insert(eventType)
            return eventType == .mouseMoved ? 1 : 99
        }

        XCTAssertEqual(idle, 1)
        XCTAssertTrue(sampled.contains(.keyDown))
        XCTAssertTrue(sampled.contains(.scrollWheel))
    }
}

final class SlideshowInputPolicyTests: XCTestCase {
    func testOnlyPlainArrowsAndSpaceControlSlideshow() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 123, modifierFlags: [], isRepeat: false),
            .control(.previous)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 124, modifierFlags: [], isRepeat: false),
            .control(.next)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 49, modifierFlags: [], isRepeat: false),
            .control(.pause)
        )
    }

    func testMacOSAutomaticFunctionFlagOnArrowKeysIsAllowed() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 123, modifierFlags: [.function], isRepeat: false),
            .control(.previous)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 124, modifierFlags: [.function], isRepeat: false),
            .control(.next)
        )
    }

    func testOtherKeysAndModifiedControlsLock() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 0, modifierFlags: [], isRepeat: false),
            .lock
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 123, modifierFlags: [.shift], isRepeat: false),
            .lock
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 49, modifierFlags: [.function], isRepeat: false),
            .lock
        )
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 0), .lock)
    }

    func testArrowRepeatsNavigateAndSpaceRepeatIsConsumed() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 124, modifierFlags: [.function], isRepeat: true),
            .control(.next)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 123, modifierFlags: [.function], isRepeat: true),
            .control(.previous)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(keyCode: 49, modifierFlags: [], isRepeat: true),
            .consume
        )
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 123), .consume)
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 124), .consume)
        XCTAssertEqual(SlideshowInputPolicy.keyUp(keyCode: 49), .consume)
    }

    func testFunctionOnlyFlagsEventAroundArrowIsConsumed() {
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([.function]), .consume)
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([]), .consume)
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([.shift]), .lock)
        XCTAssertEqual(SlideshowInputPolicy.flagsChanged([.command, .function]), .lock)
    }

    func testSlideshowModeOnlyDismissesForEscape() {
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(
                keyCode: 53,
                modifierFlags: [],
                isRepeat: false,
                stayOpenUntilEnded: true
            ),
            .dismiss
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(
                keyCode: 0,
                modifierFlags: [],
                isRepeat: false,
                stayOpenUntilEnded: true
            ),
            .consume
        )
        XCTAssertEqual(
            SlideshowInputPolicy.keyDown(
                keyCode: 124,
                modifierFlags: [.function],
                isRepeat: false,
                stayOpenUntilEnded: true
            ),
            .control(.next)
        )
        XCTAssertEqual(
            SlideshowInputPolicy.flagsChanged([.command], stayOpenUntilEnded: true),
            .consume
        )
    }
}

final class AppPreferencesTests: XCTestCase {
    func testOlderSavedPreferencesEnableKeyboardLockByDefault() throws {
        let oldPreferences = Data(#"{"intervalSeconds":7,"showFilename":false}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: oldPreferences)

        XCTAssertEqual(decoded.intervalSeconds, 7)
        XCTAssertFalse(decoded.showFilename)
        XCTAssertTrue(decoded.lockOnDisallowedKey)
        XCTAssertFalse(decoded.idleEnabled)
        XCTAssertEqual(decoded.photoOrder, .random)
        XCTAssertFalse(decoded.showMinimap)
        XCTAssertTrue(decoded.animateMinimapZoom)
        XCTAssertEqual(decoded.minimapZoom, 14)
        XCTAssertEqual(decoded.clockTimeFormat, .system)
    }

    func testKeyboardLockPreferenceRoundTrips() throws {
        var preferences = AppPreferences()
        preferences.lockOnDisallowedKey = false
        preferences.intervalSeconds = 24
        preferences.idleEnabled = true
        preferences.showMinimap = true
        preferences.animateMinimapZoom = false
        preferences.minimapZoom = 30
        preferences.hiddenAssetIDs = ["B/L0/001", "A/L0/001"]
        preferences.clockTimeFormat = .twentyFourHour

        let data = try JSONEncoder().encode(preferences)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: data)

        XCTAssertEqual(decoded, preferences)
    }

    func testAutomaticStartIsOffByDefault() {
        XCTAssertFalse(AppPreferences().idleEnabled)
    }

    func testPhotoDurationDefaultsToFiveSeconds() {
        XCTAssertEqual(AppPreferences().intervalSeconds, 5)
    }

    func testNewPresentationOptionsHaveConservativeDefaults() {
        let preferences = AppPreferences()

        XCTAssertFalse(preferences.showClock)
        XCTAssertEqual(preferences.clockPosition, .topCenter)
        XCTAssertEqual(preferences.clockStyle, .apple)
        XCTAssertEqual(preferences.clockSize, .medium)
        XCTAssertEqual(preferences.clockTimeFormat, .system)
        XCTAssertFalse(preferences.showClockBackground)
        XCTAssertFalse(preferences.showMinimap)
        XCTAssertTrue(preferences.animateMinimapZoom)
        XCTAssertTrue(preferences.showPhotoNumber)
        XCTAssertEqual(preferences.slideshowStyle, .still)
        XCTAssertEqual(preferences.photoOrder, .random)
    }

    func testSavedPhotoDurationIsClampedToThirtySeconds() throws {
        let savedPreferences = Data(#"{"intervalSeconds":600}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: savedPreferences)

        XCTAssertEqual(decoded.intervalSeconds, 30)
    }

    func testClockTimeFormatsCanForceTwelveOrTwentyFourHours() {
        let date = Date(timeIntervalSince1970: 13 * 3600 + 5 * 60)
        let locale = Locale(identifier: "en_US_POSIX")
        let timeZone = TimeZone(secondsFromGMT: 0)!

        XCTAssertEqual(
            ClockTimeFormat.twelveHour.string(from: date, locale: locale, timeZone: timeZone),
            "1:05 PM"
        )
        XCTAssertEqual(
            ClockTimeFormat.twentyFourHour.string(from: date, locale: locale, timeZone: timeZone),
            "13:05"
        )
    }

    func testPreviousRoundedDefaultMigratesToAppleFont() throws {
        let savedPreferences = Data(#"{"preferencesVersion":4,"clockStyle":"rounded"}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: savedPreferences)

        XCTAssertEqual(decoded.clockStyle, .apple)
    }

    func testPreviousClassicClockStyleMigratesToAppleFont() throws {
        let savedPreferences = Data(#"{"preferencesVersion":4,"clockStyle":"classic"}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: savedPreferences)

        XCTAssertEqual(decoded.clockStyle, .apple)
        XCTAssertFalse(SlideshowClockStyle.allCases.contains(.classic))
    }

    func testPreviousDigitalClockStyleMigratesToAppleFont() throws {
        let savedPreferences = Data(#"{"preferencesVersion":5,"clockStyle":"digital"}"#.utf8)
        let decoded = try JSONDecoder().decode(AppPreferences.self, from: savedPreferences)

        XCTAssertEqual(decoded.clockStyle, .apple)
        XCTAssertFalse(SlideshowClockStyle.allCases.contains(.digital))
    }

    func testSmartFilterMatchesAllEnabledConditions() {
        let cutoff = Date(timeIntervalSince1970: 1_000)
        let filter = SmartPhotoFilter(
            favoriteEnabled: true,
            captureDateEnabled: true,
            captureDateComparison: .before,
            captureDate: cutoff
        )

        XCTAssertTrue(filter.matches(isFavorite: true, captureDate: Date(timeIntervalSince1970: 500)))
        XCTAssertFalse(filter.matches(isFavorite: false, captureDate: Date(timeIntervalSince1970: 500)))
        XCTAssertFalse(filter.matches(isFavorite: true, captureDate: nil))
    }

    func testSavedAnyFilterMigratesToAllMatching() throws {
        let savedFilter = Data(#"{"match":"any","favoriteEnabled":true,"captureDateEnabled":true,"captureDateComparison":"before","captureDate":1000}"#.utf8)
        let filter = try JSONDecoder().decode(SmartPhotoFilter.self, from: savedFilter)

        XCTAssertFalse(filter.matches(
            isFavorite: false,
            captureDate: Date(timeIntervalSinceReferenceDate: 500)
        ))
    }

    func testSmartFilterBetweenIncludesWholeEndDay() {
        let calendar = Calendar.current
        let start = calendar.date(from: DateComponents(year: 2020, month: 6, day: 1))!
        let end = calendar.date(from: DateComponents(year: 2020, month: 6, day: 30))!
        let filter = SmartPhotoFilter(
            captureDateEnabled: true,
            captureDateComparison: .between,
            captureDate: start,
            captureEndDate: end
        )

        XCTAssertTrue(filter.matches(isFavorite: false, captureDate: start))
        XCTAssertTrue(filter.matches(isFavorite: false, captureDate: end.addingTimeInterval(23 * 3600)))
        XCTAssertFalse(filter.matches(isFavorite: false, captureDate: start.addingTimeInterval(-1)))
        XCTAssertFalse(filter.matches(isFavorite: false, captureDate: end.addingTimeInterval(24 * 3600)))
    }

    func testLocationFilterOnlyAcceptsPhotosWithValidCoordinates() {
        let filter = SmartPhotoFilter(locationEnabled: true)

        XCTAssertTrue(filter.matches(
            isFavorite: false,
            captureDate: nil,
            coordinate: PhotoCoordinate(latitude: 0, longitude: 0)
        ))
        XCTAssertFalse(filter.matches(isFavorite: false, captureDate: nil))
    }

    func testRadiusFilterUsesKilometersAndRequiresCoordinates() {
        let filter = SmartPhotoFilter(
            radiusEnabled: true,
            radiusCenter: PhotoCoordinate(latitude: 41.9028, longitude: 12.4964),
            radiusKilometers: 50
        )

        XCTAssertTrue(filter.matches(
            isFavorite: false,
            captureDate: nil,
            coordinate: PhotoCoordinate(latitude: 41.8902, longitude: 12.4922)
        ))
        XCTAssertFalse(filter.matches(
            isFavorite: false,
            captureDate: nil,
            coordinate: PhotoCoordinate(latitude: 45.4642, longitude: 9.1900)
        ))
        XCTAssertFalse(filter.matches(isFavorite: false, captureDate: nil))
    }

    func testDistanceUnitConvertsWithoutChangingThePhysicalRadius() throws {
        XCTAssertEqual(
            DistanceUnit.imperial.displayedDistance(forKilometers: 50),
            31.0686,
            accuracy: 0.0001
        )
        XCTAssertEqual(
            DistanceUnit.imperial.kilometers(forDisplayedDistance: 31.0686),
            50,
            accuracy: 0.001
        )

        let oldFilter = try JSONDecoder().decode(SmartPhotoFilter.self, from: Data("{}".utf8))
        XCTAssertEqual(oldFilter.distanceUnit, .metric)
    }

    func testCountryFilterUsesResolvedCountryMatch() {
        let filter = SmartPhotoFilter(countryName: "Italy")

        XCTAssertTrue(filter.matches(
            isFavorite: false,
            captureDate: nil,
            coordinate: PhotoCoordinate(latitude: 41.9028, longitude: 12.4964),
            isInSelectedCountry: true
        ))
        XCTAssertFalse(filter.matches(
            isFavorite: false,
            captureDate: nil,
            coordinate: PhotoCoordinate(latitude: 48.8566, longitude: 2.3522)
        ))
    }

    func testDisabledSmartFilterAcceptsEveryPhoto() {
        XCTAssertTrue(SmartPhotoFilter().matches(isFavorite: false, captureDate: nil))
        XCTAssertFalse(SmartPhotoFilter().isAnyEnabled)
    }
}

@MainActor
final class ViewingHistoryStoreTests: XCTestCase {
    func testLegacyHistoryMigratesAndCannotReturnAfterClear() throws {
        let suiteName = "DejaVuScreensaverTests.legacyHistory.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let legacyKey = "OpenPhotoSaver.viewingHistory.v1"
        let entries = [ViewingHistoryEntry(assetIdentifier: "legacy-photo", viewedAt: Date(timeIntervalSince1970: 1))]
        defaults.set(try JSONEncoder().encode(entries), forKey: legacyKey)

        let store = ViewingHistoryStore(defaults: defaults)
        XCTAssertEqual(store.entries, entries)
        XCTAssertNil(defaults.data(forKey: legacyKey))
        XCTAssertEqual(ViewingHistoryStore(defaults: defaults).entries, entries)

        // An older app version may write its legacy key again after migration.
        defaults.set(try JSONEncoder().encode(entries), forKey: legacyKey)
        store.clear()
        XCTAssertNil(defaults.data(forKey: legacyKey))
        XCTAssertTrue(ViewingHistoryStore(defaults: defaults).entries.isEmpty)
    }

    func testCurrentHistoryWinsWhenBothStorageKeysExist() throws {
        let suiteName = "DejaVuScreensaverTests.currentHistory.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let current = [ViewingHistoryEntry(assetIdentifier: "current-photo", viewedAt: Date(timeIntervalSince1970: 2))]
        let legacy = [ViewingHistoryEntry(assetIdentifier: "old-photo", viewedAt: Date(timeIntervalSince1970: 1))]
        defaults.set(try JSONEncoder().encode(current), forKey: "DejaVuScreensaver.viewingHistory.v1")
        defaults.set(try JSONEncoder().encode(legacy), forKey: "OpenPhotoSaver.viewingHistory.v1")

        XCTAssertEqual(ViewingHistoryStore(defaults: defaults).entries, current)
        XCTAssertNil(defaults.data(forKey: "OpenPhotoSaver.viewingHistory.v1"))
    }

    func testHistoryIsRecentUniqueLimitedAndPersistent() {
        let suiteName = "DejaVuScreensaverTests.history.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ViewingHistoryStore(defaults: defaults, key: "history", limit: 3)
        store.record(assetIdentifier: "a", viewedAt: Date(timeIntervalSince1970: 1))
        store.record(assetIdentifier: "b", viewedAt: Date(timeIntervalSince1970: 2))
        store.record(assetIdentifier: "c", viewedAt: Date(timeIntervalSince1970: 3))
        store.record(assetIdentifier: "d", viewedAt: Date(timeIntervalSince1970: 4))
        store.record(assetIdentifier: "c", viewedAt: Date(timeIntervalSince1970: 5))

        XCTAssertEqual(store.entries.map(\.assetIdentifier), ["c", "d", "b"])
        XCTAssertEqual(store.entries.first?.viewedAt, Date(timeIntervalSince1970: 5))

        let reloaded = ViewingHistoryStore(defaults: defaults, key: "history", limit: 3)
        XCTAssertEqual(reloaded.entries, store.entries)

        reloaded.clear()
        XCTAssertTrue(reloaded.entries.isEmpty)
        XCTAssertNil(defaults.data(forKey: "history"))
    }

    func testHistoryKeepsTheSlideshowSettingsOfEachPhoto() {
        let suiteName = "DejaVuScreensaverTests.history.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var run = AppPreferences()
        run.selectedAlbumIDs = ["album-a"]
        run.photoOrder = .chronological
        let store = ViewingHistoryStore(defaults: defaults, key: "history")
        store.record(assetIdentifier: "a", settings: run)
        store.record(assetIdentifier: "b")

        let reloaded = ViewingHistoryStore(defaults: defaults, key: "history")
        XCTAssertEqual(reloaded.entries.first { $0.assetIdentifier == "a" }?.settings, run)
        XCTAssertNil(reloaded.entries.first { $0.assetIdentifier == "b" }?.settings)
    }
}

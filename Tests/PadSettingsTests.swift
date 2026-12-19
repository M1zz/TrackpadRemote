//
//  PadSettingsTests.swift
//  The pad's feel comes from these numbers: the sliders scale fixed baselines,
//  and every change has to survive a relaunch.
//

import XCTest
@testable import TrackpadRemote

@MainActor
final class PadSettingsTests: XCTestCase {
    private var store: UserDefaults!

    override func setUp() {
        store = UserDefaults(suiteName: "PadSettingsTests")!
        store.removePersistentDomain(forName: "PadSettingsTests")
    }

    func testDefaultsReproduceTheShippedFeel() {
        let tuning = PadSettings(store: store).tuning
        XCTAssertEqual(tuning.minGain, PadSettings.Baseline.minGain, accuracy: 0.0001)
        XCTAssertEqual(tuning.maxGain, PadSettings.Baseline.maxGain, accuracy: 0.0001)
        XCTAssertEqual(tuning.pinchStepDistance, PadSettings.Baseline.pinchStepDistance, accuracy: 0.0001)
        XCTAssertEqual(tuning.swipeThreshold, PadSettings.Baseline.swipeThreshold, accuracy: 0.0001)
        XCTAssertTrue(tuning.naturalScrolling)
        XCTAssertTrue(tuning.pinchEnabled)
        XCTAssertTrue(tuning.swipeEnabled)
    }

    func testAccelerationOffMakesGainFlat() {
        let settings = PadSettings(store: store)
        settings.accelerationEnabled = false
        XCTAssertEqual(settings.tuning.minGain, settings.tuning.maxGain, accuracy: 0.0001)
    }

    func testPointerSpeedScalesBothEnds() {
        let settings = PadSettings(store: store)
        settings.pointerSpeed = 2
        XCTAssertEqual(settings.tuning.minGain, PadSettings.Baseline.minGain * 2, accuracy: 0.0001)
        XCTAssertEqual(settings.tuning.maxGain, PadSettings.Baseline.maxGain * 2, accuracy: 0.0001)
    }

    func testHigherSensitivityNeedsLessTravel() {
        let settings = PadSettings(store: store)
        settings.pinchSensitivity = 2
        settings.swipeSensitivity = 2
        XCTAssertLessThan(settings.tuning.pinchStepDistance, PadSettings.Baseline.pinchStepDistance)
        XCTAssertLessThan(settings.tuning.swipeThreshold, PadSettings.Baseline.swipeThreshold)
    }

    func testChangesSurviveRelaunch() {
        let settings = PadSettings(store: store)
        settings.naturalScrolling = false
        settings.scrollSpeed = 4
        settings.swipeEnabled = false

        let reopened = PadSettings(store: store)
        XCTAssertFalse(reopened.naturalScrolling)
        XCTAssertEqual(reopened.scrollSpeed, 4)
        XCTAssertFalse(reopened.swipeEnabled)
        XCTAssertFalse(reopened.isDefault)
    }

    func testResetReturnsToDefaultsAndPersists() {
        let settings = PadSettings(store: store)
        settings.pointerSpeed = 2
        settings.pinchEnabled = false
        settings.resetToDefaults()
        XCTAssertTrue(settings.isDefault)
        XCTAssertTrue(PadSettings(store: store).isDefault)
    }
}

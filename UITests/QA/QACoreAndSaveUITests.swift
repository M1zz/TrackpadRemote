//
//  QACoreAndSaveUITests.swift
//  QA: 핵심 기능(맥 없이 볼 수 있는 데까지)과 설정 저장.
//  맥 연결 · 제스처는 이 Mac 의 커서를 실제로 움직이므로 자동으로 하지 않는다(보고서의 "사람이 볼 것").
//
import XCTest

final class QACoreUITests: QABase {
    /// 맥이 없을 때 첫 화면이 찾는 중임과 맥 앱이 필요하다는 안내를 보이고, 링크 보내기가 공유 창을 연다.
    func testCore_NoMac_GuidesAndSharesDownloadLink() {
        launch()
        XCTAssertTrue(app.staticTexts["Mac을 찾는 중…"].waitForExistence(timeout: 10), "찾는 중 안내가 없다")
        XCTAssertTrue(app.staticTexts["Mac에도 앱이 필요해요"].exists, "맥 앱 안내가 없다")
        sleep(2) // 첫 화면 자리 잡기 전에 누르면 XCUITest 가 누를 자리를 못 구한다
        app.buttons[t.shareToMac].tap()
        let airdrop = app.staticTexts["AirDrop"].firstMatch
        XCTAssertTrue(airdrop.waitForExistence(timeout: 8), "공유 창(AirDrop)이 뜨지 않았다")
        app.buttons["header.closeButton"].firstMatch.tap()
        XCTAssertTrue(airdrop.waitForNonExistence(timeout: 5), "공유 창이 닫히지 않았다")
        XCTAssertTrue(app.buttons[t.shareToMac].isHittable, "공유 창을 닫은 뒤 첫 화면으로 돌아오지 않았다")
    }

    /// 설정의 'Mac 앱 다운로드 링크 보내기' 도 공유 창을 연다.
    func testCore_SettingsMacAppLinkOpensShare() {
        launch()
        openSettings()
        reveal(app.buttons[t.macAppLink]).tap()
        let airdrop = app.staticTexts["AirDrop"].firstMatch
        XCTAssertTrue(airdrop.waitForExistence(timeout: 8), "설정에서 링크 보내기를 눌러도 공유 창이 뜨지 않았다")
        app.buttons["header.closeButton"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "공유 창을 닫은 뒤 설정으로 돌아오지 않았다")
    }
}

final class QASaveUITests: QABase {
    override func setUpWithError() throws {
        try super.setUpWithError()
        // 격리: 시작할 때 설정을 기본값으로.
        launch()
        openSettings()
        resetToDefaultsIfNeeded()
        closeSettings()
    }

    override func tearDownWithError() throws {
        // 다음 테스트를 위해 기본값으로 돌려 둔다.
        relaunch()
        openSettings()
        resetToDefaultsIfNeeded()
    }

    /// 기본값은 네 스위치 모두 켜짐이고 '기본값으로 되돌리기' 는 꺼져 있다.
    func testSave_DefaultsAfterReset() {
        openSettings()
        for l in [t.accel, t.natural, t.pinch, t.swipe] { XCTAssertTrue(isOn(l), "기본값인데 \(l) 이(가) 꺼져 있다") }
        XCTAssertFalse(reveal(app.buttons[t.reset].firstMatch).isEnabled, "기본값인데 되돌리기가 켜져 있다")
    }

    /// 스위치 넷을 끄고 완료 → 강제 종료 → 다시 켜도 꺼진 채로 남는다.
    func testSave_TogglesSurviveRelaunch() {
        openSettings()
        for l in [t.accel, t.natural, t.pinch, t.swipe] { setToggle(l, false) }
        closeSettings()
        relaunch()
        openSettings()
        for l in [t.accel, t.natural, t.pinch, t.swipe] { XCTAssertFalse(isOn(l), "다시 켠 뒤 \(l) 이(가) 다시 켜져 있다") }
        XCTAssertTrue(reveal(app.buttons[t.reset].firstMatch).isEnabled, "값을 바꿨는데 되돌리기가 꺼져 있다")
    }

    /// 완료를 누르지 않고 설정 화면에서 바로 앱을 꺼도 바꾼 값이 남는다.
    func testSave_ToggleSurvivesKillWithoutDone() {
        openSettings()
        setToggle(t.natural, false)
        relaunch()
        openSettings()
        XCTAssertFalse(isOn(t.natural), "완료 없이 앱을 끄면 자연스러운 방향을 끈 것이 사라진다")
    }

    /// 포인터 속도 슬라이더를 끝 쪽으로 옮기면 다시 켜도 같은 값이다.
    func testSave_SliderSurvivesRelaunch() {
        openSettings()
        let slider = reveal(app.sliders.firstMatch)
        let before = slider.value as? String
        slider.adjust(toNormalizedSliderPosition: 0.95)
        let after = slider.value as? String
        XCTAssertNotEqual(before, after, "슬라이더를 옮겨도 값이 그대로다")
        closeSettings()
        relaunch()
        openSettings()
        XCTAssertEqual(reveal(app.sliders.firstMatch).value as? String, after, "다시 켠 뒤 포인터 속도가 바뀌었다")
    }

    /// 되돌리기를 누르면 기본값이 되고, 다시 켜도 기본값이다.
    func testSave_ResetSurvivesRelaunch() {
        openSettings()
        setToggle(t.accel, false)
        setToggle(t.swipe, false)
        resetToDefaultsIfNeeded()
        XCTAssertTrue(isOn(t.accel), "되돌리기 뒤 가속이 켜지지 않았다")
        closeSettings()
        relaunch()
        openSettings()
        XCTAssertTrue(isOn(t.accel), "되돌리기 뒤 다시 켜니 가속이 꺼져 있다")
        XCTAssertTrue(isOn(t.swipe), "되돌리기 뒤 다시 켜니 스와이프가 꺼져 있다")
    }

    /// 지금 백업을 누르면 '백업했어요' 가 뜨고 목록에 '직접 백업' 이 생기며, 다시 켜도 남는다.
    func testSave_BackupNowAddsEntry() {
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        let entryQuery = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "2026."))
        let before = entryQuery.allElementsBoundByIndex.map(\.label)
        print("QABACKUP before=\(before)")
        app.buttons[t.backupNow].tap()
        XCTAssertTrue(app.alerts["백업했어요"].waitForExistence(timeout: 5), "지금 백업 뒤 완료 알림이 없다")
        app.alerts.buttons.firstMatch.tap()
        let after = entryQuery.allElementsBoundByIndex.map(\.label)
        print("QABACKUP after=\(after)")
        let manual = after.filter { $0.contains("직접 백업") && !before.contains($0) }
        XCTAssertFalse(manual.isEmpty, "지금 백업을 눌러도 목록에 새 '직접 백업' 이 없다")
        relaunch()
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        let reopened = entryQuery.allElementsBoundByIndex.map(\.label)
        print("QABACKUP reopened=\(reopened)")
        for m in manual { XCTAssertTrue(reopened.contains(m), "다시 켠 뒤 방금 만든 백업이 목록에 없다: \(m)") }
    }

    /// 백업에서 복원하면 백업할 때의 설정으로 돌아온다.
    func testSave_RestoreFromBackupBringsSettingsBack() {
        openSettings()
        setToggle(t.accel, false)                // 백업할 상태: 가속 꺼짐
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        app.buttons[t.backupNow].tap()
        sleep(2)
        if app.alerts.firstMatch.exists { app.alerts.buttons.firstMatch.tap() }
        app.navigationBars[t.backup].buttons.firstMatch.tap()
        setToggle(t.accel, true)                 // 백업 뒤 바꿈: 가속 켜짐
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        // 가장 최근 백업(목록의 첫 줄)을 누른다
        let newest = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "2026.")).firstMatch
        dumpTree("backup-list")
        newest.tap()
        sleep(1)
        dumpTree("restore-confirm")
        shot("restore-confirm")
        let restore = app.alerts["이 백업으로 되돌릴까요?"].buttons["되돌리기"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "백업을 눌러도 되돌릴지 묻는 창이 나오지 않았다")
        restore.tap()
        sleep(2)
        dumpTree("after-restore")
        if app.alerts.firstMatch.exists { app.alerts.buttons.firstMatch.tap() }
        relaunch()
        openSettings()
        XCTAssertFalse(isOn(t.accel), "복원했는데 가속이 백업할 때(꺼짐)로 돌아오지 않았다")
    }

    /// 되돌리기 확인 창은 "지금 상태도 따로 백업해 두므로 언제든 다시 돌아올 수 있어요" 라고 약속한다.
    /// 되돌린 뒤 백업 목록에 되돌리기 직전 상태의 백업이 있어야 한다.
    func testSave_RestoreKeepsPreRestoreBackup() {
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        app.buttons[t.backupNow].tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 5) { app.alerts.buttons.firstMatch.tap() }
        let entryQuery = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "2026."))
        entryQuery.firstMatch.tap()
        let restore = app.alerts["이 백업으로 되돌릴까요?"].buttons["되돌리기"]
        XCTAssertTrue(restore.waitForExistence(timeout: 5))
        restore.tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 5) { app.alerts.buttons.firstMatch.tap() }
        relaunch()
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        sleep(1)
        let labels = entryQuery.allElementsBoundByIndex.map(\.label)
        print("QABACKUP after-restore=\(labels)")
        shot("backup-after-restore")
        XCTAssertTrue(labels.contains { $0.contains("복원 직전") }, "되돌린 뒤 '복원 직전' 백업이 목록에 없다: \(labels)")
    }
}

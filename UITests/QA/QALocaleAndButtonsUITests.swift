//
//  QALocaleAndButtonsUITests.swift
//  QA: 언어별 화면 훑기(번역 구멍 · 키 노출 · 죽음)와 버튼 반응.
//
import XCTest

final class QALocaleUITests: QABase {
    private func hasHangul(_ s: String) -> Bool { s.range(of: "\\p{Script=Hangul}", options: .regularExpression) != nil }
    private func looksLikeKey(_ s: String) -> Bool {
        s.range(of: "^[a-z][a-zA-Z0-9]*([._][a-zA-Z0-9]+)+$", options: .regularExpression) != nil
    }

    /// 첫 화면 · 설정(끝까지) · 피드백 · Siri와 단축어 · 백업을 돌며 글을 모은다.
    private func walk(_ text: QAText) -> [(screen: String, texts: [String])] {
        launch(text)
        var seen: [(String, [String])] = []
        XCTAssertTrue(app.buttons[t.settings].waitForExistence(timeout: 10), "[\(text.lang)] 첫 화면이 뜨지 않았다")
        shot("\(text.lang)-first"); seen.append(("첫 화면", visibleTexts()))
        openSettings()
        var settingsTexts: [String] = []
        for i in 0..<6 {
            settingsTexts += visibleTexts()
            shot("\(text.lang)-settings-\(i)")
            list.swipeUp(velocity: .slow)
        }
        seen.append(("설정", settingsTexts))
        for (screen, label) in [("피드백", t.feedback), ("Siri와 단축어", t.siri), ("백업", t.backup)] {
            let b = reveal(app.buttons[label].firstMatch)
            XCTAssertTrue(b.exists, "[\(text.lang)] \(label) 버튼이 없다")
            b.tap(); sleep(2)
            XCTAssertEqual(app.state, .runningForeground, "[\(text.lang)] \(screen) 에서 앱이 죽었다")
            shot("\(text.lang)-\(screen)"); seen.append((screen, visibleTexts()))
            let back = app.navigationBars.element(boundBy: app.navigationBars.count - 1).buttons.firstMatch
            back.tap(); sleep(1)
            XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "[\(text.lang)] \(screen) 에서 설정으로 돌아오지 못했다")
        }
        return seen
    }

    func testLocale_en_NoKoreanNoKeys() {
        let screens = walk(.en)
        var problems: [String] = []
        for (screen, texts) in screens {
            for s in Set(texts) {
                if hasHangul(s) { problems.append("[\(screen)] 한글: \(s)") }
                if looksLikeKey(s) { problems.append("[\(screen)] 키 노출: \(s)") }
            }
        }
        print("QATEXTS-en \(screens.map { "\($0.screen): \(Set($0.texts).sorted())" })")
        XCTAssertTrue(problems.isEmpty, "영어 화면에 번역 구멍: \(problems)")
    }

    /// 한국어로 켰을 때 앱이 띄우는 알림의 버튼도 한국어여야 한다(지금 백업 → '백업했어요').
    func testLocale_ko_AlertButtonIsKorean() {
        launch(.ko)
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        app.buttons[t.backupNow].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "지금 백업 뒤 알림이 없다")
        shot("ko-alert-backup-done")
        let labels = alert.buttons.allElementsBoundByIndex.map(\.label)
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(labels.allSatisfy { hasHangul($0) }, "한국어 화면의 알림 버튼이 번역되지 않았다: \(labels)")
    }

    func testLocale_ko_NoKeys() {
        let screens = walk(.ko)
        var problems: [String] = []
        for (screen, texts) in screens {
            for s in Set(texts) where looksLikeKey(s) { problems.append("[\(screen)] 키 노출: \(s)") }
        }
        print("QATEXTS-ko \(screens.map { "\($0.screen): \(Set($0.texts).sorted())" })")
        XCTAssertTrue(problems.isEmpty, "한국어 화면에 키 노출: \(problems)")
    }
}

final class QAButtonsUITests: QABase {
    /// 피드백 화면: 유형 버튼이 골라지고, 빈 채로는 보내기가 꺼져 있고, 닫기로 돌아온다.
    func testButtons_FeedbackScreen() {
        launch()
        openSettings()
        reveal(app.buttons[t.feedback]).tap()
        XCTAssertTrue(app.navigationBars[t.feedback].waitForExistence(timeout: 5), "피드백 화면이 열리지 않았다")
        let idea = app.buttons["기능 제안"]
        idea.tap()
        XCTAssertTrue(idea.isSelected, "기능 제안을 눌러도 골라지지 않았다")
        let send = app.buttons.matching(NSPredicate(format: "label == %@", t.feedback)).allElementsBoundByIndex.last!
        XCTAssertFalse(send.isEnabled, "아무것도 안 적었는데 보내기가 켜져 있다")
        app.navigationBars[t.feedback].buttons["닫기"].tap()
        // 닫을 때 확인 창이 뜨면 버림
        if app.alerts.firstMatch.waitForExistence(timeout: 1) { app.alerts.buttons.firstMatch.tap() }
        XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "피드백을 닫아도 설정으로 돌아오지 않았다")
    }

    /// 버그 신고에서 '어떤 일이 일어났나요?' 를 적으면 보내기가 켜진다(보내지는 않는다).
    func testButtons_FeedbackSendEnablesWithText() {
        launch()
        openSettings()
        reveal(app.buttons[t.feedback]).tap()
        XCTAssertTrue(app.navigationBars[t.feedback].waitForExistence(timeout: 5))
        app.buttons["느리거나 버벅여요"].tap()   // 문제 종류도 고른다(사용자가 하는 그대로)
        sleep(1)
        let field = app.textViews["어느 화면에서, 얼마나 걸리나요?"]  // 이 문제 종류의 필수 칸
        for _ in 0..<5 where !field.isHittable { app.swipeUp(velocity: .slow) }
        field.tap()
        field.typeText("Settings screen scrolls slowly for about one second every time")
        let send = app.buttons.matching(NSPredicate(format: "label == %@", t.feedback)).allElementsBoundByIndex.last!
        for _ in 0..<5 where !send.isHittable { app.swipeUp(velocity: .slow) }
        shot("feedback-filled")
        print("QASEND \(send.debugDescription)")
        XCTAssertTrue(send.isEnabled, "글을 적어도 보내기가 꺼져 있다")
        app.navigationBars[t.feedback].buttons["닫기"].tap()
        if app.alerts.firstMatch.waitForExistence(timeout: 1) { dumpTree("feedback-discard"); app.alerts.buttons.firstMatch.tap() }
        if app.sheets.firstMatch.exists { app.sheets.buttons.firstMatch.tap() }
    }

    /// Siri와 단축어 화면이 열리고 뒤로 돌아온다(단축어 앱으로 나가는 버튼은 누르지 않는다).
    func testButtons_SiriScreenOpensAndBack() {
        launch()
        openSettings()
        reveal(app.buttons[t.siri]).tap()
        XCTAssertTrue(app.navigationBars[t.siri].waitForExistence(timeout: 5), "Siri와 단축어 화면이 열리지 않았다")
        XCTAssertTrue(app.staticTexts["트랙패드 열기"].exists, "단축어 목록이 비어 있다")
        app.navigationBars[t.siri].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "Siri와 단축어에서 돌아오지 못했다")
    }

    /// 백업: 파일로 내보내기 · 파일에서 가져오기가 시스템 창을 열고 취소로 돌아온다.
    func testButtons_BackupExportImportOpenAndCancel() {
        launch()
        openSettings()
        reveal(app.buttons[t.backup]).tap()
        XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5))
        for label in [t.exportFile, t.importFile] {
            app.buttons[label].tap()
            sleep(3)
            dumpTree("picker-\(label)")
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["취소", "Cancel"])).firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 8), "\(label) 를 눌러도 파일 창이 뜨지 않았다")
            cancel.tap()
            XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5), "\(label) 창을 취소한 뒤 백업 화면으로 돌아오지 않았다")
        }
    }

    /// 설정은 아래로 쓸어 내려도 닫힌다.
    func testButtons_SettingsSwipeDownDismisses() {
        launch()
        openSettings()
        app.navigationBars[t.settings].swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons[t.settings].waitForExistence(timeout: 5), "쓸어 내려도 설정이 닫히지 않았다")
    }
}

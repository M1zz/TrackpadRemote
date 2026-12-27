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
        for (screen, label) in [("피드백", t.feedback), ("Siri와 단축어", t.siri), ("백업", t.backup),
                                ("제스처", t.gestures), ("응원", t.support), ("내 데이터", t.myData), ("앞으로 만들 기능", t.coming)] {
            let b = reveal(row(label))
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
            cancelFilePicker(label)
            XCTAssertTrue(app.navigationBars[t.backup].waitForExistence(timeout: 5), "\(label) 창을 취소한 뒤 백업 화면으로 돌아오지 않았다")
            XCTAssertTrue(app.buttons[t.backupNow].isHittable, "\(label) 창을 취소한 뒤 백업 화면을 누를 수 없다")
        }
    }

    /// 설정에서 제스처를 다시 볼 수 있고, 스토어가 약속한 제스처가 끝까지 적혀 있으며, 뒤로 돌아온다.
    func testButtons_GesturesScreenListsPromisedGestures() {
        launch()
        openSettings()
        reveal(row(t.gestures)).tap()
        let bar = app.navigationBars[t.gestures]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "제스처 화면이 열리지 않았다")
        sleep(1)
        var seen = Set<String>()
        for i in 0..<8 {
            // 화면 안에 실제로 보이는 줄만 센다
            let w = app.windows.firstMatch.frame
            for e in app.staticTexts.allElementsBoundByIndex where e.exists && w.contains(e.frame) { seen.insert(e.label) }
            shot("gestures-\(i)")
            let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -110)), withVelocity: 300, thenHoldForDuration: 0.3)
        }
        print("QAGESTURES \(seen.sorted())")
        for pattern in ["한 손가락으로 쓸기, .*움직이기", "탭, 클릭", "두 번 탭한 뒤 .*, 끌어서 옮기기", "두 손가락으로 탭, 오른쪽 클릭",
                        "두 손가락으로 쓸기, 스크롤", "두 손가락을 .*, 축소와 확대", "세 손가락으로 탭.*, .*(찾|사전)",
                        "(세|네) 손가락.*, .*(Mission Control|미션)", "(세|네) 손가락.*, .*Expos", "(세|네) 손가락.*, .*스페이스",
                        "네 손가락.*, .*앱", "네 손가락.*, .*데스크"] {
            XCTAssertTrue(seen.contains { $0.range(of: pattern, options: .regularExpression) != nil }, "제스처 안내에 없다: \(pattern) — 본 것: \(seen.sorted())")
        }
        bar.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "제스처에서 설정으로 돌아오지 못했다")
    }

    /// 응원하기 · 내 데이터 · 앞으로 만들 기능이 열리고 돌아온다(구매는 누르지 않는다).
    func testButtons_OtherSettingsRowsOpenAndBack() {
        launch()
        openSettings()
        for label in [t.support, t.myData, t.coming] {
            reveal(row(label)).tap()
            XCTAssertTrue(app.navigationBars[t.settings].waitForNonExistence(timeout: 5), "\(label) 을(를) 눌러도 화면이 바뀌지 않았다")
            sleep(4)
            dumpTree("row-\(label)")
            shot("row-\(label)")
            XCTAssertEqual(app.state, .runningForeground, "\(label) 에서 앱이 사라졌다")
            app.navigationBars.element(boundBy: app.navigationBars.count - 1).buttons.firstMatch.tap()
            XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "\(label) 에서 설정으로 돌아오지 못했다")
        }
    }

    /// 연결된 화면(README 의 연출 인자로 띄움, 실제 맥 연결 아님)에서 패드를 만져도 죽지 않고 설정이 열리고 돌아온다.
    func testButtons_ConnectedScreenPadAndSettings() {
        t = .ko
        app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-screenshotState", "connected"]
        app.launch()
        let pad = app.otherElements["트랙패드"].firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "연결된 화면에 트랙패드가 없다")
        shot("connected")
        pad.tap(); pad.doubleTap(); pad.twoFingerTap(); pad.swipeLeft()
        pad.pinch(withScale: 1.5, velocity: 1)
        pad.tap(withNumberOfTaps: 1, numberOfTouches: 3)
        XCTAssertEqual(app.state, .runningForeground, "패드를 만지니 앱이 죽었다")
        XCTAssertTrue(pad.exists, "패드를 만지니 패드가 사라졌다")
        openSettings()
        closeSettings()
        XCTAssertTrue(pad.isHittable, "설정을 닫은 뒤 패드로 돌아오지 않았다")
    }

    /// 설정은 아래로 쓸어 내려도 닫힌다.
    func testButtons_SettingsSwipeDownDismisses() {
        launch()
        openSettings()
        app.navigationBars[t.settings].swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons[t.settings].waitForExistence(timeout: 5), "쓸어 내려도 설정이 닫히지 않았다")
    }
}

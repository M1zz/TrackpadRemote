//
//  QAHelpers.swift
//  QA 화면 테스트가 함께 쓰는 도우미. 앱 소스를 보지 않고 화면에서 찾은 것만 쓴다.
//
import XCTest

/// 언어마다 화면에 나오는 글. 화면 계층(debugDescription)에서 읽어 적었다.
struct QAText {
    let lang: String
    let locale: String
    let settings, done, accel, natural, pinch, swipe, reset: String
    let feedback, siri, backup, backupNow, exportFile, importFile: String
    let shareToMac, macAppLink: String
    let gestures, support, myData, coming: String

    static let ko = QAText(
        lang: "ko", locale: "ko_KR",
        settings: "설정", done: "완료", accel: "가속", natural: "자연스러운 스크롤",
        pinch: "핀치로 확대/축소", swipe: "스와이프 사용", reset: "기본값으로 되돌리기",
        feedback: "피드백 보내기", siri: "Siri와 단축어", backup: "백업 및 복원",
        backupNow: "지금 백업", exportFile: "파일로 내보내기", importFile: "파일에서 가져오기",
        shareToMac: "Mac으로 다운로드 링크 보내기", macAppLink: "Mac 앱 다운로드 링크 보내기",
        gestures: "제스처", support: "개발자 응원하기", myData: "내 데이터는 어디에", coming: "앞으로 만들 기능")

    static let en = QAText(
        lang: "en", locale: "en_US",
        settings: "Settings", done: "Done", accel: "Acceleration", natural: "Natural Scrolling",
        pinch: "Pinch to Zoom", swipe: "Swipe Gestures", reset: "Reset to Defaults",
        feedback: "Send Feedback", siri: "Siri & Shortcuts", backup: "Backup & Restore",
        backupNow: "Back Up Now", exportFile: "Export to File", importFile: "Import from File",
        shareToMac: "Send Download Link to Mac", macAppLink: "Send Mac App Download Link",
        gestures: "Gestures", support: "Support the Developer", myData: "Where My Data Lives", coming: "Coming Features")
}

class QABase: XCTestCase {
    var app: XCUIApplication!
    var t: QAText = .ko

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    func launch(_ text: QAText = .ko) {
        t = text
        app.launchArguments = ["-AppleLanguages", "(\(text.lang))", "-AppleLocale", text.locale]
        app.launch()
        // 처음 실행이면 로컬 네트워크 허용 창이 뜰 수 있다.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["허용", "Allow"] where springboard.buttons[label].waitForExistence(timeout: 2) {
            springboard.buttons[label].tap()
        }
    }

    func relaunch() {
        app.terminate()
        app.launch()
    }

    var list: XCUIElement { app.collectionViews.firstMatch }

    func openSettings() {
        let b = app.buttons[t.settings].firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 10), "첫 화면에 설정 버튼이 없다")
        b.tap()
        XCTAssertTrue(app.navigationBars[t.settings].waitForExistence(timeout: 5), "설정 화면이 열리지 않았다")
    }

    func closeSettings() {
        app.navigationBars[t.settings].buttons[t.done].tap()
        XCTAssertTrue(app.navigationBars[t.settings].waitForNonExistence(timeout: 5), "완료를 눌러도 설정이 닫히지 않았다")
    }

    /// 설정 목록에서 요소가 눌릴 수 있게 될 때까지 굴린다.
    @discardableResult
    func reveal(_ e: XCUIElement) -> XCUIElement {
        func inside() -> Bool {
            guard e.exists, e.isHittable else { return false }
            let f = e.frame, w = app.windows.firstMatch.frame
            return f.minY >= w.minY + 80 && f.maxY <= w.maxY - 10
        }
        func above() -> Bool { e.exists && e.frame.minY < app.windows.firstMatch.frame.minY + 80 }
        // 시트 안 목록은 맨 위에서 아래로 세게 쓸면 시트가 닫힌다 → 짧게 끌어 옮긴다.
        // 화면 왼쪽 끝에서 끌면 목록이 움직이지 않으므로 가운데를 끌고, 지나쳐서 되돌아갈 때마다 폭을 줄인다.
        var step: CGFloat = 140, lastDown: Bool?
        func drag(_ down: Bool) {
            if let l = lastDown, l != down { step = max(40, step * 0.6) }
            lastDown = down
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: down ? step : -step)),
                       withVelocity: 400, thenHoldForDuration: 0.3)
        }
        for _ in 0..<16 where !inside() { drag(above()) }
        for _ in 0..<16 where !inside() { drag(e.exists ? above() : true) }
        return e
    }

    func toggle(_ label: String) -> XCUIElement { app.switches[label].firstMatch }

    func isOn(_ label: String) -> Bool {
        let s = reveal(toggle(label))
        return (s.value as? String) == "1"
    }

    func setToggle(_ label: String, _ on: Bool) {
        let s = reveal(toggle(label))
        if ((s.value as? String) == "1") != on {
            s.switches.firstMatch.exists ? s.switches.firstMatch.tap() : s.tap()
        }
        XCTAssertEqual((s.value as? String) == "1", on, "\(label) 스위치가 바뀌지 않았다")
    }

    /// 기본값으로 되돌리기(켜져 있을 때만). 확인 창이 뜨면 같은 이름의 버튼을 누른다.
    func resetToDefaultsIfNeeded() {
        let b = reveal(app.buttons[t.reset].firstMatch)
        guard b.exists, b.isEnabled else { return }
        b.tap()
        let confirm = app.sheets.buttons.matching(NSPredicate(format: "label CONTAINS %@", t.reset)).firstMatch
        let alertConfirm = app.alerts.buttons.matching(NSPredicate(format: "label CONTAINS %@", t.reset)).firstMatch
        if confirm.waitForExistence(timeout: 2) { confirm.tap() }
        else if alertConfirm.exists { alertConfirm.tap() }
        else {
            // 자리에 뜬 확인 버튼(confirmationDialog 의 popover 등)
            let any = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", t.reset))
            if any.count > 1 { any.element(boundBy: any.count - 1).tap() }
        }
        sleep(1)
    }

    /// 공유 창을 열고 닫는다. 시뮬레이터에는 AirDrop 이 없으므로 공유 창의 닫기 단추로
    /// ① 누르기 전엔 없고 ② 누르면 뜨고 ③ 닫으면 사라지는지 가린다.
    func openAndCloseShareSheet(_ button: XCUIElement) {
        let close = app.buttons["header.closeButton"].firstMatch
        XCTAssertFalse(close.exists, "누르기 전인데 공유 창이 이미 떠 있다")
        button.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 15), "'\(button.label)' 을 눌러도 공유 창이 뜨지 않았다")
        sleep(2)
        shot("share")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 8), "공유 창이 닫히지 않았다")
    }

    /// 시스템 파일 창을 취소로 닫는다. 폴더 안에서 열리면 취소가 없으니 '둘러보기' 로 나간 뒤 취소한다.
    func cancelFilePicker(_ what: String) {
        func button(_ labels: [String]) -> XCUIElement {
            app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        }
        let cancel = button(["취소", "Cancel"]), browse = button(["둘러보기", "Browse"])
        let end = Date().addingTimeInterval(15)
        while !cancel.exists && !browse.exists && Date() < end { usleep(300_000) }
        XCTAssertTrue(cancel.exists || browse.exists, "\(what) 를 눌러도 파일 창이 뜨지 않았다")
        sleep(1)
        dumpTree("picker-\(what)")
        shot("picker-\(what)")
        for _ in 0..<4 where !cancel.exists && browse.exists { browse.tap(); sleep(1) }
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "\(what) 파일 창에서 취소로 나갈 길이 없다")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 8), "\(what) 파일 창이 취소로 닫히지 않았다")
    }

    /// 설정의 줄(글이 부제와 함께 읽히는 줄도 있어 앞부분으로 찾는다).
    func row(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", label, label + ",")).firstMatch
    }

    func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func dumpTree(_ tag: String) {
        print("QADUMP-\(tag)-BEGIN\n\(app.debugDescription)\nQADUMP-\(tag)-END")
    }

    /// 화면에 보이는 모든 글(label · value · placeholder).
    func visibleTexts() -> [String] {
        var out: [String] = []
        for q in [app.staticTexts, app.buttons, app.switches, app.textFields, app.textViews, app.links, app.navigationBars, app.sliders] {
            for e in q.allElementsBoundByIndex where e.exists {
                if !e.label.isEmpty { out.append(e.label) }
                if let p = e.placeholderValue, !p.isEmpty { out.append(p) }
            }
        }
        return out
    }
}

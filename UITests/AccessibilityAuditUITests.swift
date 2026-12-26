import XCTest

/// Mac 없이 갈 수 있는 화면(찾는 중 · 설정 · 제스처)을 접근성 점검에 돌린다.
@MainActor
final class AccessibilityAuditUITests: XCTestCase {
    private let audit = ScreenAudit(launch: { extra in
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenOnboarding", "YES"]
            // 설치한 지 얼마 안 된 것으로 보여 만족도 질문 창이 화면을 덮지 않게 한다(이 실행에서만).
            + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-leeo.engagement.installDate", "<date>2099-01-01T00:00:00Z</date>"] + extra
        app.launch()
        return app
    })

    func testSearchingScreen() throws {
        try audit.run("찾는 중") { app in
            XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 15))
        }
    }

    func testSettings() throws {
        try audit.run("설정") { app in
            let settings = app.buttons["Settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 15))
            for _ in 0..<6 where !settings.isHittable { app.swipeUp() }
            settings.tap()
            XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        }
    }

    func testGestures() throws {
        try audit.run("제스처") { app in
            let settings = app.buttons["Settings"].firstMatch
            XCTAssertTrue(settings.waitForExistence(timeout: 15))
            for _ in 0..<6 where !settings.isHittable { app.swipeUp() }
            settings.tap()
            XCTAssertTrue(app.buttons["Gestures"].firstMatch.waitForExistence(timeout: 15))
            app.buttons["Gestures"].firstMatch.tap()
            XCTAssertTrue(app.navigationBars["Gestures"].waitForExistence(timeout: 15))
        }
    }
}

/// 시스템 접근성 점검을 화면 하나에 돌린다. 걸린 것은 모두 모아 한 번에 알린다.
/// "글자가 끝까지 커지지 않는다" 와 "큰 글씨에서 잘릴 수 있다" 는 짐작이라(글자가 커지며 화면 밖으로 밀려나도 걸린다),
/// 가장 큰 글씨로 다시 띄워 실제로 커지는지 재서 가린다.
@MainActor
struct ScreenAudit {
    let launch: ([String]) -> XCUIApplication
    /// 옆으로 넘기는 칩이 화면 끝에서 잘려 걸리는 것을 거를 폭
    var clippedEdge: CGFloat = 0

    /// 조절 막대 위에서는 쓸어도 화면이 넘어가지 않으므로 왼쪽 가장자리를 끈다.
    private func drag(_ app: XCUIApplication, from: CGFloat, to: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: from))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.06, dy: to)))
    }

    func run(_ name: String, open: (XCUIApplication) -> Void) throws {
        let app = launch([])
        open(app)
        let screen = app.windows.firstMatch.frame
        let bars = [app.navigationBars.firstMatch, app.tabBars.firstMatch, app.searchFields.firstMatch].filter(\.exists).map(\.frame)
        var found: [String] = [], suspects: [String: CGFloat] = [:]
        try app.performAccessibilityAudit { issue in
            // 가리키는 요소가 없는 대비 · 잘림은 시스템 막대 뒤로 비친 글자라 고칠 자리가 없다.
            guard let element = issue.element else {
                if issue.auditType != .contrast, issue.auditType != .textClipped { found.append("\(issue.compactDescription) — ?") }
                return true
            }
            let frame = element.frame
            // 막대와 그 안 · 뒤의 것, 꺼진 단추, Siri 소개와 단축어 단추는 시스템이 그린다.
            if bars.contains(where: { $0.intersects(frame) }) || !element.isEnabled
                || element.identifier.contains("SiriTip") || element.identifier.contains("ShortcutsLink") { return true }
            if issue.auditType == .contrast,
               !screen.insetBy(dx: clippedEdge, dy: 0).contains(frame), clippedEdge > 0 || !screen.contains(frame) { return true }
            // 빈 입력 칸의 안내 글은 시스템이 폭에 맞춰 줄여 끝까지 보여 준다.
            if issue.auditType == .textClipped, element.elementType == .textField { return true }
            if issue.auditType == .dynamicType || issue.auditType == .textClipped, !element.label.isEmpty {
                suspects[element.label] = frame.height
            } else {
                found.append("\(issue.compactDescription) — '\(element.label)' \(frame)")
            }
            return true
        }
        app.terminate()

        if !suspects.isEmpty {
            let big = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
            open(big)
            for (label, height) in suspects {
                let match = big.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
                for _ in 0..<15 where !match.exists { drag(big, from: 0.85, to: 0.3) }
                for _ in 0..<15 where !match.exists { drag(big, from: 0.3, to: 0.85) }
                if !match.exists { found.append("가장 큰 글씨에서 찾지 못함 — '\(label)'") }
                else if match.frame.height < height * 1.4 { found.append("커지지 않음 — '\(label)' \(height) → \(match.frame.height)") }
            }
            big.terminate()
        }
        XCTAssertTrue(found.isEmpty, "\(name)\n" + found.joined(separator: "\n"))
    }
}

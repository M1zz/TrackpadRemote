//
//  ReviewDemoUITests.swift
//  App Review 가 요구한 "실기기 사용 영상" 을 사람 손 없이 찍기 위한 시연 흐름.
//  Mac 에서 TrackpadServer 가 떠 있어야 한다. 화면 녹화는 바깥에서 한다.
//  기능을 가리는 테스트가 아니라 녹화 도구라, 찍을 때만 돈다 — 연결할 Mac 이름을 넘긴다:
//    TEST_RUNNER_DEMO_MAC=iMac xcodebuild test -only-testing:TrackpadRemoteUITests/ReviewDemoUITests …
//
import XCTest

final class ReviewDemoUITests: XCTestCase {
    func testReviewDemo() throws {
        guard let demoMac = ProcessInfo.processInfo.environment["DEMO_MAC"] else {
            throw XCTSkip("시연 녹화용 — DEMO_MAC 을 줄 때만 돈다")
        }
        let app = XCUIApplication()
        XCUIDevice.shared.press(.home)
        sleep(2)
        XCUIDevice.shared.orientation = .landscapeLeft
        app.launch()

        // 처음 실행이면 로컬 네트워크 허용 팝업이 뜬다.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for label in ["허용", "Allow"] where springboard.buttons[label].waitForExistence(timeout: 4) {
            springboard.buttons[label].tap()
        }

        // 찾아낸 Mac 을 눌러 연결한다 (이미 자동 연결됐으면 건너뛴다).
        let connected = app.buttons["Disconnect"]
        if !connected.waitForExistence(timeout: 6) {
            let mac = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", demoMac)).firstMatch
            XCTAssertTrue(mac.waitForExistence(timeout: 30), "Mac 을 찾지 못했다")
            sleep(2)
            mac.tap()
            XCTAssertTrue(connected.waitForExistence(timeout: 30), "연결되지 않았다")
        }
        sleep(2)

        let window = app.windows.firstMatch
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }

        // 한 손가락: 커서 이동
        at(0.30, 0.65).press(forDuration: 0.1, thenDragTo: at(0.65, 0.35), withVelocity: 300, thenHoldForDuration: 0.2)
        sleep(1)
        at(0.65, 0.40).press(forDuration: 0.1, thenDragTo: at(0.40, 0.70), withVelocity: 300, thenHoldForDuration: 0.2)
        sleep(1)
        // 탭: 클릭
        at(0.50, 0.55).tap()
        sleep(1)
        // 두 손가락 탭: 오른쪽 클릭
        window.twoFingerTap()
        sleep(1)
        // 오른쪽 클릭 메뉴를 닫는다
        at(0.50, 0.55).tap()
        sleep(1)
        // 두 손가락 벌리기 · 오므리기: 확대 · 축소
        window.pinch(withScale: 1.8, velocity: 1)
        sleep(1)
        window.pinch(withScale: 0.6, velocity: -1)
        sleep(2)

        // 설정 열고 닫기
        app.buttons["설정"].tap()
        sleep(3)
        app.swipeDown(velocity: .fast)
        sleep(2)

        // 다시 한 번 커서 이동
        at(0.35, 0.40).press(forDuration: 0.1, thenDragTo: at(0.60, 0.65), withVelocity: 250, thenHoldForDuration: 0.5)
        sleep(2)
    }
}

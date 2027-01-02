//
//  TrackpadRemoteApp.swift
//  TrackpadRemote (iOS)
//

import LeeoKit
import SwiftUI

@main
struct TrackpadRemoteApp: App {
    @StateObject private var connection = ConnectionManager()
    @StateObject private var settings = PadSettings()

    init() {
        // 백업 금고 · 사용량 기록 · 분석 싱크 · 크래시 진단 · 사용현황 스냅샷. 전부 실패해도 앱은 그대로 돈다.
        LeeoKit.bootstrap(TrackpadRemoteSpec.self)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(connection)
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                // 감사 · 축하 · 새 버전 안내 (LeeoKit)
                .leeoCelebrations(appName: TrackpadRemoteSpec.displayName)
                // 보낸 의견에 답장이 오면 앱을 열 때 알려 준다
                .leeoFeedbackReplyNotice(TrackpadRemoteSpec.self)
                // Mac 에 이어 써 본 뒤 즐겁게 쓰는지 한 번 묻는다 (만족 → 리뷰, 아쉬움 → 의견, LeeoKit)
                .leeoSatisfactionCheck(TrackpadRemoteSpec.self)
                // 팁 상품을 불러오고 끝나지 않은 팁을 마저 센다.
                .task { await TrackpadRemoteSpec.tipJar.startStandalone() }
        }
    }
}

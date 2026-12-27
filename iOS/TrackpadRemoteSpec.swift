//
//  TrackpadRemoteSpec.swift
//  TrackpadRemote (iOS)
//

import Foundation
import LeeoKit

/// LeeoKit 계약 — 의견 · 리뷰 요청 · 사용 통계 · 크래시 진단 · 새 버전 안내가 여기서 켜진다.
///
/// 의견과 사용 통계는 다른 앱들과 같은 허브 컨테이너(public DB)로 가고, `appIdentifier` 로 나뉜다.
enum TrackpadRemoteSpec: LeeoAppSpec {
    /// 허브에서 이 앱을 묶는 식별 이름. 화면 이름은 `InfoPlist.xcstrings`(내패드 · NaePad)가 쓰인다.
    static let appName = "내패드"
    static let developerEmail = "leeo@kakao.com"
    static let appStoreID: String? = "6806889669"

    static let feedback = LeeoFeedbackConfig(
        containerIdentifier: "iCloud.com.Ysoup.FeedbackHub",
        appIdentifier: "com.leeo.TrackpadRemote"
    )

    /// 앱이 한국어로 떠 있으면 한국어 페이지, 아니면 영어 페이지(docs/en/, 스토어 en-US 와 같은 주소).
    private static let pages = Bundle.main.preferredLocalizations.first == "ko"
        ? "https://m1zz.github.io/TrackpadRemote/"
        : "https://m1zz.github.io/TrackpadRemote/en/"

    static let legal = LeeoLegalConfig(
        privacyURL: URL(string: pages + "privacy/")!,
        supportURL: URL(string: pages + "support/")!,
        createsAccounts: false
    )

    /// 무료 앱. 기능은 팔지 않고 응원(팁)만 받는다.
    static let monetization = LeeoMonetization.free

    /// 개발자 응원(팁). 소모성 세 가지, 작은 것부터. 기능을 열지 않는다 — 무료 앱이라 혼자 돈다(`startStandalone`).
    @MainActor static let tipJar = LeeoTipJar(config: LeeoTipJarConfig(productIDs: [
        "com.leeo.TrackpadRemote.tip.small", "com.leeo.TrackpadRemote.tip.medium", "com.leeo.TrackpadRemote.tip.large",
    ]))

    /// 기본(no-op)에서 실제 싱크로 바꾸는 것이 사용 통계를 켠다.
    static let analytics: any LeeoAnalytics = LeeoUsageAnalytics(spec: TrackpadRemoteSpec.self)

    static let capabilities = LeeoCapabilities(
        implemented: [
            .crashReporting,       // LeeoDiagnostics (MetricKit)
            .analytics,
            .feedbackChannel,
            .policyLinks,
            .supportPage,
            .minimalPermissions    // 로컬 네트워크 하나뿐
        ],
        notApplicable: [
            .accountDeletion: "계정이 없다. 로그인도 회원가입도 없다.",
            .pushNotifications: "사용자에게 보내는 알림이 없다. Mac 과 같은 네트워크에서 바로 이어지는 도구다."
        ]
    )
}

// MARK: - 앞으로 만들 것
//
// 설정 ▸ 앞으로 만들 기능(`LeeoRoadmapView`)이 이 목록을 그대로 보여 준다.
// 개발하다 "이건 다음에" 가 생기면 여기에 한 줄을 더한다. 새 항목은 `.planned`, 손대기 시작하면 `.building`,
// 내보내면 `.shipped("버전")`. id 는 한 번 정하면 바꾸지 않는다. 문구는 사용자 말로, 앱의 모든 언어로 채운다.
extension TrackpadRemoteSpec {
    static var roadmap: [LeeoRoadmapItem] {[
        .init(id: "keyboard", status: .planned,
              title: String(localized: "Type on your Mac", comment: "Roadmap item: keyboard"),
              detail: String(localized: "Type on your iPhone keyboard and the text appears on your Mac.", comment: "Roadmap item detail: keyboard")),
        .init(id: "presenter", status: .planned,
              title: String(localized: "Presentation remote", comment: "Roadmap item: presenter"),
              detail: String(localized: "Big buttons for next and previous slide while you present.", comment: "Roadmap item detail: presenter")),
        .init(id: "media", status: .planned,
              title: String(localized: "Volume and playback", comment: "Roadmap item: media"),
              detail: String(localized: "Change the volume and play or pause without reaching for your Mac.", comment: "Roadmap item detail: media")),
    ]}
}

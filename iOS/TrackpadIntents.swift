//
//  TrackpadIntents.swift
//  TrackpadRemote (iOS)
//
//  Siri · Shortcuts. A trackpad is a screen you touch, so there is little to do
//  by voice — only the two honest ones:
//  "Trackpad 켜줘" opens the pad, which connects by itself when one Mac is around.
//  "Trackpad Mac 앱 링크 줘" returns the download page of the Mac half (URL), to
//  pass on to AirDrop or Messages — the same link Settings shares.
//

import AppIntents
import Foundation

struct OpenTrackpadIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Trackpad"
    static let description = IntentDescription("Opens the trackpad. It connects to your Mac by itself when only one Mac is nearby.")
    /// The pad is the screen itself; there is nothing to do without it.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct MacAppLinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Mac App Link"
    static let description = IntentDescription("Gives the download page for TrackpadServer, the Mac app this trackpad needs.")

    func perform() async throws -> some IntentResult & ReturnsValue<URL> & ProvidesDialog {
        .result(value: CompanionLinks.downloadPage,
                dialog: IntentDialog("Get TrackpadServer for your Mac from this page."))
    }
}

struct TrackpadShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTrackpadIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Connect \(.applicationName) to my Mac",
                "Control my Mac with \(.applicationName)"
            ],
            shortTitle: "Open Trackpad",
            systemImageName: "rectangle.and.hand.point.up.left"
        )
        AppShortcut(
            intent: MacAppLinkIntent(),
            phrases: [
                "Get the Mac app link for \(.applicationName)",
                "Send the \(.applicationName) Mac app link"
            ],
            shortTitle: "Mac App Link",
            systemImageName: "laptopcomputer.and.arrow.down"
        )
    }
}

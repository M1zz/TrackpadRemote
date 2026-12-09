//
//  TrackpadIntents.swift
//  TrackpadRemote (iOS)
//
//  Siri · Shortcuts. A trackpad is a screen you touch, so there is little to do
//  by voice — only the two honest ones:
//  "Trackpad 켜줘" opens the pad, which connects by itself when one computer is around.
//  "Trackpad 컴퓨터 앱 링크 줘" returns the download page of the computer half (URL), to
//  pass on to AirDrop or Messages — the same link Settings shares.
//

import AppIntents
import Foundation

struct OpenTrackpadIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Trackpad"
    static let description = IntentDescription("Opens the trackpad. It connects by itself when only one computer is nearby.")
    /// The pad is the screen itself; there is nothing to do without it.
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        .result()
    }
}

struct ServerAppLinkIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Computer App Link"
    static let description = IntentDescription("Gives the download page for TrackpadServer, the computer app this trackpad needs.")

    func perform() async throws -> some IntentResult & ReturnsValue<URL> & ProvidesDialog {
        .result(value: CompanionLinks.downloadPage,
                dialog: IntentDialog("Get TrackpadServer for your computer from this page."))
    }
}

struct TrackpadShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenTrackpadIntent(),
            phrases: [
                "Open \(.applicationName)",
                "Connect \(.applicationName) to my computer",
                "Control my computer with \(.applicationName)"
            ],
            shortTitle: "Open Trackpad",
            systemImageName: "rectangle.and.hand.point.up.left"
        )
        AppShortcut(
            intent: ServerAppLinkIntent(),
            phrases: [
                "Get the computer app link for \(.applicationName)",
                "Send the \(.applicationName) computer app link"
            ],
            shortTitle: "Computer App Link",
            systemImageName: "laptopcomputer.and.arrow.down"
        )
    }
}

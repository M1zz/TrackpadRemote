//
//  ContentView.swift
//  TrackpadRemote (iOS)
//

import LeeoKit
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var connection: ConnectionManager
    @EnvironmentObject var settings: PadSettings

    #if DEBUG
    // `-screenshotSettings YES` opens the sheet at launch for Tools/make_screenshots.py.
    @State private var isShowingSettings = UserDefaults.standard.bool(forKey: "screenshotSettings")
    #else
    @State private var isShowingSettings = false
    #endif

    /// The gesture guide runs once, the first time a Mac connects.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var isShowingGuide = false

    private let padCornerRadius: CGFloat = 20

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()

            switch connection.state {
            case .connected(let macName):
                trackpadSurface(macName: macName)
                    // 연결되면 패드가 흐릿했다가 선명해지며 나타난다.
                    .transition(.leeoBlur)
            case .connecting(let macName):
                statusView(icon: "wifi", title: "Connecting to \(macName)…", spinning: true)
            case .searching:
                searchingView
            }
        }
        .animation(.easeOut(duration: 0.35), value: connection.state)
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(settings: settings)
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(isPresented: $isShowingGuide) {
            GestureOnboardingView {
                hasSeenOnboarding = true
                isShowingGuide = false
            }
        }
        .onChange(of: connection.state) { _, state in
            announce(state)
            if case .connected = state, !hasSeenOnboarding {
                isShowingGuide = true
            }
        }
        // Keep the screen awake while acting as a trackpad
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    // MARK: - Trackpad

    private func trackpadSurface(macName: String) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label(macName, systemImage: "laptopcomputer")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityLabel("Connected to \(macName)")
                Spacer()
                Button {
                    isShowingSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(.secondary)
                .accessibilityLabel("Settings")

                Button {
                    connection.disconnect()
                } label: {
                    Text("Disconnect")
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(.secondary)
            }
            .font(.body)
            .padding(.horizontal)

            // Letterboxed to the Mac's aspect ratio: the pad is a scale model of
            // the desktop, so it must not be stretched to fill the phone.
            TrackpadView(cornerRadius: padCornerRadius, tuning: settings.tuning) { packet in
                connection.send(packet)
            }
            .aspectRatio(connection.desktopAspect, contentMode: .fit)
            .background(
                RoundedRectangle(cornerRadius: padCornerRadius)
                    .fill(Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: padCornerRadius)
                    .strokeBorder(Color.accentColor.opacity(0.35), lineWidth: 1)
            )
            .overlay(alignment: .top) { topMarker }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(8)
        }
    }

    /// Orientation cue. The phone lies face-up on a desk with no visual cursor
    /// feedback of its own, so the surface has to say which edge is "up".
    private var topMarker: some View {
        VStack(spacing: 3) {
            Image(systemName: "chevron.up")
                .font(.system(size: 9, weight: .bold))
            Text(verbatim: "TOP")
                .font(.system(size: 10, weight: .semibold))
                .kerning(2.5)
        }
        .foregroundStyle(.tertiary)
        .padding(.top, 8)
        // Never swallow a touch meant for the pad
        .allowsHitTesting(false)
        // A cue for the eye; the pad itself tells VoiceOver what it is.
        .accessibilityHidden(true)
    }

    // MARK: - Status screens

    private var searchingView: some View {
        // Centred when it fits, scrollable when the Mac list grows past the
        // screen — which in landscape is only a few entries.
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    statusView(icon: "magnifyingglass", title: "Looking for your Mac…", spinning: true)

                    if !connection.discoveredMacs.isEmpty {
                        VStack(spacing: 12) {
                            ForEach(connection.discoveredMacs, id: \.self) { mac in
                                Button {
                                    connection.invite(mac)
                                } label: {
                                    Label(mac.displayName, systemImage: "laptopcomputer")
                                        .frame(maxWidth: .infinity)
                                        .padding()
                                        .background(Color(.secondarySystemBackground))
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .accessibilityHint("Connects to this Mac")
                                .transition(.leeoBlur)
                            }
                        }
                        .frame(maxWidth: 420)
                        .padding(.horizontal, 32)
                    }

                    companionCard
                        .frame(maxWidth: 420)
                        .padding(.horizontal, 32)

                    // Reachable before a Mac is found: the pad's feel is worth
                    // setting up while waiting, not only once connected.
                    Button {
                        isShowingSettings = true
                    } label: {
                        Label("Settings", systemImage: "slider.horizontal.3")
                            .font(.footnote)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                .padding(.vertical, 24)
                // 찾은 Mac 이 툭 끼어들지 않고 흐릿했다가 선명해지며 줄에 들어온다.
                .animation(.easeOut(duration: 0.3), value: connection.discoveredMacs)
            }
        }
    }

    /// A first-time user watching this spinner has no way to know the other half
    /// of the app lives on the Mac. Say so, and hand them a way to get the link
    /// onto that Mac — AirDrop from the share sheet opens it in the Mac's browser.
    private var companionCard: some View {
        VStack(spacing: 10) {
            Label("Your Mac needs an app too", systemImage: "laptopcomputer.and.iphone")
                .font(.subheadline.weight(.semibold))

            Text("This app works with TrackpadServer on your Mac.\nKeep it running there, and turn on Wi-Fi and Bluetooth on both devices.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            // No `message:` — AirDrop turns attached text into a note on the Mac
            // instead of opening the link.
            ShareLink(item: CompanionLinks.downloadPage,
                      subject: Text(verbatim: "TrackpadServer for Mac")) {
                Label("Send Download Link to Mac", systemImage: "square.and.arrow.up")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.prominentButton)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func statusView(icon: String, title: LocalizedStringKey, spinning: Bool) -> some View {
        VStack(spacing: 16) {
            if spinning {
                ProgressView().controlSize(.large)
            } else {
                Image(systemName: icon).font(.largeTitle)
            }
            Text(title).font(.headline)
        }
        .accessibilityElement(children: .combine)
    }

    /// The whole screen swaps when the Mac comes or goes, and someone using
    /// VoiceOver with the phone face-up on a desk can't see that it did.
    private func announce(_ state: ConnectionManager.State) {
        let message: String
        switch state {
        case .connected(let macName):
            message = String(localized: "Connected to \(macName)")
        case .searching:
            message = String(localized: "Looking for your Mac…")
        case .connecting:
            return
        }
        AccessibilityNotification.Announcement(message).post()
    }
}

extension Color {
    /// Fill of prominent buttons: a blue deep enough for small white text (5:1), which the system blue is not.
    static let prominentButton = Color(red: 0, green: 0.4, blue: 0.87)
}

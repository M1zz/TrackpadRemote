//
//  SettingsView.swift
//  TrackpadRemote (iOS)
//

import LeeoKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: PadSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                // 요금제와 응원이 맨 위: 개발자 응원하기 → 내 회원 카드(응원한 사람은 브론즈 카드를 받는다)
                Section {
                    LeeoTipJarLink<TrackpadRemoteSpec>(tipJar: TrackpadRemoteSpec.tipJar)
                    LeeoMemberCardRow<TrackpadRemoteSpec>()
                } header: {
                    Text(LeeoTipText.planSection)
                }

                Section {
                    NavigationLink("Gestures") { GestureListView() }
                }

                Section {
                    slider(value: $settings.pointerSpeed,
                           range: PadSettings.pointerSpeedRange,
                           title: "Speed",
                           low: "Slower",
                           high: "Faster")

                    Toggle("Acceleration", isOn: $settings.accelerationEnabled)
                } header: {
                    Text("Pointer")
                } footer: {
                    Text("With acceleration off, the pointer moves at the same rate whether you glide slowly or flick fast. Aiming gets more predictable, but crossing the screen takes several swipes.")
                }

                Section {
                    slider(value: $settings.scrollSpeed,
                           range: PadSettings.scrollSpeedRange,
                           title: "Speed",
                           low: "Slower",
                           high: "Faster")

                    Toggle("Natural Scrolling", isOn: $settings.naturalScrolling)
                } header: {
                    Text("Scrolling")
                } footer: {
                    Text("With natural scrolling, content follows your finger. Turn it off and content moves the opposite way.")
                }

                Section {
                    Toggle("Pinch to Zoom", isOn: $settings.pinchEnabled)

                    slider(value: $settings.pinchSensitivity,
                           range: PadSettings.sensitivityRange,
                           title: "Sensitivity",
                           low: "Less",
                           high: "More")
                    .disabled(!settings.pinchEnabled)
                } header: {
                    Text("Two-Finger Zoom")
                } footer: {
                    Text("When off, two fingers always scroll. Zoom is sent as the ⌘= and ⌘- shortcuts, so it moves in steps rather than smoothly.")
                }

                Section {
                    Toggle("Swipe Gestures", isOn: $settings.swipeEnabled)

                    slider(value: $settings.swipeSensitivity,
                           range: PadSettings.sensitivityRange,
                           title: "Sensitivity",
                           low: "Longer",
                           high: "Shorter")
                    .disabled(!settings.swipeEnabled)
                } header: {
                    Text("Three- and Four-Finger Swipes")
                } footer: {
                    Text("Up: Mission Control · Down: App Exposé · Left and right: switch Spaces. They won't work if you changed or turned off these shortcuts (⌃↑ ⌃↓ ⌃← ⌃→) on your Mac.")
                }

                Section {
                    ShareLink(item: CompanionLinks.downloadPage,
                              subject: Text(verbatim: "TrackpadServer for Mac")) {
                        Label("Send Mac App Download Link", systemImage: "laptopcomputer.and.arrow.down")
                    }
                } header: {
                    Text("Mac App")
                } footer: {
                    Text("Each Mac needs TrackpadServer installed to connect. Send the link with AirDrop and it opens right in the Mac's browser.")
                }

                Section {
                    // 의견 보내기 · 리뷰 남기기 · 개인정보 처리방침 · 지원 페이지 · Siri와 단축어 · 버전. 전부 LeeoKit 이 준다.
                    LeeoSupportSection<TrackpadRemoteSpec>()
                    NavigationLink(LeeoRoadmapText.entry) { LeeoRoadmapView<TrackpadRemoteSpec>() }
                } header: {
                    Text("Support")
                }

                Section {
                    Button("Reset to Defaults", role: .destructive) {
                        settings.resetToDefaults()
                    }
                    .disabled(settings.isDefault)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    /// Slider with its ends labelled — a bare track gives no clue which way is
    /// faster, and the pad is being adjusted by feel, not by reading a number.
    private func slider(value: Binding<Double>,
                        range: ClosedRange<Double>,
                        title: LocalizedStringKey,
                        low: LocalizedStringKey,
                        high: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Slider(value: value, in: range) {
                Text(title)
            } minimumValueLabel: {
                Text(low).font(.caption2).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(high).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

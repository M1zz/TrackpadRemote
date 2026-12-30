//
//  GestureOnboardingView.swift
//  TrackpadRemote (iOS)
//
//  The first time a Mac connects, the screen turns into a blank rectangle with
//  nothing on it to say what a two-finger tap or a three-finger swipe does.
//  This walks through the gestures once, right then — before that moment there
//  is no pad to try them on, and the searching screen already covers the Mac app.
//

import LeeoKit
import SwiftUI

/// One gesture and what it does on the Mac. Shared by the first-run guide and
/// the list in Settings so the two never drift apart.
struct GestureItem: Identifiable {
    let id: String
    let fingers: Int
    let gesture: LocalizedStringKey
    let result: LocalizedStringKey

    static let basics: [GestureItem] = [
        .init(id: "move", fingers: 1, gesture: "Slide one finger", result: "Move the pointer"),
        .init(id: "click", fingers: 1, gesture: "Tap", result: "Click"),
        .init(id: "drag", fingers: 1, gesture: "Tap twice, then hold and move", result: "Drag"),
        .init(id: "rightClick", fingers: 2, gesture: "Tap with two fingers", result: "Right-click"),
        .init(id: "scroll", fingers: 2, gesture: "Slide two fingers", result: "Scroll"),
        .init(id: "zoom", fingers: 2, gesture: "Pinch or spread two fingers", result: "Zoom out or in"),
    ]

    static let more: [GestureItem] = [
        .init(id: "lookUp", fingers: 3, gesture: "Tap with three fingers", result: "Look up a word"),
        .init(id: "missionControl", fingers: 3, gesture: "Swipe up with three or four fingers", result: "Mission Control"),
        .init(id: "expose", fingers: 3, gesture: "Swipe down with three or four fingers", result: "App Exposé"),
        .init(id: "spaces", fingers: 3, gesture: "Swipe left or right with three or four fingers", result: "Switch Spaces"),
        .init(id: "apps", fingers: 4, gesture: "Pinch four fingers together", result: "See your apps"),
        .init(id: "desktop", fingers: 4, gesture: "Spread four fingers apart", result: "Show the desktop"),
    ]
}

struct GestureRow: View {
    let item: GestureItem
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Side by side the gesture runs out of room at accessibility sizes, so
        // the result drops below it instead of truncating either half.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 10) {
                Image(systemName: "\(item.fingers).circle")
                    .foregroundStyle(.tint)
                    // The text already says how many fingers.
                    .accessibilityHidden(true)
                Text(item.gesture)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(item.result)
                .fontWeight(.semibold)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// Two pages, skippable, shown once.
struct GestureOnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button("Skip", action: onFinish)
                    .opacity(page == 0 ? 1 : 0)
                    .disabled(page != 0)
            }
            .padding(.horizontal)
            .padding(.top, 8)

            TabView(selection: $page) {
                pageView(title: "Use it like a Mac trackpad",
                         subtitle: "Lay your iPhone flat with TOP facing away from you.",
                         items: GestureItem.basics)
                    .tag(0)
                pageView(title: "Three and four fingers",
                         subtitle: "You can change speed and gestures anytime in Settings.",
                         items: GestureItem.more)
                    .tag(1)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page == 0 {
                    withAnimation(reduceMotion ? nil : .default) { page = 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(page == 0 ? "Next" : "Start")
                    .frame(maxWidth: 240)
            }
            .buttonStyle(.borderedProminent)
            .tint(.prominentButton)
            .controlSize(.large)
            .padding(.vertical, 12)
        }
        .background(Color(.systemBackground))
    }

    private func pageView(title: LocalizedStringKey,
                          subtitle: LocalizedStringKey,
                          items: [GestureItem]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                // 컷의 호흡: 안내가 열릴 때 제목이 먼저, 제스처 줄이 뒤따라 드러난다.
                .leeoStagger(0)
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(items) { GestureRow(item: $0) }
                }
                .leeoStagger(2)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 24)
            // Room for the page dots
            .padding(.bottom, 36)
            .frame(maxWidth: .infinity)
        }
    }
}

/// The same gestures, for whoever skipped the guide or wants a reminder.
struct GestureListView: View {
    var body: some View {
        List {
            Section("One and two fingers") {
                ForEach(GestureItem.basics) { GestureRow(item: $0) }
            }
            Section("Three and four fingers") {
                ForEach(GestureItem.more) { GestureRow(item: $0) }
            }
        }
        .navigationTitle("Gestures")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    GestureOnboardingView {}
}

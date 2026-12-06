//
//  EventInjector.swift
//  TrackpadServer (macOS)
//
//  Translates InputPackets into CGEvents.
//  Requires Accessibility permission (System Settings > Privacy & Security
//  > Accessibility). Not available to sandboxed apps.
//

import Foundation
import CoreGraphics
import AppKit
import os

let injectorLog = Logger(subsystem: "com.hyunholee.TrackpadServer", category: "injector")

/// Safe to hand across isolation domains: every mutable field is touched only
/// inside `queue`, and the screen layout lives behind a lock. The compiler can't
/// see that, so the conformance is unchecked.
final class EventInjector: @unchecked Sendable {

    /// Serial queue so events are injected in arrival order.
    private let queue = DispatchQueue(label: "trackpad.event-injector", qos: .userInteractive)

    /// Every screen plus their union, in CGEvent coordinates (top-left origin,
    /// y down). Read from the injector queue, written from the main thread when
    /// the screen layout changes, so it lives behind a lock.
    private let layout = OSAllocatedUnfairLock<ScreenLayout>(initialState: ScreenLayout())

    struct ScreenLayout {
        var frames: [CGRect] = []
        var union: CGRect = .zero
    }

    private var position: CGPoint = .zero
    private var isDragging = false
    /// Moves arrive at touch rate; log a sample rather than every one.
    private var moveCount = 0
    private var lastMoveTime: CFAbsoluteTime = 0
    /// Idle gap after which the cursor may have been moved by something else.
    private let resyncIdleInterval: CFAbsoluteTime = 0.4

    init() {
        position = CGEvent(source: nil)?.location ?? .zero
    }

    // MARK: - Permission

    static func checkPermission(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Screen geometry

    /// Union of every screen, converted to CGEvent coordinates. NSScreen must be
    /// read on the main thread, so this is cached rather than read per packet.
    @MainActor
    static func currentScreenLayout() -> ScreenLayout {
        let screens = NSScreen.screens
        guard let mainHeight = screens.first?.frame.height else { return ScreenLayout() }

        var frames: [CGRect] = []
        var union: CGRect = .null
        for screen in screens {
            let f = screen.frame
            // AppKit is bottom-left origin; CGEvent is top-left origin.
            let cg = CGRect(x: f.origin.x,
                            y: mainHeight - f.origin.y - f.height,
                            width: f.width,
                            height: f.height)
            frames.append(cg)
            union = union.union(cg)
        }
        return ScreenLayout(frames: frames, union: union.isNull ? .zero : union)
    }

    /// Call on launch and whenever the display arrangement changes.
    @MainActor
    func refreshScreenLayout() -> CGRect {
        let current = Self.currentScreenLayout()
        layout.withLock { $0 = current }
        injectorLog.info("screens: \(current.frames.count, privacy: .public), desktop \(current.union.debugDescription, privacy: .public)")
        return current.union
    }

    // MARK: - Packet handling

    func handle(_ packet: InputPacket) {
        queue.async { [weak self] in
            guard let self else { return }
            switch packet.type {
            case .moveRelative:
                // A full swipe across the pad is 1; clamping keeps the Int64 delta fields from overflowing.
                self.move(byNormalized: CGPoint(x: CGFloat(max(-1, min(packet.a, 1))),
                                                y: CGFloat(max(-1, min(packet.b, 1)))))
            case .leftClick:
                self.click(button: .left, count: Self.clickCount(packet.a))
            case .rightClick:
                self.click(button: .right, count: Self.clickCount(packet.a))
            case .scroll:
                self.scroll(dx: Self.scrollPixels(packet.a), dy: Self.scrollPixels(packet.b))
            case .dragBegin:
                self.dragBegin()
            case .dragEnd:
                self.dragEnd()
            case .swipe:
                guard let direction = SwipeDirection(rawValue: UInt8(max(0, min(packet.a, 255)))) else { break }
                self.swipe(direction)
            case .zoom:
                self.zoom(in: packet.a > 0)
            case .systemAction:
                guard let action = SystemAction(rawValue: UInt8(max(0, min(packet.a, 255)))) else { break }
                self.perform(action)
            case .screenInfo:
                break   // Mac sends this; it never receives it.
            }
        }
    }

    /// Packet values come from another device; out-of-range floats trap Int conversions.
    private static func clickCount(_ value: Float) -> Int64 {
        Int64(max(1, min(value, 3)))
    }

    private static func scrollPixels(_ value: Float) -> Int32 {
        Int32(max(-10_000, min(value, 10_000)).rounded())
    }

    // MARK: - Injection

    private func move(byNormalized d: CGPoint) {
        let current = layout.withLock { $0 }
        guard current.union.width > 0 else {
            injectorLog.error("move dropped: no known screens")
            return
        }

        // The phone sends fractions of its own pad width; scaling by desktop
        // width makes one full swipe cover the desktop regardless of phone size.
        let delta = CGPoint(x: d.x * current.union.width,
                            y: d.y * current.union.width)

        // We track the position ourselves: CGEvent's reported location lags
        // behind rapid injection, so reading it every packet would drop motion.
        // But a real mouse may have moved the cursor while the pad was idle, so
        // resync whenever there is a gap between gestures.
        let now = CFAbsoluteTimeGetCurrent()
        if now - lastMoveTime > resyncIdleInterval, let live = CGEvent(source: nil)?.location {
            position = live
        }
        lastMoveTime = now

        let target = clamp(CGPoint(x: position.x + delta.x, y: position.y + delta.y), to: current)
        position = target

        let type: CGEventType = isDragging ? .leftMouseDragged : .mouseMoved
        let event = CGEvent(mouseEventSource: nil,
                            mouseType: type,
                            mouseCursorPosition: position,
                            mouseButton: .left)
        // Delta fields help apps (games, etc.) that read relative motion
        event?.setIntegerValueField(.mouseEventDeltaX, value: Int64(delta.x.rounded()))
        event?.setIntegerValueField(.mouseEventDeltaY, value: Int64(delta.y.rounded()))
        event?.post(tap: .cghidEventTap)

        moveCount += 1
        if moveCount % 30 == 1 {
            let landed = CGEvent(source: nil)?.location ?? .zero
            injectorLog.debug("move #\(self.moveCount, privacy: .public) delta(\(delta.x, privacy: .public), \(delta.y, privacy: .public)) -> target(\(target.x, privacy: .public), \(target.y, privacy: .public)); cursor is now (\(landed.x, privacy: .public), \(landed.y, privacy: .public)); event built: \(event != nil, privacy: .public)")
        }
    }

    /// `count` is decided on the phone, which knows the real tap timing, rather
    /// than re-guessed here from packet arrival times.
    private func click(button: CGMouseButton, count: Int64) {
        let clickState = max(1, min(count, 3))
        injectorLog.info("click \(button == .left ? "left" : "right", privacy: .public) x\(clickState, privacy: .public) at (\(self.position.x, privacy: .public), \(self.position.y, privacy: .public))")

        let (downType, upType): (CGEventType, CGEventType) = button == .left
            ? (.leftMouseDown, .leftMouseUp)
            : (.rightMouseDown, .rightMouseUp)

        for type in [downType, upType] {
            let event = CGEvent(mouseEventSource: nil,
                                mouseType: type,
                                mouseCursorPosition: position,
                                mouseButton: button)
            event?.setIntegerValueField(.mouseEventClickState, value: clickState)
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Keeps the cursor on a real display. Points between two differently sized
    /// screens fall inside the union but on no screen at all, so clamp to the
    /// nearest frame rather than to the union rect.
    private func clamp(_ p: CGPoint, to layout: ScreenLayout) -> CGPoint {
        if layout.frames.contains(where: { $0.contains(p) }) { return p }

        var best = p
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for frame in layout.frames {
            let clamped = CGPoint(x: min(max(p.x, frame.minX), frame.maxX - 1),
                                  y: min(max(p.y, frame.minY), frame.maxY - 1))
            let d = hypot(clamped.x - p.x, clamped.y - p.y)
            if d < bestDistance {
                bestDistance = d
                best = clamped
            }
        }
        return best
    }

    // MARK: - Multi-finger gestures
    //
    // These are posted as the keyboard shortcuts macOS already binds to the same
    // actions, not as synthetic trackpad gesture events. Injecting real
    // NSEventTypeSwipe/Magnify means writing undocumented fields into a CGEvent
    // whose type isn't in CGEventType at all; the shortcuts are public API, do
    // exactly the same thing, and don't break on an OS update. The cost is that
    // a user who has rebound or disabled these shortcuts loses the gesture, and
    // that zoom is stepped rather than continuous.

    private enum Key {
        static let leftArrow: CGKeyCode  = 0x7B
        static let rightArrow: CGKeyCode = 0x7C
        static let downArrow: CGKeyCode  = 0x7D
        static let upArrow: CGKeyCode    = 0x7E
        static let equals: CGKeyCode     = 0x18   // Cmd+= is zoom in
        static let minus: CGKeyCode      = 0x1B
        static let d: CGKeyCode          = 0x02   // Ctrl+Cmd+D is Look Up
        static let f11: CGKeyCode        = 0x67   // Show Desktop
    }

    private func swipe(_ direction: SwipeDirection) {
        // Content follows the fingers: swiping left drags the current space out
        // to the left, which brings the space on the right into view.
        let key: CGKeyCode
        switch direction {
        case .up:    key = Key.upArrow      // Mission Control
        case .down:  key = Key.downArrow    // App Exposé
        case .left:  key = Key.rightArrow   // next space to the right
        case .right: key = Key.leftArrow    // previous space
        }
        injectorLog.info("swipe \(String(describing: direction), privacy: .public)")
        postKey(key, flags: .maskControl)
    }

    private func zoom(in zoomingIn: Bool) {
        injectorLog.info("zoom \(zoomingIn ? "in" : "out", privacy: .public)")
        postKey(zoomingIn ? Key.equals : Key.minus, flags: .maskCommand)
    }

    private func perform(_ action: SystemAction) {
        injectorLog.info("action \(String(describing: action), privacy: .public)")
        switch action {
        case .lookUp:
            postKey(Key.d, flags: [.maskControl, .maskCommand])
        case .showDesktop:
            // A real function-key press carries the fn flag, and the system's
            // Show Desktop binding is recorded with it.
            postKey(Key.f11, flags: .maskSecondaryFn)
        case .launchpad:
            openLaunchpad()
        }
    }

    /// The one gesture with no default shortcut to post, so open the app itself.
    /// macOS 26 replaced Launchpad with Apps.
    private func openLaunchpad() {
        let candidates = ["/System/Applications/Apps.app", "/System/Applications/Launchpad.app"]
        guard let path = candidates.first(where: { FileManager.default.fileExists(atPath: $0) }) else {
            injectorLog.error("launchpad: neither Apps nor Launchpad is installed")
            return
        }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path),
                                           configuration: NSWorkspace.OpenConfiguration())
    }

    private func postKey(_ keyCode: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source,
                                virtualKey: keyCode,
                                keyDown: isDown)
            // Assigning flags after creation, not merging: the source carries the
            // real keyboard's current modifiers, and a Shift the user happens to
            // be holding would turn Cmd+= into Cmd++.
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private func scroll(dx: Int32, dy: Int32) {
        // Pixel-unit scrolling feels like a real trackpad (vs. line units)
        let event = CGEvent(scrollWheelEvent2Source: nil,
                            units: .pixel,
                            wheelCount: 2,
                            wheel1: dy,   // vertical
                            wheel2: dx,   // horizontal
                            wheel3: 0)
        event?.post(tap: .cghidEventTap)
    }

    private func dragBegin() {
        guard !isDragging else { return }
        isDragging = true
        CGEvent(mouseEventSource: nil,
                mouseType: .leftMouseDown,
                mouseCursorPosition: position,
                mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }

    private func dragEnd() {
        guard isDragging else { return }
        isDragging = false
        CGEvent(mouseEventSource: nil,
                mouseType: .leftMouseUp,
                mouseCursorPosition: position,
                mouseButton: .left)?
            .post(tap: .cghidEventTap)
    }
}

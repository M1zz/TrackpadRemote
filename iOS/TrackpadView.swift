//
//  TrackpadView.swift
//  TrackpadRemote (iOS)
//
//  UIKit touch surface wrapped for SwiftUI.
//
//  A real trackpad, not a tablet: the pad reports how far the finger moved, and
//  the cursor continues from wherever it already is. Touching the pad never warps
//  the cursor, and lifting and replacing a finger repositions the cursor's origin
//  the way it does on a Magic Trackpad.
//
//  The view is sized to the desktop's aspect ratio by the parent, so one full
//  swipe across the pad covers the whole desktop at rest gain.
//
//  Gestures:
//    - 1-finger move        -> cursor moves by that much (with acceleration)
//    - 1-finger tap         -> left click (2nd/3rd fast tap -> double/triple click)
//    - 2-finger tap         -> right click
//    - 2-finger pan         -> scroll (natural direction)
//    - 2-finger pinch       -> zoom in/out (stepped)
//    - 3-finger tap         -> look up
//    - 3/4-finger swipe     -> Mission Control, App Exposé, spaces
//    - 4-finger pinch       -> Launchpad (together) / Show Desktop (apart)
//    - double-tap + hold    -> drag (dragBegin ... move ... dragEnd)
//

import SwiftUI
import UIKit

struct TrackpadView: UIViewRepresentable {
    /// Matches the surface's background shape so ripples are clipped to it.
    let cornerRadius: CGFloat
    let tuning: PadTuning
    let send: (InputPacket) -> Void

    func makeUIView(context: Context) -> TrackpadUIView {
        let view = TrackpadUIView()
        view.send = send
        view.tuning = tuning
        view.layer.cornerRadius = cornerRadius
        view.layer.masksToBounds = true
        return view
    }

    func updateUIView(_ uiView: TrackpadUIView, context: Context) {
        uiView.send = send
        uiView.tuning = tuning
        uiView.layer.cornerRadius = cornerRadius
    }
}

final class TrackpadUIView: UIView {

    var send: ((InputPacket) -> Void)?

    /// User-adjustable feel. Everything below is fixed because it describes what
    /// a tap *is*, not how fast it should feel.
    var tuning = PadTuning()

    // Tuning
    private let tapMaxDuration: TimeInterval = 0.25
    private let tapMaxMovement: CGFloat = 10
    /// Window for chaining taps into a double/triple click, and for starting a drag.
    private let multiTapWindow: TimeInterval = 0.3
    /// A follow-up tap this far from the previous one starts a new click chain.
    private let multiTapMaxDistance: CGFloat = 44
    private let maxClickCount: Float = 3
    /// Points per event at which acceleration reaches maxGain.
    private let accelerationDivisor: CGFloat = 9.0
    /// Evidence (in points) to accumulate before committing a two-finger gesture
    /// to scrolling or pinching. Too low and a slightly uneven scroll zooms.
    private let twoFingerDecisionThreshold: CGFloat = 24
    /// Change in four-finger spread, in points, that counts as a thumb pinch.
    private let fourFingerPinchThreshold: CGFloat = 30
    private let rippleRadius: CGFloat = 26
    private let rippleDuration: CFTimeInterval = 0.35

    // Touch tracking state
    private var activeTouches = Set<UITouch>()
    private var maxSimultaneousTouches = 0
    private var gestureStartTime: TimeInterval = 0
    private var gestureStartPoint: CGPoint = .zero
    private var totalMovement: CGFloat = 0
    private var lastPoint: CGPoint?
    private var lastTwoFingerCentroid: CGPoint?
    private var isDragging = false
    private var pendingDrag = false

    /// Two fingers can mean scroll or pinch. Decide once, from whichever is
    /// clearly winning, then stay decided — switching mid-gesture feels broken.
    private enum TwoFingerMode { case undecided, scroll, pinch }
    private var twoFingerMode: TwoFingerMode = .undecided
    private var scrollEvidence: CGFloat = 0
    private var pinchEvidence: CGFloat = 0
    private var lastSpread: CGFloat?
    private var pinchAccumulator: CGFloat = 0

    /// Three- and four-finger gestures fire once per gesture, not once per frame.
    private var threeFingerStart: CGPoint?
    private var fourFingerStart: CGPoint?
    private var fourFingerStartSpread: CGFloat = 0
    private var didFireSwipe = false

    // Click-chain state, kept across gestures
    private var lastTapEndTime: TimeInterval = 0
    private var lastTapPoint: CGPoint = .zero
    private var clickCount: Float = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
        setUpAccessibility()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // MARK: - Touch lifecycle

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Several fingers can land in the same event, skipping the one-finger
        // branch below; the tap timer still has to start with the first of them.
        if activeTouches.isEmpty, let touch = touches.first {
            gestureStartTime = touch.timestamp
            totalMovement = 0
        }
        for t in touches {
            activeTouches.insert(t)
            showRipple(at: t.location(in: self))
        }
        maxSimultaneousTouches = max(maxSimultaneousTouches, activeTouches.count)

        if activeTouches.count == 1, let touch = touches.first {
            let p = touch.location(in: self)
            gestureStartTime = touch.timestamp
            gestureStartPoint = p
            totalMovement = 0

            // Continue the click chain only if this tap lands near the last one
            // and soon enough; otherwise it's the start of a new chain.
            let soonEnough = touch.timestamp - lastTapEndTime < multiTapWindow
            let closeEnough = hypot(p.x - lastTapPoint.x, p.y - lastTapPoint.y) < multiTapMaxDistance
            if !(soonEnough && closeEnough) {
                clickCount = 0
            }
            // Double-tap-and-hold begins a drag
            pendingDrag = soonEnough && closeEnough && clickCount >= 1

            // Deliberately no packet here: the cursor stays where the user left it.
            lastPoint = p

        } else if activeTouches.count == 2 {
            lastTwoFingerCentroid = centroid(of: activeTouches)
            lastSpread = spread(of: activeTouches)
            twoFingerMode = .undecided
            scrollEvidence = 0
            pinchEvidence = 0
            pinchAccumulator = 0
            // A second finger cancels any pending drag and any click chain
            pendingDrag = false
            clickCount = 0

        } else if activeTouches.count == 3 {
            threeFingerStart = centroid(of: activeTouches)
            didFireSwipe = false
            // Whatever the two fingers were doing, this is a different gesture.
            twoFingerMode = .undecided
            lastTwoFingerCentroid = nil
            lastSpread = nil

        } else if activeTouches.count == 4 {
            fourFingerStart = centroid(of: activeTouches)
            fourFingerStartSpread = spread(of: activeTouches)
            // The first three fingers were only on their way to four.
            threeFingerStart = nil
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if activeTouches.count == 1, let touch = touches.first {
            // Once a gesture has been multi-touch, don't warp the cursor to a
            // leftover finger when the others lift.
            guard maxSimultaneousTouches == 1 else { return }

            let p = touch.location(in: self)
            guard let last = lastPoint else { lastPoint = p; return }
            let rawDx = p.x - last.x
            let rawDy = p.y - last.y
            lastPoint = p
            totalMovement += abs(rawDx) + abs(rawDy)

            // Movement past threshold while a drag is pending = drag start
            if pendingDrag && !isDragging && totalMovement > tapMaxMovement {
                isDragging = true
                pendingDrag = false
                send?(InputPacket(type: .dragBegin))
            }

            sendDelta(dx: rawDx, dy: rawDy)

        } else if activeTouches.count == 2 {
            // Two fingers left over from a three- or four-finger gesture must not
            // start scrolling or zooming while they lift.
            guard maxSimultaneousTouches == 2 else { return }
            handleTwoFingers()

        } else if activeTouches.count == 3 {
            handleThreeFingers()

        } else if activeTouches.count == 4 {
            handleFourFingers()
        }
    }

    // MARK: - Multi-finger gestures

    private func handleTwoFingers() {
        let c = centroid(of: activeTouches)
        let s = spread(of: activeTouches)
        defer {
            lastTwoFingerCentroid = c
            lastSpread = s
        }
        guard let lastCentroid = lastTwoFingerCentroid, let lastSpread else { return }

        let panDelta = CGPoint(x: c.x - lastCentroid.x, y: c.y - lastCentroid.y)
        let spreadDelta = s - lastSpread
        totalMovement += hypot(panDelta.x, panDelta.y) + abs(spreadDelta)

        if twoFingerMode == .undecided {
            guard tuning.pinchEnabled else {
                twoFingerMode = .scroll
                return
            }
            scrollEvidence += hypot(panDelta.x, panDelta.y)
            pinchEvidence += abs(spreadDelta)
            guard max(scrollEvidence, pinchEvidence) > twoFingerDecisionThreshold else { return }
            twoFingerMode = pinchEvidence > scrollEvidence ? .pinch : .scroll
        }

        switch twoFingerMode {
        case .scroll:
            // Natural scrolling: content follows fingers
            let direction: CGFloat = tuning.naturalScrolling ? 1 : -1
            send?(InputPacket(type: .scroll,
                              a: Float(panDelta.x * tuning.scrollMultiplier * direction),
                              b: Float(panDelta.y * tuning.scrollMultiplier * direction)))
        case .pinch:
            // Zoom is stepped on the Mac side, so emit a notch per unit of spread
            // rather than streaming every pixel of it.
            pinchAccumulator += spreadDelta
            while abs(pinchAccumulator) >= tuning.pinchStepDistance {
                let zoomingIn = pinchAccumulator > 0
                pinchAccumulator -= zoomingIn ? tuning.pinchStepDistance : -tuning.pinchStepDistance
                send?(InputPacket(type: .zoom, a: zoomingIn ? 1 : -1))
            }
        case .undecided:
            break
        }
    }

    private func handleThreeFingers() {
        guard tuning.swipeEnabled, !didFireSwipe, let start = threeFingerStart else { return }
        let c = centroid(of: activeTouches)
        let dx = c.x - start.x
        let dy = c.y - start.y
        totalMovement += abs(dx) + abs(dy)

        guard max(abs(dx), abs(dy)) > tuning.swipeThreshold else { return }
        didFireSwipe = true
        send?(InputPacket(type: .swipe, a: Float(swipeDirection(dx: dx, dy: dy).rawValue)))
    }

    /// Four fingers moving together are the same swipe as three — macOS lets
    /// people put Mission Control and spaces on either count, so both work.
    /// Changing their spread is the thumb pinch: together for Launchpad, apart
    /// for the desktop.
    private func handleFourFingers() {
        guard !didFireSwipe, let start = fourFingerStart else { return }
        let c = centroid(of: activeTouches)
        let dx = c.x - start.x
        let dy = c.y - start.y
        let travel = max(abs(dx), abs(dy))
        let spreadChange = spread(of: activeTouches) - fourFingerStartSpread
        totalMovement += abs(dx) + abs(dy) + abs(spreadChange)

        // A thumb closing in drags the centroid along, and a swipe wobbles the
        // spread, so each must beat the other as well as its own threshold.
        if abs(spreadChange) > fourFingerPinchThreshold, abs(spreadChange) > travel {
            didFireSwipe = true
            let action: SystemAction = spreadChange < 0 ? .launchpad : .showDesktop
            send?(InputPacket(type: .systemAction, a: Float(action.rawValue)))
        } else if tuning.swipeEnabled, travel > tuning.swipeThreshold, travel > abs(spreadChange) {
            didFireSwipe = true
            send?(InputPacket(type: .swipe, a: Float(swipeDirection(dx: dx, dy: dy).rawValue)))
        }
    }

    /// The dominant axis wins.
    private func swipeDirection(dx: CGFloat, dy: CGFloat) -> SwipeDirection {
        abs(dx) > abs(dy)
            ? (dx > 0 ? .right : .left)
            : (dy > 0 ? .down : .up)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { activeTouches.remove(t) }

        // Fingers rarely lift in the same event; only judge the gesture once the
        // last one is up, so a 2-finger tap isn't misread as a 1-finger tap.
        guard activeTouches.isEmpty, let touch = touches.first else {
            lastTwoFingerCentroid = nil
            return
        }
        defer { resetGestureState() }

        if isDragging {
            send?(InputPacket(type: .dragEnd))
            clickCount = 0
            return
        }

        let duration = touch.timestamp - gestureStartTime
        guard duration < tapMaxDuration, totalMovement < tapMaxMovement else {
            clickCount = 0
            return
        }

        switch maxSimultaneousTouches {
        case 1:
            clickCount = min(clickCount + 1, maxClickCount)
            send?(InputPacket(type: .leftClick, a: clickCount))
            lastTapEndTime = touch.timestamp
            lastTapPoint = gestureStartPoint
        case 2:
            send?(InputPacket(type: .rightClick, a: 1))
            clickCount = 0
        case 3:
            send?(InputPacket(type: .systemAction, a: Float(SystemAction.lookUp.rawValue)))
            clickCount = 0
        default:
            // A Mac trackpad gives a four-finger tap no meaning either.
            clickCount = 0
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { activeTouches.remove(t) }
        if activeTouches.isEmpty {
            if isDragging { send?(InputPacket(type: .dragEnd)) }
            clickCount = 0
            resetGestureState()
        }
    }

    // MARK: - Accessibility

    /// VoiceOver would otherwise eat every touch as its own navigation gesture,
    /// so the pad asks for direct touch. The actions give Switch Control, Full
    /// Keyboard Access and the VoiceOver actions rotor a way to click without
    /// performing the gestures at all.
    private func setUpAccessibility() {
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Trackpad")
        accessibilityHint = String(localized: "Touches go straight to your Mac.")
        accessibilityTraits = .allowsDirectInteraction
        accessibilityCustomActions = [
            action("Click") { [InputPacket(type: .leftClick, a: 1)] },
            // macOS counts a double click from the click state of two clicks in a row.
            action("Double-click") { [InputPacket(type: .leftClick, a: 1), InputPacket(type: .leftClick, a: 2)] },
            action("Right-click") { [InputPacket(type: .rightClick, a: 1)] },
            action("Mission Control") { [InputPacket(type: .swipe, a: Float(SwipeDirection.up.rawValue))] },
            action("Show the desktop") { [InputPacket(type: .systemAction, a: Float(SystemAction.showDesktop.rawValue))] },
        ]
    }

    private func action(_ name: String.LocalizationValue,
                        _ packets: @escaping () -> [InputPacket]) -> UIAccessibilityCustomAction {
        UIAccessibilityCustomAction(name: String(localized: name)) { [weak self] _ in
            guard let send = self?.send else { return false }
            packets().forEach(send)
            return true
        }
    }

    // MARK: - Touch feedback

    /// Expanding ring at the point touched. On an absolute pad the finger is the
    /// cursor, so the surface has to confirm *where* it read the touch — there is
    /// no on-screen cursor here to do that.
    private func showRipple(at point: CGPoint) {
        let ring = CAShapeLayer()
        ring.path = UIBezierPath(arcCenter: .zero,
                                 radius: rippleRadius,
                                 startAngle: 0,
                                 endAngle: .pi * 2,
                                 clockwise: true).cgPath
        ring.position = point
        ring.fillColor = UIColor.tintColor.withAlphaComponent(0.18).cgColor
        ring.strokeColor = UIColor.tintColor.withAlphaComponent(0.9).cgColor
        ring.lineWidth = 1.5
        ring.opacity = 0
        layer.addSublayer(ring)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak ring] in ring?.removeFromSuperlayer() }

        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 0.45
        scale.toValue = 1.15

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1.0
        fade.toValue = 0.0

        let group = CAAnimationGroup()
        // With Reduce Motion the ring only fades where it landed; it doesn't grow.
        group.animations = UIAccessibility.isReduceMotionEnabled ? [fade] : [scale, fade]
        group.duration = rippleDuration
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        group.isRemovedOnCompletion = false
        group.fillMode = .forwards
        ring.add(group, forKey: "ripple")

        CATransaction.commit()
    }

    // MARK: - Helpers

    /// Sends the movement as a fraction of the pad's width, so the Mac can scale
    /// it to any desktop without knowing this phone's size. Both axes divide by
    /// width on purpose: dividing y by height would skew diagonals whenever the
    /// pad's aspect drifts from the desktop's.
    private func sendDelta(dx: CGFloat, dy: CGFloat) {
        guard bounds.width > 0 else { return }
        let (ax, ay) = accelerated(dx: dx, dy: dy)
        send?(InputPacket(type: .moveRelative,
                          a: Float(ax / bounds.width),
                          b: Float(ay / bounds.width)))
    }

    /// Pointer acceleration, the part that makes a trackpad feel like a trackpad:
    /// slow moves stay under rest gain so small targets are reachable, fast flicks
    /// multiply up so the cursor can cross the screen without a second swipe.
    private func accelerated(dx: CGFloat, dy: CGFloat) -> (CGFloat, CGFloat) {
        let speed = hypot(dx, dy)
        let multiplier = tuning.minGain + min(speed / accelerationDivisor,
                                             max(0, tuning.maxGain - tuning.minGain))
        return (dx * multiplier, dy * multiplier)
    }

    private func resetGestureState() {
        maxSimultaneousTouches = 0
        lastPoint = nil
        lastTwoFingerCentroid = nil
        lastSpread = nil
        twoFingerMode = .undecided
        scrollEvidence = 0
        pinchEvidence = 0
        pinchAccumulator = 0
        threeFingerStart = nil
        fourFingerStart = nil
        fourFingerStartSpread = 0
        didFireSwipe = false
        isDragging = false
        pendingDrag = false
        totalMovement = 0
    }

    /// Mean distance from the centroid. Works for any finger count, unlike the
    /// usual two-point distance, so a third finger landing doesn't spike it.
    private func spread(of touches: Set<UITouch>) -> CGFloat {
        guard touches.count > 1 else { return 0 }
        let c = centroid(of: touches)
        var total: CGFloat = 0
        for t in touches {
            let p = t.location(in: self)
            total += hypot(p.x - c.x, p.y - c.y)
        }
        return total / CGFloat(touches.count)
    }

    private func centroid(of touches: Set<UITouch>) -> CGPoint {
        var x: CGFloat = 0, y: CGFloat = 0
        for t in touches {
            let p = t.location(in: self)
            x += p.x
            y += p.y
        }
        let n = CGFloat(touches.count)
        return CGPoint(x: x / n, y: y / n)
    }
}

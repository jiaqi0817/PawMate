import AppKit

/// Scroll input is a gesture, not a request to rotate on every event.
/// Trackpads mark gesture boundaries. Phase-less mouse wheels use a quiet gap.
struct ScrollRoll {
    struct Sample {
        var phase: CGFloat = 0
        var tuck: CGFloat = 0
        var turnFreedom: CGFloat = 1
    }

    private struct Turn {
        let start: Double
        var duration = 0.90
        var from = 0.0
        var to = 1.0
        var landing = false

        // The shoulders turn fastest midway through the rig's bank. Split
        // recovery time between limb motion and actual angular distance so a
        // click can still take over in 125 ms without a whip through the flank.
        func phase(at t: Double) -> Double {
            guard landing && t > 0 && t < 1 else { return from + (to-from)*t }
            func arc(_ x: Double) -> Double {
                let u = max(0, min(1, (x-0.08)/0.83))
                let f = u*u*(3-2*u)
                return 0.42*x + 0.58*(f + 0.49*sin(2*Double.pi*f)/(2*Double.pi))
            }
            let target = arc(from)*(1-t) + arc(to)*t
            var a = min(from,to), b = max(from,to)
            for _ in 0..<14 {
                let mid = (a+b)*0.5
                if arc(mid) < target { a=mid } else { b=mid }
            }
            return (a+b)*0.5
        }

        func progress(_ now: Double) -> Double {
            min(1, max(0, (now - start) / duration))
        }
    }

    private var current: Turn?
    private var queued = false
    private var lastInput: Double?
    private var ended = false
    private var charge = 0.0
    private var consumed = false
    var isActive: Bool { current != nil }

    /// Returns true for deliberate scroll activity, including continued input
    /// during the same gesture. Only the first threshold crossing starts a turn.
    mutating func scroll(at now: Double, distance: Double, precise: Bool,
                         phase: NSEvent.Phase = [], momentum: NSEvent.Phase = [],
                         blocked: Bool = false) -> Bool {
        guard momentum.isEmpty else { return false }
        if !phase.isDisjoint(with: [.ended, .cancelled]) {
            ended = true
            return false
        }
        guard phase.isEmpty || !phase.isDisjoint(with: [.began, .changed]) else { return false }
        let gap = now - (lastInput ?? -.infinity)
        if lastInput == nil || (phase.contains(.began) && (ended || gap > 0.34))
            || ((phase.isEmpty || ended) && gap > 0.34) {
            consumed = false
            charge = 0
        }
        ended = false
        lastInput = now
        if blocked { consumed = true; return false }
        guard distance > 0.01 else { return false }
        if consumed { return true }
        // Accumulate small precise deltas within a stroke, but not drifting
        // touch noise over several seconds. One mechanical detent is enough.
        charge = charge * exp(-gap / 0.14) + distance
        guard charge >= (precise ? 4.0 : 0.5) else { return false }
        consumed = true
        perform(at: now)
        return true
    }

    /// Play a trick without posting a scroll event or changing gesture state.
    mutating func perform(at now: Double) {
        settle(at: now)
        if current == nil {
            current = Turn(start: now)
        } else {
            queued = true
        }
    }

    mutating func waitForWake(at now: Double) {
        guard let turn = current, !turn.landing else { return }
        current = Turn(start: now)
    }

    private mutating func settle(at now: Double) {
        while let turn = current, now >= turn.start + turn.duration {
            // Preserve sub-frame overshoot across the boundary at any refresh rate.
            current = queued ? Turn(start: turn.start + turn.duration) : nil
            queued = false
        }
    }

    /// A press takes control immediately. Let the body reach the nearest
    /// upright pose during paw extension rather than snapping out of midair.
    mutating func interrupt(at now: Double) {
        queued = false
        settle(at: now)
        guard let turn = current, !turn.landing else { return }
        let phase = turn.progress(now)
        let end = phase < 0.5 ? 0.0 : 1.0
        let duration = min(0.125, abs(end - phase) * turn.duration)
        current = duration > 0.001
            ? Turn(start: now, duration: duration, from: phase, to: end, landing: true)
            : nil
    }

    mutating func sample(at now: Double) -> Sample {
        settle(at: now)
        guard let turn = current else { return Sample() }
        func smooth(_ value: Double) -> CGFloat {
            let x = min(1, max(0, value))
            return CGFloat(x*x*(3 - 2*x))
        }
        let t = turn.progress(now)
        let phase = turn.phase(at: t)
        let tuck = turn.landing
            ? smooth(min(turn.from, 1-turn.from)/0.20) * (1-smooth((t-0.23)/0.77))
            : smooth(min(phase, 1 - phase) / 0.20)
        let turnFreedom = turn.landing ? smooth(t) : smooth((phase - 0.76) / 0.24)
        return Sample(phase: CGFloat(phase), tuck: tuck, turnFreedom: turnFreedom)
    }
}

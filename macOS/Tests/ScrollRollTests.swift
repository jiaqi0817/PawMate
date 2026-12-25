// swiftc -swift-version 5 Sources/ScrollRoll.swift Tests/ScrollRollTests.swift -o /tmp/checkRoll && /tmp/checkRoll
import AppKit

@main
struct ScrollRollTests {
    static func main() {
        var trick = ScrollRoll()
        trick.perform(at: 1)
        precondition(abs(trick.sample(at: 1.45).phase - 0.5) < 0.00001)
        precondition(trick.sample(at: 1.91).phase == 0 && !trick.isActive)
        precondition(trick.scroll(at: 1.92, distance: 1, precise: false))
        precondition(trick.isActive)
        var stroke = ScrollRoll()
        for frame in 0..<180 {
            let t = Double(frame) / 120
            precondition(!stroke.scroll(at: t, distance: 0.1, precise: true, phase: .changed))
            precondition(!stroke.isActive)
        }
        precondition(!stroke.scroll(at: 1.5, distance: 0, precise: true, phase: .ended))
        precondition(!stroke.scroll(at: 2, distance: 1, precise: true, phase: .began))
        precondition(stroke.scroll(at: 2.01, distance: 3.5, precise: true, phase: .changed))
        for gap in [0.04, 0.26, 0.75, 1.1, 1.34] {
            let now = 2.01 + gap
            precondition(stroke.scroll(at: now, distance: 9, precise: true, phase: .changed))
            let frame = stroke.sample(at: now)
            precondition(abs(frame.phase - (gap < 0.90 ? gap/0.90 : 0)) < 1e-8)
        }
        precondition(!stroke.scroll(at: 3.4, distance: 0, precise: true, phase: .ended))
        for i in 0...120 {
            precondition(!stroke.scroll(at: 3.41 + Double(i)/120, distance: 15, precise: true, momentum: .changed))
            precondition(!stroke.isActive)
        }

        // Continuous wheel ticks should play one turn, even with a brief gap.
        var wheel = ScrollRoll()
        for n in 0...100 {
            let t = Double(n)*0.05
            if !(3...6).contains(n) { precondition(wheel.scroll(at: t, distance: 1, precise: false)) }
            let frame = wheel.sample(at: t)
            precondition(abs(frame.phase - (t < 0.90 ? t/0.90 : 0)) < 1e-8)
            if t >= 0.9 { precondition(frame.tuck == 0 && !wheel.isActive) }
        }
        precondition(wheel.scroll(at: 5.50, distance: 1, precise: false))
        precondition(abs(wheel.sample(at: 5.95).phase - 0.5) < 1e-8)

        // Three distinct strokes before landing queue only one more rotation.
        for hz in [30, 60, 90, 120, 144] {
            var roll = ScrollRoll()
            var previous = ScrollRoll.Sample()
            for f in 0...(hz*3) {
                let t = Double(f) / Double(hz)
                if f == 0 || f == hz/3 || f == hz*2/3 {
                    precondition(roll.scroll(at: t, distance: 10, precise: true, phase: .began))
                } else if f == 1 || f == hz/3+1 || f == hz*2/3+1 {
                    precondition(!roll.scroll(at: t, distance: 0, precise: true, phase: .ended))
                }
                let frame = roll.sample(at: t)
                let expected = t < 0.90 ? t/0.90 : (t < 1.80 ? (t-0.90)/0.90 : 0)
                precondition(abs(frame.phase - expected) < 1e-8)
                precondition((0...1).contains(frame.tuck))
                precondition(abs(frame.tuck - previous.tuck) < 8.4/CGFloat(hz))
                if expected > 0.20 && expected < 0.80 { precondition(frame.tuck == 1) }
                if expected > 0 && expected < 0.76 { precondition(frame.turnFreedom == 0) }
                if t >= 1.80 { precondition(!roll.isActive && frame.tuck == 0 && frame.turnFreedom == 1) }
                previous = frame
            }
        }

        // A press at any point starts from the visible pose, flushes queued
        // turns, and plants the paws by the end of the first tap.
        func bank(_ phase: CGFloat) -> CGFloat {
            let u = min(1,max(0,(phase-0.08)/0.83))
            let f = 2 * CGFloat.pi * u*u*(3-2*u)
            return f + 0.49*sin(f)
        }
        var peakDegrees:CGFloat = 0
        for i in 1...89 {
            var roll = ScrollRoll()
            let now = Double(i) / 100
            precondition(roll.scroll(at: 0, distance: 1, precise: false))
            if now > 0.45 { precondition(roll.scroll(at: 0.44, distance: 1, precise: false)) }
            let a = roll.sample(at: now)
            roll.interrupt(at: now)
            let b = roll.sample(at: now)
            precondition(a.phase == b.phase && a.tuck == b.tuck)
            precondition(!roll.scroll(at: now+0.01, distance: 18, precise: true, phase: .began, blocked: true))
            var previous = b
            for frame in 1...7 {
                let state = roll.sample(at: now + Double(frame)/60)
                if roll.isActive {
                    for offset: CGFloat in [-0.030,0,0.018] {
                        let delta = abs(bank(state.phase+offset)-bank(previous.phase+offset))
                        peakDegrees = max(peakDegrees, delta*180 / .pi)
                    }
                    precondition(abs(state.tuck-previous.tuck)<0.4)
                }
                previous = state
            }
            let end = roll.sample(at: now+0.13)
            precondition(!roll.isActive && end.phase == 0 && end.tuck == 0)
        }
        precondition(peakDegrees < 32)
        print("Peak interrupted bank per 60Hz frame",peakDegrees)
        print("ScrollRoll passed: noise, momentum, pause, sustained wheel, queue, orientation, tuck, 30–144 Hz, 89 interrupts")
    }
}

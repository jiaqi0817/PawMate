#!/bin/zsh
# Simulate event callbacks and display samples without opening a window or using real input.
set -eu
cd "${0:A:h:h}"
python3 - <<'PY'
from pathlib import Path
import subprocess
src = Path("Sources")
work = Path(".build/pounce-trace")
work.mkdir(parents=True,exist_ok=True)
main = (src/"main.swift").read_text()
tiger = (src/"Tiger.swift").read_text()

def span(text, start, end):
    i = text.index(start)
    return text[i:text.index(end, i + len(start))]

unit = '''import AppKit
import QuartzCore
struct VirtualScreen {
    static let main: VirtualScreen? = VirtualScreen()
    static let screens = [VirtualScreen()]
    let frame = CGRect(x: 0, y: 0, width: 1920, height: 1080)
    let backingScaleFactor: CGFloat = 2
}
final class TigerPanel {
    var alphaValue: CGFloat = 1
    var level = NSWindow.Level.statusBar
    var frame = CGRect.zero
    func setFrame(_ rect: CGRect, display: Bool) { frame = rect }
}
final class CompanionView {
    var pose: TigerPose?
    var needsDisplay = false
}
final class TigerControls {
    let size: CGFloat = 105
    var sound = false
    var played = [String]()
    var paused = false
    func play(_ name: String) { played.append(name) }
}
struct Input {
    let type: NSEvent.EventType
    let buttonNumber: Int
    let clickCount: Int
    let time: Double
    var timestamp: Double { time }
    let point: CGPoint
    let scrollingDeltaX: CGFloat = 0, scrollingDeltaY: CGFloat = 2
    let hasPreciseScrollingDeltas = false
    let phase = NSEvent.Phase(), momentumPhase = NSEvent.Phase()
}
'''
unit += span(tiger, "struct PawContact", "private typealias Pt")
unit += span(main, "private struct TypingGuard", "private final class TigerPanel")
unit += "private final class Trace {\n"
unit += span(main, "    private var controls:", "    func applicationDidFinishLaunching")
unit += '''
    var scenario = ""
    let hz: Int
    let dt: Double
    var point = CGPoint(x:960,y:540)
    init(_ rate: Int) {
        hz = rate
        dt = 1/Double(rate)
        controls = TigerControls()
        panel = TigerPanel()
'''
setup = span(main, "        lastTick = CACurrentMediaTime()", "        let mask:")
unit += setup.replace("CACurrentMediaTime()", "20").replace("NSEvent.mouseLocation", "point")
unit += """    }
    private func tick() { fatalError("Unexpected timer") }
"""
preview = span(main, "    private func playOnePounce(", "    private var previewPeak:")
unit += preview.replace("NSEvent.mouseLocation", "point").replace("CACurrentMediaTime()", "lastTick")
unit += span(main,"    private func beginNap(","    private func handle(")
handler = span(main,"    private func handle(","    private func exercise(")
unit += handler.replace("event: NSEvent", "event: Input").replace("CACurrentMediaTime()", "event.time").replace("NSEvent.mouseLocation", "event.point")
sampling = span(main,"    private func sample(", '\n}\n\nif CommandLine.arguments.contains("--proof")')
unit += sampling.replace("RunLoop.main.add(clock, forMode:.common)", "")
unit += r'''
    func check(_ value:Bool, _ reason:String = "Failed", line:Int = #line) {
        guard value else {
            print("Pounce trace \(scenario) line \(line), \(hz) Hz, dog=\(isDog): \(reason)")
            exit(1)
        }
    }

    @discardableResult func step(_ buttons:Int = 0, idle:Double = 90) -> TigerPose {
        sample(now:lastTick+dt, mouse:point, buttons:buttons, idle:idle, previewIcon:64)
        let p = portrait.pose!
        check((0...1).contains(p.pounce) && (0...1).contains(p.pounceWeight))
        check((0...1).contains(p.hit), "Invalid paw extension")
        check(panel.frame.midX.isFinite && panel.frame.midY.isFinite && p.angle.isFinite)
        return p
    }

    func send(_ kind:NSEvent.EventType, _ count:Int = 1, at fraction:Double = 0.1) {
        let key: Int
        switch kind {
        case .leftMouseDown, .leftMouseUp, .leftMouseDragged: key = 0
        case .rightMouseDown, .rightMouseUp: key = 1
        default: key = 2
        }
        handle(Input(type:kind, buttonNumber:key, clickCount:count,
                     time:lastTick + fraction*dt, point:point))
    }
    func active(_ p:TigerPose) -> Bool {
        p.pounce > 0 && p.pounce < 1 && p.pounceWeight > 0
    }
    func noStrike(_ p:TigerPose, line:Int = #line) {
        check(!active(p), "Unexpected double-paw strike", line:line)
    }
    func quiet(_ frames:Int) {
        for _ in 0..<frames { noStrike(step()) }
    }
    func atRest() {
        check(portrait.pose!.hit == 0 && !active(portrait.pose!), "Gesture did not settle")
    }

    func firstTap() {
        send(.leftMouseDown)
        let first = step(1)
        check(first.hit > 0 && first.paw == 0 && controls.played.isEmpty,
              "The first display sample should show a silent reach")
        noStrike(first)
        send(.leftMouseUp)
        let released = step()
        noStrike(released)
        check(released.hit >= first.hit, "The first release interrupted the reach")
    }

    func rapidPair() {
        send(.leftMouseDown,1,at:0.10)
        send(.leftMouseUp,1,at:0.30)
        send(.leftMouseDown,2,at:0.55)
        send(.leftMouseUp,2,at:0.75)
    }

    // Earlier contact is audible once. Otherwise only the pounce landing sounds.
    // The initial paw should blend out as the second paw takes over.
    func checkCycle(release:Double, earlier:[String] = []) {
        var previous: CGFloat = 0
        let initialReach = portrait.pose!.hit
        var remaining = initialReach
        var frames = 0
        var contacts = 0
        var lastTime = 0.0
        check(controls.played == earlier, "Double click sounded before impact")
        for _ in 0..<(2*hz) {
            let before = controls.played.count
            let p = step()
            let age = lastTick - release
            check(p.hit <= remaining + 0.001, "Single paw returned during double-paw strike")
            // Once both paws lift, hit is only the residual single-paw blend.
            // Up to that point the lead paw must not snap back to neutral.
            if age < 0.050 { check(p.hit >= 0.95*initialReach, "Lost the lead paw before the lift") }
            remaining = p.hit
            check(!p.dragging && !fileDrag.active && (p.assist ?? 0) == 0)
            if controls.played.count != before {
                check(abs(age - 0.32*0.52) <= dt + 0.001, "Paw sound did not follow impact")
            }
            if active(p) {
                check(p.pounce > previous, "A single double click restarted the strike")
                check(abs(Double(p.pounce)*0.52 - age) <= dt + 0.001, "Timing changed")
                if previous < 0.32 && p.pounce >= 0.32 {
                    check(p.paw == 2 && p.pounceWeight > 0.95 && p.hit == 0)
                    contacts += 1
                }
                previous = p.pounce
                lastTime = age
                frames += 1
            }
        }
        check(contacts == 1, "Expected one double-paw landing")
        check(abs(Double(frames)*dt - 0.52) <= 1.5*dt, "Strike did not last 0.52 seconds")
        check(abs(lastTime - 0.52) <= dt + 0.001)
        check(controls.played == (controls.sound ? ["paw"] : []), "Expected one sound across both clicks")
        check(remaining == 0, "Single paw remained extended after double click")
        atRest()
    }

    enum Order: CaseIterable {
        case eventFirst, sampledDown, sampledUp, bothSampled, firstSampled
        case firstBetweenFrames, secondBetweenFrames, bothBetweenFrames, hold, drag
    }

    func rapidDouble() {
        controls.sound = true
        step()
        rapidPair()
        checkCycle(release:lastTick + 0.75*dt)
    }

    // Gap is the time from first down to second down. Only native clickCount
    // decides whether to pounce. Sampling may lead either native edge.
    func doubleClick(_ order:Order, gap:Double) {
        controls.sound = true
        step()
        if order == .firstSampled { noStrike(step(1)) }
        let press = lastTick + 0.1*dt
        send(.leftMouseDown)
        let released = order == .firstBetweenFrames || order == .bothBetweenFrames
        if released { send(.leftMouseUp,1,at:0.4) }
        let first = step(released ? 0 : 1)
        noStrike(first)
        check(first.hit > 0 && first.paw == 0 && controls.played.isEmpty, "First down showed no immediate reach")
        if !released { send(.leftMouseUp) }
        let second = press + gap
        while lastTick + dt < second - 1e-8 {
            let before = controls.played.count
            let p = step()
            noStrike(p)
            if controls.played.count != before {
                check(p.hit >= 0.88 && lastTick - press > 0.078, "Premature contact sound")
            }
        }
        let earlier = controls.played
        check(earlier.isEmpty || earlier == ["paw"])
        if gap <= 0.085 { check(earlier.isEmpty, "Fast double click sounded too early") }
        if gap >= 0.14 { check(earlier == ["paw"], "A completed first contact should already have sounded") }
        let extent = portrait.pose!.hit
        var previous = extent
        func heldSecond() {
            let p = step(1)
            noStrike(p)
            check(controls.played == earlier, "Second press triggered a single-paw sound")
            check(p.hit + 0.001 >= previous, "Paw pulled back during second press: \(previous) -> \(p.hit)")
            if extent == 0 { check(p.hit == 0, "Second press replayed a finished single tap") }
            previous = p.hit
        }
        if order == .sampledDown || order == .bothSampled {
            heldSecond()
            send(.leftMouseDown,2)
        } else {
            send(.leftMouseDown,2,at:(second-lastTick)/dt)
        }
        if order == .secondBetweenFrames || order == .bothBetweenFrames {
            let delay = (second - lastTick + dt)/2
            send(.leftMouseUp,2,at:delay/dt)
            checkCycle(release:lastTick + delay,earlier:earlier)
            return
        }
        for _ in 0..<(order == .hold ? hz : 3) { heldSecond() }
        if order == .drag {
            for _ in 0..<(hz/4) {
                point.x += 5
                let p = step(1)
                noStrike(p)
                check(fileDrag.active && p.dragging && p.paw == 0)
            }
            send(.leftMouseUp,2)
            quiet(hz)
            check(controls.played == earlier && !fileDrag.active)
            atRest()
            return
        }
        if order == .sampledUp || order == .bothSampled {
            let p = step()
            noStrike(p)
            check(previous - p.hit < 0.5, "Paw jumped back before the native release")
        }
        send(.leftMouseUp,2)
        checkCycle(release:lastTick + 0.1*dt,earlier:earlier)
    }

    func ordinaryTaps(_ button:Int, second:Int) {
        let down: [NSEvent.EventType] = [.leftMouseDown,.rightMouseDown,.otherMouseDown]
        let up: [NSEvent.EventType] = [.leftMouseUp,.rightMouseUp,.otherMouseUp]
        controls.sound = true
        var hits: [CGFloat] = []
        for count in [1,second] {
            let before = controls.played.count
            send(down[button],count)
            let pressed = step(1 << button)
            noStrike(pressed)
            if button == 2 { atRest() }
            if button == 1 {
                check(pressed.hit > 0 && controls.played.count == before+1 && controls.played.last == "mew", "Right click was delayed")
            }
            send(up[button],count)
            var peak: CGFloat = 0
            for _ in 0..<(hz/6) {
                let p = step()
                noStrike(p)
                if button == 2 { atRest() }
                check(!p.dragging && !fileDrag.active)
                if button != 2 { check(p.paw == button) }
                peak = max(peak,p.hit)
            }
            hits.append(peak)
        }
        quiet(hz)
        if button == 1 { check(hits.min()! > 0.90 && portrait.pose!.hit == 0) }
        if button == 0 {
            check(hits.min()! > 0.95, "Separate primary clicks did not both reach")
            check(controls.played == ["paw","paw"], "Two distinct clicks produced \(controls.played.count) sounds")
        }
        if button == 2 { check(controls.played.isEmpty) }
    }

    func single(hold:Double, sampleFirst:Bool = false, travel:CGFloat = 0) {
        controls.sound = true
        quiet(hz)
        atRest()
        if sampleFirst { noStrike(step(1)) }
        let press = lastTick + 0.1*dt
        let release = press + hold
        send(.leftMouseDown)
        var held = true, moved = false
        var first:Double?, full:Double?, sound:Double?
        var previous:CGFloat = 0
        for _ in 0..<(3*hz) {
            if held && release <= lastTick + dt + 1e-9 {
                send(.leftMouseUp,at:(release-lastTick)/dt)
                held = false
            } else if !held && !moved {
                moved = true
                point.x += travel
            }
            let before = controls.played.count
            let p = step(held ? 1 : 0)
            noStrike(p)
            let age = lastTick - press
            check(!p.dragging && !fileDrag.active && p.paw == 0)
            if p.hit > 0 && first == nil { first = age }
            if controls.played.count != before {
                check(p.hit >= 0.88, "A click sounded before the paw touched down")
                sound = age
            }
            if full == nil {
                check(p.hit + 0.001 >= previous, "Single tap retracted before landing")
                if p.hit >= 0.999 { full = age }
            } else if held {
                check(p.hit >= 0.995, "Held paw did not stay extended")
            } else {
                check(p.hit <= previous + 0.001, "Release restarted the single tap")
            }
            previous = p.hit
        }
        guard let first, let full, let sound else {
            check(false, "Missing reach, full contact or sound")
            return
        }
        check(first <= dt + 0.001, "First reach took \(first)s after down")
        check(abs(full - 0.115) <= 0.010 + dt, "Full extension took \(full)s")
        check(abs(sound - 0.100) <= 0.014 + dt, "Contact sound at \(sound)s")
        check(controls.played == ["paw"], "One single click must sound once")
        atRest()
        if !isDog, !sampleFirst, hold == 0.002, travel == 0 {
            print(String(format:"Single %d Hz · after down: first reach %.1fms, full reach %.1fms, sound %.1fms",
                         hz, first*1000, full*1000, sound*1000))
        }
    }

    enum Cancel:CaseIterable { case travel, typing, drag, directDrag }
    func cancel(_ reason:Cancel) {
        controls.sound = true
        step()
        if reason != .directDrag { firstTap() }
        switch reason {
        case .travel:
            point.x += 8
            step()
            point.x -= 8
        case .typing:
            step(idle:0.001)
            check(panel.alphaValue == 0)
            point.x += 9
            step()
            check(panel.alphaValue > 0)
        case .drag, .directDrag:
            send(.leftMouseDown)
            step(1)
            for _ in 0..<hz {
                point.x += 5
                let p = step(1)
                check(fileDrag.active && p.dragging && (p.assist ?? 0) > 0)
                noStrike(p)
            }
            send(.leftMouseUp)
            step()
            check(!fileDrag.active && !portrait.pose!.dragging)
        }
        quiet(2*hz)
        if reason == .travel {
            check(controls.played.count <= 1, "Motion after release replayed the click")
        } else {
            check(controls.played.isEmpty, "Interrupted click still sounded")
        }
        atRest()
    }

    func pollingOnly() {
        for _ in 0..<3 {
            noStrike(step(1))
            quiet(hz/8)
        }
        for _ in 0..<hz {
            point.x += dt*220
            noStrike(step(4))
            check(!fileDrag.active && panel.level == .statusBar)
        }
        quiet(hz)
    }

    func releaseChanged(_ sampled:Bool) {
        step()
        firstTap()
        send(.leftMouseDown,2)
        noStrike(step(1))
        if sampled { noStrike(step()) }
        send(.leftMouseUp,1)
        quiet(hz)
        atRest()
    }

    func missingRelease() {
        step()
        firstTap()
        send(.leftMouseDown,2)
        noStrike(step(1))
        // No matching up callback. A later single click must not inherit the pair.
        quiet(hz)
        firstTap()
        quiet(hz)
    }

    func releaseWithoutDown() {
        controls.sound = true
        step()
        firstTap()
        noStrike(step(1))
        send(.leftMouseUp,2)
        checkCycle(release:lastTick+0.1*dt)
    }

    func twoPairs() {
        controls.sound = true
        step()
        var landings = 0
        var previous: CGFloat = 0
        for i in 0..<(2*hz) {
            if i == 0 || i == hz/3 { rapidPair() }
            let p = step()
            if active(p) && p.pounce >= 0.32 && previous < 0.32 { landings += 1 }
            previous = p.pounce
        }
        check(controls.played == ["paw","paw"], "Each pair should sound once")
        check(landings == 2, "Two recognized pairs should produce two landings")
    }

    func triple(_ delay:Double) {
        controls.sound = true
        step()
        rapidPair()
        let release = lastTick + 0.75*dt
        let wait = Int(delay/dt)
        for _ in 0..<wait { step() }
        check(controls.played == (lastTick - release >= 0.32*0.52 ? ["paw"] : []))
        send(.leftMouseDown,3)
        step(1)
        send(.leftMouseUp,3)
        // A third click may either interrupt or finish the existing strike.
        var previous = portrait.pose!.pounce
        var ended = false
        for _ in 0..<(2*hz) {
            let p = step()
            check(p.hit == 0, "Third press started a single tap")
            if active(p) {
                check(!ended && p.pounce >= previous, "Third click caused a new strike")
                previous = p.pounce
            } else { ended = true }
        }
        check(ended && controls.played == ["paw"])
    }

    enum Drag: CaseIterable { case regular, lateDown, earlyRelease, betweenFrames, roundTrip, interrupt }
    func drag(_ kind:Drag) {
        step()
        firstTap()
        if kind == .lateDown { noStrike(step(1)) }
        send(.leftMouseDown,2)
        if kind == .betweenFrames || kind == .roundTrip {
            point.x += 27
            if kind == .roundTrip {
                send(.leftMouseDragged,2,at:0.5)
                point.x -= 27
            }
            send(.leftMouseUp,2,at:0.9)
            quiet(hz)
            return
        }
        noStrike(step(1))
        let interruption = kind == .interrupt
        if interruption {
            send(.leftMouseUp,2)
            for _ in 0..<(hz/10) { step() }
            check(active(portrait.pose!))
            send(.leftMouseDown)
            step(1)
        }
        let origin = point
        for i in 0..<hz {
            point.x += i < hz/2 ? 5 : -5
            let p = step(1)
            check(fileDrag.active && p.dragging && p.paw == 0)
            if !interruption || i > hz/8 { noStrike(p) }
        }
        // End near the press origin to catch recognition based only on final distance.
        point = origin
        if kind == .earlyRelease { noStrike(step()) }
        send(.leftMouseUp,interruption ? 1 : 2)
        noStrike(step())
        check(!fileDrag.active && !portrait.pose!.dragging)
        quiet(hz)
    }

    func typing() {
        controls.sound = true
        step()
        rapidPair()
        for _ in 0..<hz/8 { step() }
        check(active(portrait.pose!))
        step(idle:0.001)
        check(panel.alphaValue == 0)
        point.x += 9
        quiet(hz)
        check(panel.alphaValue > 0 && portrait.pose!.hit == 0)
        step(idle:0.001)
        check(panel.alphaValue == 0)
        rapidPair()
        checkCycle(release:lastTick + 0.75*dt)
        check(panel.alphaValue > 0.99)
    }

    func interrupt(_ nap:Bool) {
        controls.sound = true
        step()
        if nap {
            quiet(7*hz)
            check(portrait.pose!.sleep == 1)
        } else {
            send(.scrollWheel)
            quiet(hz/3)
            check(portrait.pose!.roll > 0.2)
        }
        rapidPair()
        var contacted = false
        for i in 0..<hz {
            let p = step()
            if (0.31...0.53).contains(p.pounce) && p.pounceWeight > 0.7 { contacted = true }
            if i >= hz/4 { check(p.sleep == 0 && (p.tuck ?? 0) == 0) }
        }
        check(controls.played == ["paw"], "Wake-up double click must sound once")
        check(contacted, "A double click while waking or rolling was ignored")
    }

    func scrolling() {
        controls.sound = true
        step()
        firstTap()
        send(.scrollWheel)
        quiet(hz)
        check(controls.played.count <= 1, "Scroll replayed a single tap")
        send(.scrollWheel)
        quiet(hz/3)
        check(portrait.pose!.roll > 0.2, "Scroll remained blocked")
        quiet(hz)
        atRest()
    }

    func preview() {
        step()
        controls.paused = true
        playOnePounce()
        quiet(hz)
        controls.paused = false
        playOnePounce()
        checkCycle(release:lastTick)
    }

    func burst() {
        step()
        playOnePounce()
        var previous: CGFloat = 0, impacts = 0
        for i in 0..<(2*hz) {
            if i == hz/10 || i == hz/5 { playOnePounce() }
            let p = step()
            if p.pounce >= 0.32 && previous < 0.32 { impacts += 1 }
            previous = p.pounce
        }
        check(impacts == 2, "More than one queued strike")
    }
}

for hz in [60,90,120] {
    var checks = 0
    for dog in [false,true] {
      isDog=dog
        func test(_ name:String, _ body:(Trace)->Void) {
            let t = Trace(hz)
            t.scenario = name
            body(t)
            checks += 1
        }
        for hold in [0.002,0.015,0.038,0.070,0.090,0.104,0.115,0.135,0.215,0.45,1.125] {
            test("single \(hold)s") { $0.single(hold:hold) }
            test("sample first \(hold)s") { $0.single(hold:hold,sampleFirst:true) }
        }
        test("release near threshold") { $0.single(hold:0.04,travel:7) }
        test("both clicks between samples") { $0.rapidDouble() }
        for gap in [0.032,0.047,0.060,0.075,0.085,0.093,0.097,0.100,0.105,0.115,0.140,0.165,
                    0.180,0.200,0.219,0.240,0.250,0.320,0.420,0.500,0.700] {
            for order in Trace.Order.allCases {
                test("double click \(gap)s, \(order)") { $0.doubleClick(order,gap:gap) }
            }
        }
        for cancellation in Trace.Cancel.allCases {
            test("cancel \(cancellation)") { $0.cancel(cancellation) }
        }
        test("separate left clicks") { $0.ordinaryTaps(0,second:1) }
        test("separate right clicks") { $0.ordinaryTaps(1,second:1) }
        test("right double click") { $0.ordinaryTaps(1,second:2) }
        test("middle click") { $0.ordinaryTaps(2,second:2) }
        test("button polling") { $0.pollingOnly() }
        test("release count changed") { $0.releaseChanged(false) }
        test("release count changed after sample") { $0.releaseChanged(true) }
        test("missing release") { $0.missingRelease() }
        test("sampled down and monitored up") { $0.releaseWithoutDown() }
        for delay in [0.065,0.180,0.250,0.5,0.750] {
            test("third click \(delay)s") { $0.triple(delay) }
        }
        test("two pairs") { $0.twoPairs() }
        for kind in Trace.Drag.allCases {
            test("drag \(kind)") { $0.drag(kind) }
        }
        test("scroll") { $0.scrolling() }
        test("typing") { $0.typing() }
        test("sleep") { $0.interrupt(true) }
        test("roll") { $0.interrupt(false) }
        test("menu") { $0.preview() }
        test("menu burst") { $0.burst() }
    }
    print("PASS \(hz) Hz · \(checks) cat/dog cases · immediate tap, native double click, seamless hand-off, one sound, ordering, drag, hold, triple, typing, sleep, roll, menu")
}
'''
unit = unit.replace("NSScreen","VirtualScreen")
# The simulated icon path is exercised above. No path is allowed to query Finder or list windows.
drag = (src/"FileDrag.swift").read_text()
unit += span(drag,"struct FileDrag {","    mutating func update(")
unit += '''    mutating func update(dragging: Bool, mouse: CGPoint, now: Double) {
        precondition(!dragging)
        end()
    }
}
'''
assert not any(x in unit for x in ("NSApplication", "NSEvent.mouseLocation", "NSEvent.doubleClickInterval", "UserDefaults", "CGEvent", "RunLoop.main", "NSWorkspace"))
path = work/"main.swift"
path.write_text(unit)
exe = work/"simulate"
# Only link the real motion dependencies. FileDrag already has the safe
# simulation stub above, while the gallery and selection code belong to the UI.
deps = [str(src/name) for name in ("ScrollRoll.swift", "Steering.swift", "Stride.swift")]
subprocess.run(["swiftc", "-swift-version", "5", *deps, str(path), "-o", str(exe)], check=True)
subprocess.run([str(exe)],check=True)
PY

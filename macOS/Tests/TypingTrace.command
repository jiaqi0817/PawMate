#!/bin/zsh
# Exercise the real typing, press and follow logic with an inert panel.
set -eu
cd "${0:A:h:h}"
python3 - <<'PY'
import subprocess
from pathlib import Path
src = Path("Sources")
work = Path(".build/review/typing")
work.mkdir(parents=True, exist_ok=True)
main = (src/"main.swift").read_text()
tiger = (src/"Tiger.swift").read_text()

def span(text, a, b):
    first = text.index(a)
    return text[first:text.index(b, first + len(a))]

code = '''import AppKit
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
    let sound = false
    var paused = false
    func play(_ name: String) { fatalError("Unexpected sound") }
}
'''
code += span(tiger, "struct PawContact", "private typealias Pt")
code += span(main, "private struct TypingGuard", "private final class TigerPanel")
code += "private final class Trace {\n"
code += span(main, "    private var controls:", "    func applicationDidFinishLaunching")
code += '''    init() {
        controls = TigerControls()
        panel = TigerPanel()
'''
setup = span(main, "        lastTick = CACurrentMediaTime()", "        let mask:")
code += setup.replace("CACurrentMediaTime()", "20").replace("NSEvent.mouseLocation", "CGPoint(x:960,y:540)")
code += "    }\n    private func tick() { fatalError(\"Timer fired\") }\n"
code += span(main, "    private func beginNap(", "    private func handle(")
advance = span(main, "    private func sample(", '\n}\n\nif CommandLine.arguments.contains("--proof")')
code += advance.replace("RunLoop.main.add(clock, forMode:.common)", "")
code += '''
    func slowMotionAndNaps(_ hz: Int, _ side: CGFloat) {
        let dt = 1.0 / Double(hz)
        var point = CGPoint(x:960,y:540)
        func step() { sample(now:lastTick+dt,mouse:point,buttons:0,idle:90,previewIcon:64) }
        var repeats = 0
        var lastX: CGFloat = 0
        for i in 0..<(hz*8) {
            point.x += side * dt * 10
            let old = panel.frame.midX
            step()
            let p = portrait.pose!
            precondition(p.sleep == 0)
            if i > hz {
                let px = panel.frame.midX+p.offsetX*controls.size/100
                let py = panel.frame.midY-p.offsetY*controls.size/100
                precondition(abs(px-center.x)<1e-6 && abs(py-center.y)<1e-6)
                precondition(side*(px-lastX)>0 && abs(px-lastX)<0.39)
                if panel.frame.midX == old { repeats += 1 }
            }
            lastX = center.x
        }
        precondition(repeats > hz)
        for _ in 0..<(hz*5) {step()}
        precondition(filteredSleep == 0)
        controls.paused=true
        beginNap(at:lastTick)
        step()
        precondition(filteredSleep == 0)
        controls.paused=false
        beginNap(at:lastTick)
        var prev: CGFloat = 0
        for _ in 0..<(hz*2) {
            step()
            let p=portrait.pose!
            precondition(p.sleep>=prev && p.sleep-prev<CGFloat(dt)*2.05)
            prev=p.sleep
        }
        precondition(filteredSleep==1 && (portrait.pose?.sleepTime ?? 0)>1.9)
        point.x += side*0.5
        for _ in 0..<(hz/4) {step()}
        precondition(filteredSleep==0 && sleepAngle==nil && portrait.pose?.sleep==0)
        for _ in 0..<(hz*6) {step()}
        precondition(filteredSleep>0)
        point.x += 0.5
        for _ in 0..<hz {step()}
        precondition(filteredSleep==0 && sleepAngle==nil)
    }

    func transitions(_ hz: Int, _ side: CGFloat) {
        let dt=1.0/Double(hz)
        var mouse = CGPoint(x:960,y:540)
        func step(_ delta: Double, _ button:Int=0) {
            sample(now:lastTick+delta, mouse:mouse, buttons:button, idle:90, previewIcon:64)
        }
        for _ in 0..<hz { mouse.x += side*180*dt; step(dt) }
        for _ in 0..<(hz*7) { step(dt) }
        precondition(filteredSleep == 1)
        roll.perform(at:lastTick)
        lastActive=lastTick
        step(1/15)
        precondition(portrait.pose!.sleep==1 && portrait.pose!.roll==0)
        var peak: CGFloat=0
        var previous:CGFloat=1
        for _ in 0..<(hz*2) {
            step(dt)
            let p=portrait.pose!
            precondition(p.sleep*p.roll==0 && p.sleep*p.tuck! == 0)
            precondition(abs(p.sleep-previous) < CGFloat(dt)*8.5)
            previous=p.sleep
            peak=max(peak,p.roll)
        }
        precondition(peak>0.95 && !roll.isActive)
        step(dt,1)
        for _ in 1..<Int(0.17*Double(hz)) { step(dt) }
        // A tap pressed for only one display sample still extends immediately.
        precondition(portrait.pose!.hit > 0.85)
        step(dt,1)
        precondition(portrait.pose!.hit > 0.85)
        for _ in 0..<hz { step(dt,1) }
        precondition(portrait.pose!.hit>0.99)
        for _ in 0..<hz { step(dt) }
        precondition(portrait.pose!.hit == 0)
    }

    func releaseOnTurn(_ hz: Int, _ side: CGFloat) {
        let dt=1.0/Double(hz)
        var point=CGPoint(x:960,y:540)
        for i in 0..<(hz*2) {
            point.x += side * (i<hz ? 180 : -180)*dt
            sample(now:lastTick+dt,mouse:point,buttons:1,idle:90,previewIcon:64)
            let p=portrait.pose!
            if i>hz && p.hit < 0.28 {
                var worst:CGFloat=0
                let fixed=center
                for _ in 0..<hz {
                    sample(now:lastTick+dt,mouse:point,buttons:0,idle:90,previewIcon:64)
                    worst=max(worst,portrait.pose!.hit)
                }
                precondition(worst <= p.hit + 0.01)
                precondition(hypot(center.x-fixed.x,center.y-fixed.y) < 1)
                return
            }
        }
        fatalError("Missing turn")
    }

    func run(_ hz: Int, _ side: CGFloat) {
        let dt = 1.0 / Double(hz)
        let origin = CGPoint(x: 960, y: 540)
        var mouse = origin
        func step(_ elapsed: Double, button: Int = 0, idle: Double = 30) {
            sample(now: lastTick + elapsed, mouse: mouse, buttons: button, idle: idle, previewIcon: 64)
        }
        func checkHidden() {
            precondition(hiddenWhileTyping && panel.alphaValue == 0 && wakeClock != nil)
            precondition(parkOrigin == nil && !roll.isActive && sleepAngle == nil && filteredSleep == 0)
            precondition(held == nil && !dragging && !fileDrag.active && speed == 0)
        }
        for _ in 0..<hz { mouse.x += side * 220 * dt; step(dt) }
        for _ in 0..<hz { step(dt) }
        step(dt, button: 1)
        for _ in 0..<hz { step(dt) }
        precondition(parkOrigin != nil && side*cos(facing)>0.9)
        step(dt, idle: 0.001)
        checkHidden()
        let start = mouse
        mouse.x += 7
        step(1.5)
        checkHidden()
        mouse.x += 1
        step(1/30)
        precondition(!hiddenWhileTyping && wakeClock == nil)
        precondition(panel.alphaValue > 0 && panel.alphaValue < 0.2)
        let resumed = center
        precondition(abs(resumed.y - start.y - 0.22*controls.size) < 0.1)
        precondition(side*(mouse.x - center.x) > 0 && cos(facing)*side > 0.9)
        for _ in 0..<hz/2 {
            let alpha = panel.alphaValue
            step(dt)
            precondition(speed < 0.01 && abs(center.y-resumed.y)<0.1 && abs(center.x-resumed.x)<0.1)
            precondition(panel.alphaValue >= alpha)
        }
        precondition(panel.alphaValue > 0.99)

        // A key 12 ms after a quick click wins, even between display ticks.
        step(dt, button: 1)
        step(0.016, idle: 0.004)
        checkHidden()
        step(0.4)
        checkHidden()

        // A press detected on the first wake frame still produces a full tap.
        step(dt, button: 1)
        precondition(!hiddenWhileTyping && held == 0)
        var peak: CGFloat = 0
        step(dt)
        precondition(portrait.pose!.hit > 0)
        for _ in 0..<hz/3 { step(dt); peak = max(peak, portrait.pose?.hit ?? 0) }
        precondition(peak > 0.95)
        step(dt, idle: 0.001)
        checkHidden()

        // A short click may already have ended by the next 30 Hz wake tick.
        beginPress(1, at: mouse, now: lastTick + 0.002)
        step(1/30)
        precondition(!hiddenWhileTyping && paw == 1)
        for _ in 0..<hz { step(dt) }

        // A roll, a sleeping pose and file drag residue cannot survive typing.
        roll.perform(at: lastTick)
        step(0.1)
        precondition(roll.isActive)
        step(dt, idle: 0.001)
        checkHidden()
        mouse.x += 9
        step(1/30)
        for _ in 0..<(hz*7) { step(dt) }
        precondition(filteredSleep > 0.99)
        step(dt, idle: 0.001)
        checkHidden()
        mouse.x += 9
        step(1/30)
        precondition(portrait.pose?.sleep == 0 && portrait.pose?.roll == 0)
        step(dt, button: 1)
        for _ in 0..<hz/3 { mouse.x += side*6; step(dt, button: 1) }
        precondition(dragging && fileDrag.active)
        step(dt, idle: 0.001)
        checkHidden()
        mouse.x += 10
        step(1/30)
        precondition((portrait.pose?.assist ?? 1) == 0 && portrait.pose?.hit == 0 && speed == 0)
    }
}
for hz in [30,60,120,144] {
    for side in [CGFloat(1), CGFloat(-1)] {
        let trace = Trace()
        trace.run(hz,side)
        let sleeping=Trace()
        sleeping.slowMotionAndNaps(hz,side)
        let actions=Trace()
        actions.transitions(hz,side)
        let turn=Trace()
        turn.releaseOnTurn(hz,side)
    }
}
print("Subpixel slow travel, automatic nap, menu nap, pause, wake and interrupted nap passed")
print("Wake to roll, immediate single tap, hold and release in mid-turn passed")
print("Typing trace passed: event ordering, 7pt hold / 8pt wake, fade, no phantom stride, both headings, tap, roll, sleep and drag at 30/60/120/144 Hz")
'''
code = code.replace("NSScreen", "VirtualScreen")
assert all(token not in code for token in ("NSApplication", "NSEvent.", "UserDefaults", "CGEvent", "RunLoop.main"))
unit = work/"main.swift"
unit.write_text(code)
exe = work/"simulate"
deps = [str(src/name) for name in ("ScrollRoll.swift", "Stride.swift", "Steering.swift", "FileDrag.swift")]
subprocess.run(["swiftc", "-swift-version", "5", *deps, str(unit), "-o", str(exe)], check=True)
subprocess.run([str(exe)], check=True)
PY

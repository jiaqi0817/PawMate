import AppKit
import QuartzCore

// A typing session ends only with deliberate pointer movement. No key event,
// key code, typed string, or document is ever read by this app.
private struct TypingGuard {
    private var anchor: CGPoint?
    private var lastSample: Double?
    private var lastKey = -Double.infinity
    private var visibleSince: Double?

    mutating func hide(at point: CGPoint, now: Double, keyIdle: Double, clicked: Bool,
                       lastPress: Double = -.infinity) -> Bool {
        let previous = lastSample ?? (now - 0.18)
        lastSample = now
        let wasHidden = anchor != nil
        let keyTime = now - keyIdle
        if (0...1).contains(keyIdle), keyTime > previous - 0.002, keyTime > lastKey + 0.002 {
            lastKey = keyTime
            anchor = point
        }
        // A complete click can fall between two display samples. Compare its
        // time with the latest key so it cannot swallow subsequent typing.
        let newerPress = lastPress >= previous && lastPress <= now && lastPress >= lastKey
        if let origin = anchor, clicked || newerPress || hypot(point.x - origin.x, point.y - origin.y) > 7 {
            anchor = nil
            if wasHidden { visibleSince = now }
        }
        return anchor != nil
    }

    func opacity(at now: Double) -> CGFloat {
        guard let start = visibleSince else { return 1 }
        let t = CGFloat(min(1, max(0, (now - start) / 0.11)))
        // The first visible frame must restart the display link.
        return 0.06 + 0.94 * t*t*(3 - 2*t)
    }
}

private final class TigerPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

private final class CompanionView: NSView {
    private lazy var live = LivePetRenderer()
    private var showingLive = false
    var pose: TigerPose? {
        didSet {
            if let p = pose, let layer,
               live?.display(pose: p, in: layer, bounds: bounds, scale: window?.backingScaleFactor ?? 2) == true {
                if !showingLive { needsDisplay = true } // clear a previous Quartz fallback once
                showingLive = true
            } else {
                showingLive = false
                needsDisplay = true
            }
        }
    }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func draw(_ rect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        if !showingLive, let p = pose { drawTiger(ctx, in: bounds, pose: p) }
    }
}

/// Positions use AppKit's desktop coordinates. Orientation uses the flipped canvas.
private final class CompanionDelegate: NSObject, NSApplicationDelegate {
    private var controls: TigerControls!
    private let portrait = CompanionView()
    private var panel: TigerPanel!
    private var endClock: (() -> Void)?
    private var requestedRate: Float = 0
    private var lastDirectionPoint: CGPoint?
    private var velocity: CGPoint = .zero
    private var followVelocity: CGPoint = .zero
    private var contact = CGFloat.zero
    private var dragSide: CGFloat = 1
    private var dragMotion = DragMotion()
    private var pressMotion = PressMotion()
    private var tapMotion = TapMotion()
    private var pounce = PounceMotion()
    private var wakeMotion = WakeMotion()
    private var assistPaw = PawContact()
    private var fileDrag = FileDrag()
    private var parkOrigin: CGPoint?
    private var wakeClock: Timer?
    private var filteredSleep = CGFloat.zero
    private var sleepAngle:CGFloat?
    private var sleepSince: Double = 0
    private var monitors: [Any] = []
    private var lastMouse: CGPoint = .zero
    private var center: CGPoint = .zero
    private var mouseDownAt: CGPoint = .zero
    private var held: Int?
    private var waitingForClickCount = false
    private var doubleClickArmed = false
    private var primarySoundPlayed = false
    private var paw = 0
    private var dragging = false
    private var facing: CGFloat = 0
    private var aim: CGFloat = 0
    private var steering = Steering()
    private var strideClock = StrideClock()
    private var speed: CGFloat = 0
    private var tailYaw: CGFloat = 1
    private var privacy = TypingGuard()
    private var hiddenWhileTyping = false
    private var tailPace: CGFloat = 0
    private var lastTick = 0.0
    private var lastDraw = 0.0
    private var lastActive = 0.0
    private var lastTap = -10.0
    private var roll = ScrollRoll()
    private var rollOrigin: CGFloat?
    private let exercising = CommandLine.arguments.contains("--exercise")
    private var lastSound = -10.0
    private var pointerScreen: NSScreen?

    func applicationDidFinishLaunching(_ notification: Notification) {
        controls = TigerControls()
        panel = TigerPanel(contentRect: NSRect(x: 0, y: 0, width: controls.size, height: controls.size),
                           styleMask: [.borderless, .nonactivatingPanel],
                           backing: .buffered, defer: false)
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.animationBehavior = .none
        if !exercising { portrait.wantsLayer = true }
        panel.contentView = portrait
        controls.onPounce = { [weak self] in
            // Wait for the selection click and the closing menu to clear.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.46) { [weak self] in
                self?.playOnePounce()
            }
        }
        controls.onRoll = { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { self?.playOneRoll() }
        }
        controls.onNap = { [weak self] in
            // Let the menu close and its click settle before relaxing.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                self?.beginNap(at: CACurrentMediaTime())
            }
        }
        controls.onChange = { [weak self] in self?.syncControls() }
        NotificationCenter.default.addObserver(self, selector: #selector(layoutChanged),
                                                name: NSApplication.didChangeScreenParametersNotification,
                                                object: nil)
        if let i=CommandLine.arguments.firstIndex(of:"--exercise"), i+1<CommandLine.arguments.count {
            exercise(CommandLine.arguments[i+1])
            exit(0)
        }
        syncControls()
        if CommandLine.arguments.contains("--pounce-once") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.playOnePounce()
            }
        }
        if CommandLine.arguments.contains("--roll-once") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in
                self?.playOneRoll(report: true)
            }
        }
        if !CommandLine.arguments.contains("--quiet") && !UserDefaults.standard.bool(forKey: "TigerHasShownSetup") {
            controls.open()
            UserDefaults.standard.set(true, forKey: "TigerHasShownSetup")
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controls?.open()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) {
        stopFollowing()
        NotificationCenter.default.removeObserver(self)
    }

    private func playOnePounce() {
        guard !controls.paused, !hiddenWhileTyping, held == nil, !dragging else { return }
        startPounce(at: NSEvent.mouseLocation, now: CACurrentMediaTime())
    }

    private var previewPeak: CGFloat?
    private func playOneRoll(report: Bool = false) {
        let now = CACurrentMediaTime()
        guard !controls.paused, !hiddenWhileTyping, held == nil, !dragging,
              !pounce.isActive, now - lastTap >= 0.42 else { return }
        lastActive = now
        roll.perform(at: now)
        if report { previewPeak = 0 }
    }

    @objc private func layoutChanged() { pointerScreen = nil; lastDraw = 0 }

    private func stopFollowing() {
        wakeClock?.invalidate()
        wakeClock = nil
        endClock?()
        endClock = nil
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        panel?.orderOut(nil)
        panel?.level = .statusBar
        fileDrag = FileDrag()
        held = nil
        dragging = false
    }

    private func syncControls() {
        if controls.paused { stopFollowing(); return }
        lastDraw = 0
        if endClock != nil { tick(); return }
        privacy = TypingGuard()
        hiddenWhileTyping = false
        panel.alphaValue = 1
        lastTick = CACurrentMediaTime()
        lastActive = lastTick
        lastMouse = NSEvent.mouseLocation
        center = CGPoint(x: lastMouse.x - 0.54 * controls.size, y: lastMouse.y + 0.22 * controls.size)
        speed = 0
        steering=Steering()
        facing=0;aim=0;tailYaw=1
        strideClock=StrideClock()
        velocity = .zero
        followVelocity = .zero
        lastDirectionPoint = lastMouse
        dragMotion = DragMotion()
        pressMotion = PressMotion()
        tapMotion = TapMotion()
        pounce = PounceMotion()
        waitingForClickCount = false
        doubleClickArmed = false
        primarySoundPlayed = false
        wakeMotion = WakeMotion()
        lastTap = -10
        sleepAngle = nil
        rollOrigin = nil
        filteredSleep = 0
        assistPaw = PawContact()
        roll = ScrollRoll()
        parkOrigin = nil
        contact = 0
        requestedRate = 0
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseUp, .rightMouseDown, .rightMouseUp,
                                           .leftMouseDragged, .scrollWheel]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) { monitors.append(m) }
        tick()
        panel.orderFrontRegardless()
        if #available(macOS 14.0, *) {
            // NSView moves the clock to the correct display on a monitor change.
            let link = portrait.displayLink(target: self, selector: #selector(displayRefresh(_:)))
            chooseRate(link)
            link.add(to: .main, forMode: .common)
            endClock = { link.invalidate() }
        } else {
            let hz = min(120, max(60, pointerScreen?.maximumFramesPerSecond ?? 60))
            let clock = Timer(timeInterval: 1.0 / Double(hz), repeats: true) { [weak self] _ in self?.tick() }
            clock.tolerance = 0.001
            RunLoop.main.add(clock, forMode: .common)
            endClock = { clock.invalidate() }
        }
    }

    @available(macOS 14.0, *)
    @objc private func displayRefresh(_ link: CADisplayLink) {
        tick()
        if let peak = previewPeak {
            let progress = max(peak, portrait.pose?.roll ?? 0)
            if !roll.isActive || hiddenWhileTyping {
                FileHandle.standardError.write(Data("Roll preview peak=\(progress) active=\(roll.isActive)\n".utf8))
                previewPeak = nil
            } else {
                previewPeak = progress
            }
        }
        chooseRate(link)
    }

    @available(macOS 14.0, *)
    private func chooseRate(_ link: CADisplayLink) {
        let idle = lastTick - lastActive
        let maxHz = Float(max(30, pointerScreen?.maximumFramesPerSecond ?? 60))
        let transitioning = filteredSleep > 0 && filteredSleep < 1
        let resting = !pounce.isActive && idle > 0.85 && speed < 0.015 && !roll.isActive && !transitioning
        let hz = resting ? min(maxHz, filteredSleep == 1 ? 24 : 30) : min(maxHz, 120)
        guard hz != requestedRate else { return }
        requestedRate = hz
        link.preferredFrameRateRange = CAFrameRateRange(minimum: min(hz, resting ? 10 : 60),
                                                         maximum: hz, preferred: hz)
    }

    private func beginNap(at now: Double) {
        guard !controls.paused, !hiddenWhileTyping, held == nil, !dragging, !roll.isActive,
              !pounce.isActive, filteredSleep == 0, now - lastTap >= 0.42, now - lastActive >= 0.12 else { return }
        lastActive = now - 6
    }

    private func beginPress(_ button: Int, at mouse: CGPoint, now: Double, clicks: Int? = nil) {
        guard button == 0 || button == 1 else { return }
        // A display sample may see the button before the AppKit monitor. Attach
        // the native click count to that stroke without resetting its drag origin.
        let newStroke = held != button
        if !newStroke {
            guard waitingForClickCount, clicks != nil else { return }
        } else {
            held = button
            prepareStroke(at: mouse, now: now)
        }
        waitingForClickCount = clicks == nil
        doubleClickArmed = button == 0 && clicks == 2 && !dragging
        if dragging { return }
        if button == 0 {
            // Begin with the first down event. If polling got here first, the
            // monitor adds the click count without pressing a second time.
            if clicks == 1 { primarySoundPlayed = false }
            if doubleClickArmed {
                tapMotion.join()
                return
            }
            if pounce.isActive || (clicks ?? 1) > 1 { return }
            if newStroke {
                paw = 0
                tapMotion.press(at: now, primary: true)
            }
            return
        }
        paw = button
        pounce.interrupt(at: now)
        if newStroke { tapMotion.press(at: now) }
        if clicks != nil { soundTap(button, now: now) }
    }

    private func soundTap(_ button: Int, now: Double) {
        if !exercising, controls.sound, now - lastSound > 0.09 {
            if button == 0 { primarySoundPlayed = true }
            controls.play(button == 1 ? "mew" : "paw")
            lastSound = now
        }
    }

    private func prepareStroke(at mouse: CGPoint, now: Double) {
        lastTap = now
        lastActive = now
        // A drag starts a new stroke. Pre-click motion must not delay a reversal.
        lastDirectionPoint = mouse
        velocity = .zero
        mouseDownAt = mouse
        fileDrag = FileDrag()
        parkOrigin = mouse
        dragSide = center.x <= mouse.x ? 1 : -1
        dragMotion.press(x: mouse.x, side: dragSide)
        dragging = false
        roll.interrupt(at: now)
    }

    private func startPounce(at mouse: CGPoint, now: Double, fromClick: Bool = false) {
        let reach = fromClick && paw == 0 ? tapMotion.value : 0
        let sounded = fromClick && primarySoundPlayed
        primarySoundPlayed = false
        doubleClickArmed = false
        prepareStroke(at: mouse, now: now)
        paw = 2
        tapMotion = TapMotion()
        let delay = filteredSleep > 0.1 ? 0.145 : (roll.isActive ? 0.115 : 0)
        pounce.press(at: now, delay: delay, reach: reach, sounded: sounded)
    }

    private func checkDrag(at mouse: CGPoint, now: Double) {
        guard let button = held, !dragging,
              hypot(mouse.x - mouseDownAt.x, mouse.y - mouseDownAt.y) > 3 else { return }
        dragging = true
        tapMotion.retract(at: now)
        doubleClickArmed = false
        paw = button
        pounce.interrupt(at: now)
    }

    private func releasePress(_ button: Int, at mouse: CGPoint, now: Double, clicks: Int? = nil) {
        if held == button {
            checkDrag(at: mouse, now: now)
            if button == 0 && !dragging {
                if waitingForClickCount && clicks == 2 { doubleClickArmed = true }
            } else if button == 1 && waitingForClickCount && !dragging {
                soundTap(button, now: now)
            }
            held = nil
            waitingForClickCount = false
            dragging = false
            lastActive = now
        } else if held != nil || button != 0 || !doubleClickArmed {
            return
        }
        // Polling can precede the native release. Start easing out if it
        // never arrives, but only the native up can confirm the pounce.
        guard doubleClickArmed else { return }
        if clicks == 2 {
            startPounce(at: mouse, now: now, fromClick: true)
        } else {
            tapMotion.retract(at: now)
            if clicks != nil { doubleClickArmed = false }
        }
    }

    private func handle(_ event: NSEvent) {
        let now = CACurrentMediaTime()
        switch event.type {
        case .scrollWheel:
            let distance = hypot(event.scrollingDeltaX, event.scrollingDeltaY)
            let finishingTap = now - lastTap < 0.42
            let blocked = pounce.isActive || held != nil || dragging || contact > 0.02 || finishingTap || hiddenWhileTyping
            if roll.scroll(at: now, distance: Double(distance), precise: event.hasPreciseScrollingDeltas,
                           phase: event.phase, momentum: event.momentumPhase, blocked: blocked) {
                parkOrigin = nil
                lastActive = now
            }
        case .leftMouseDown, .rightMouseDown:
            beginPress(event.buttonNumber, at: NSEvent.mouseLocation, now: now, clicks: event.clickCount)
        case .leftMouseDragged:
            if held == 0 { checkDrag(at: NSEvent.mouseLocation, now: now) }
        case .leftMouseUp, .rightMouseUp:
            releasePress(event.buttonNumber, at: NSEvent.mouseLocation, now: now, clicks: event.clickCount)
        default: break
        }
    }

    private func exercise(_ path:String) {
        precondition(!panel.canBecomeKey && panel.ignoresMouseEvents)
        let screen=NSScreen.main!.frame
        let middle=CGPoint(x:screen.midX,y:screen.midY)
        var checks=Set<String>()
        let original=controls.size
        controls.onChange=nil
        isDog=CommandLine.arguments.contains("--dog")
        tigerTone=0
        var typing=TypingGuard()
        precondition(!typing.hide(at:middle, now:1, keyIdle:5, clicked:false))
        precondition(typing.hide(at:middle, now:1.03, keyIdle:0.013, clicked:false))
        precondition(typing.hide(at:CGPoint(x:middle.x+2,y:middle.y),now:3,keyIdle:2,clicked:false))
        precondition(typing.hide(at:middle,now:11,keyIdle:10,clicked:false))
        precondition(!typing.hide(at:CGPoint(x:middle.x+10,y:middle.y),now:11.04,keyIdle:10.04,clicked:false))
        precondition(typing.hide(at:middle,now:11.08,keyIdle:0.023,clicked:false))
        precondition(!typing.hide(at:middle,now:11.1,keyIdle:0.043,clicked:true))
        checks.insert("typing")
        let unit=original
        lastTick=20
        lastActive=20
        lastMouse=middle; center=middle
        func ramp(_ t:Double,_ a:Double,_ b:Double)->Double {let f=min(1,max(0,(t-a)/(b-a)));return f*f*(3-2*f)}
        for f in 0..<480 {
            let t=Double(f)/60.0
            let x=0.75+2.05*ramp(t,0,1.05)-5.35*ramp(t,1.1,1.72)+5.0*ramp(t,1.85,2.5)-4.1*ramp(t,3.35,4.55)+3.8*ramp(t,7,7.7)
            let y=0.3*sin(t*3)*max(0,1-ramp(t,1.8,2.2))
            let mouse=CGPoint(x:middle.x+unit*x,y:middle.y+unit*y)
            if f==288 {
                let began = roll.scroll(at: t+20, distance: 8, precise: true, phase: .began)
                precondition(began)
                lastActive=t+20
            }
            if f==345 {
                precondition(!roll.isActive)
                lastActive=t+20-5.9
            }
            let down=(151...153).contains(f) || (196...275).contains(f)
            advance(now:t+20,mouse:mouse,buttons:down ? 1:0)
            guard let pose=portrait.pose else {fatalError("empty pose")}
            if pose.speed>0.85 {checks.insert("run")}
            if pose.hit>0.95 && !pose.dragging {checks.insert("tap")}
            if pose.dragging && f>214 && f<260 {
                precondition(abs(mouse.x-center.x+unit*0.445)<1)
                checks.insert("drag")
            }
            precondition(pose.sleep == 0 || (pose.roll == 0 && pose.tuck == 0))
            if pose.sleep>0.99 {checks.insert("nap")}
            if pose.roll>0.3 {checks.insert("roll")}
            if f>430 && pose.sleep==0 {checks.insert("wake")}
            do {
                let scale=116/unit
                saveFrame(pose, point:CGPoint(x:480+(center.x-middle.x)*scale,y:216-(center.y-middle.y)*scale),
                          cursor:CGPoint(x:480+x*116,y:216-y*116), at:path, index:f, active:down)
            }
        }
        precondition(checks.count==7)
        for n in ["paw","mew"] {
            precondition(NSSound(contentsOf:Bundle.main.url(forResource:n,withExtension:"wav")!,byReference:false) != nil)
        }
        controls.paused=true
        precondition(controls.paused)
        controls.paused=false
        precondition(!controls.paused)
        precondition(portrait.bounds.size.width>0)
        for sample in [CGPoint(x:screen.minX+1,y:screen.minY+1),CGPoint(x:screen.maxX-1,y:screen.maxY-1)]{
            advance(now:lastTick+0.05,mouse:sample,buttons:0)
            precondition(screen.insetBy(dx:-1,dy:-1).contains(panel.frame))
        }
        // Exercise tiny direction reversals on a high-refresh display. Even if
        // the mouse moves on every tick, the pet should stay on the same side.
        for _ in 0..<90 { advance(now: lastTick + 1.0/60, mouse: middle, buttons: 0) }
        let settled = center
        for i in 0..<90 {
            let p = CGPoint(x: middle.x + (i.isMultiple(of: 2) ? 0.5 : -0.5), y: middle.y)
            advance(now: lastTick + 1.0/120, mouse: p, buttons: 0)
            precondition(hypot(center.x - settled.x, center.y - settled.y) < 2.0)
            precondition(speed < 0.1)
        }
        // Large movement after a missed refresh should not teleport the cat.
        let before = center
        let jump = CGPoint(x: screen.maxX - unit, y: middle.y)
        advance(now: lastTick + 1.0/30, mouse: jump, buttons: 0)
        precondition(center.x > before.x && center.x < jump.x - unit * 0.55)
        for _ in 0..<90 { advance(now: lastTick + 1.0/120, mouse: jump, buttons: 0) }
        precondition(abs(center.x - jump.x + unit * 0.55) < 1)
        advance(now:lastTick+0.017,mouse:middle,buttons:1)
        for _ in 0..<57 { advance(now:lastTick+1.0/60,mouse:middle,buttons:0) }
        precondition(panel.frame.minY >= middle.y+12)
        sample(now:lastTick+0.017,mouse:middle,buttons:0,idle:0.003)
        precondition(hiddenWhileTyping && panel.alphaValue==0 && wakeClock != nil)
        sample(now:lastTick+1.5,mouse:middle,buttons:0,idle:1.503)
        precondition(hiddenWhileTyping && panel.alphaValue==0)
        for i in 1...8 {
            sample(now:lastTick+0.017,mouse:CGPoint(x:middle.x+18,y:middle.y),buttons:0,idle:2.0+Double(i)*0.017)
        }
        precondition(!hiddenWhileTyping && panel.alphaValue>0.99 && wakeClock==nil)
        // Exercise the real panel stack without moving any files or posting events.
        let ghost = CGFloat(64)
        for side in [CGFloat(1), CGFloat(-1)] {
            var p = middle
            sample(now: lastTick+1/60, mouse: p, buttons: 1, idle: 90, previewIcon: ghost)
            for frame in 1...60 {
                p.x = middle.x + side * CGFloat(frame) * 2
                sample(now: lastTick+1/60, mouse: p, buttons: 1, idle: 90, previewIcon: ghost)
                if frame > 20 {
                    precondition(panel.level == FileDrag.level && panel.ignoresMouseEvents)
                    precondition(abs((p.x-center.x)*side - unit*0.445 - 27) < 1)
                    precondition(abs(center.y - p.y - unit*0.24) < 1)
                }
            }
            sample(now: lastTick+1/60, mouse:p, buttons:0, idle:90)
            precondition(panel.level == .statusBar && !fileDrag.active)
            for _ in 0..<30 { sample(now:lastTick+1/60,mouse:middle,buttons:0,idle:90) }
        }
        print("Finder simulation: both sides, 64 pt icon, 27 pt offset, drag layer and release verified")
        print("Transparent, click-through, audio load, pause, jitter, missed refresh, parking, typing visibility, " + checks.sorted().joined(separator:", ") + " verified")
    }

    private func tick() {
        let now = CACurrentMediaTime()
        let mouse = NSEvent.mouseLocation, buttons = NSEvent.pressedMouseButtons & 3
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown)
        sample(now:now,mouse:mouse,buttons:buttons,idle:idle)
    }

    private func sample(now:Double,mouse:CGPoint,buttons:Int,idle:Double, previewIcon:CGFloat? = nil) {
        let dragNow = buttons & 1 != 0 && held == 0 &&
            (dragging || hypot(mouse.x - mouseDownAt.x, mouse.y - mouseDownAt.y) > 3)
        if let icon = previewIcon, dragNow {
            fileDrag.begin(finder: true, iconSize: icon)
        } else if dragNow || fileDrag.active {
            fileDrag.update(dragging: dragNow, mouse: mouse, now: now)
        }
        let level = dragNow ? FileDrag.level : NSWindow.Level.statusBar
        if panel.level != level { panel.level = level }
        if privacy.hide(at: mouse, now: now, keyIdle: idle, clicked: buttons != 0, lastPress: lastTap) {
            let firstHide = !hiddenWhileTyping
            if firstHide {
                panel.alphaValue = 0
                hiddenWhileTyping = true
                // Fully transparent windows may stop receiving display callbacks.
                let clock = Timer(timeInterval: 1.0/30, repeats: true) { [weak self] _ in
                    guard let self, self.hiddenWhileTyping, CACurrentMediaTime() - self.lastTick >= 0.026 else { return }
                    self.tick()
                }
                RunLoop.main.add(clock, forMode:.common)
                wakeClock = clock
            }
            if firstHide || lastTap >= 0 {
                // Drop unfinished gestures even if a press and a new key both
                // arrived while hidden. Preserve the previous facing direction.
                held = nil
                paw = 0
                dragging = false
                contact = 0
                fileDrag = FileDrag()
                assistPaw = PawContact()
                dragMotion = DragMotion()
                pressMotion = PressMotion()
                tapMotion = TapMotion()
                pounce = PounceMotion()
                waitingForClickCount = false
                doubleClickArmed = false
                primarySoundPlayed = false
                wakeMotion = WakeMotion()
                parkOrigin = nil
                lastTap = -10
                aim = facing
                steering.reset(heading: facing)
                velocity = .zero
                followVelocity = .zero
                speed = 0
                strideClock = StrideClock()
                tailPace = 0
                tailYaw = cos(facing)
                roll = ScrollRoll()
                rollOrigin = nil
                filteredSleep = 0
                sleepAngle = nil
            }
            lastTick = now
            lastMouse = mouse
            return
        }
        if hiddenWhileTyping {
            wakeClock?.invalidate()
            wakeClock = nil
            hiddenWhileTyping = false
            // Rebase while transparent. A click's parked position and any
            // travel during typing should never count as a running stride.
            let size = controls.size
            let gap = steering.gap
            center = CGPoint(x: mouse.x - size * gap.x, y: mouse.y + size * (0.22 + gap.y))
            if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
                let bounds = screen.frame.insetBy(dx: size/2, dy: size/2)
                center.x = min(bounds.maxX, max(bounds.minX, center.x))
                center.y = min(bounds.maxY, max(bounds.minY, center.y))
            }
            dragSide = center.x <= mouse.x ? 1 : -1
            lastMouse = mouse
            lastDirectionPoint = mouse
            lastActive = now
            lastDraw = 0
        }
        advance(now: now, mouse: mouse, buttons: buttons)
        if panel.alphaValue < 1 {
            panel.alphaValue = privacy.opacity(at: now)
        }
    }
    private func advance(now:Double,mouse:CGPoint,buttons:Int) {
        let dt = CGFloat(min(0.05, max(0.001, now - lastTick)))
        lastTick = now
        let dx = mouse.x - lastMouse.x, dy = mouse.y - lastMouse.y
        let travel = hypot(dx, dy)
        lastMouse = mouse
        if let b = held, buttons & (1 << b) == 0 { releasePress(b, at: mouse, now: now) }
        if held == nil && buttons & 3 != 0 {
            beginPress(buttons.trailingZeroBitCount, at: mouse, now: now)
        }
        if held != nil {
            checkDrag(at: mouse, now: now)
            lastActive = now
        }
        let size = controls.size
        // Sample travel independently of the mascot's follow offset. A one-pixel
        // correction must not make a stationary cat sprint around the pointer.
        if travel > 0.001 { lastActive = now }
        let weight = 1 - exp(-dt * 34)
        velocity.x += (dx / dt - velocity.x) * weight
        velocity.y += (dy / dt - velocity.y) * weight
        let pace = hypot(velocity.x, velocity.y)
        let anchor = lastDirectionPoint ?? mouse
        let hx = mouse.x - anchor.x, hy = mouse.y - anchor.y
        let deadZone: CGFloat = dragging ? 3 : min(5, max(2.5, size * 0.055))
        if travel > 0.001 && hypot(hx, hy) >= deadZone {
            let vx = pace > 42 ? velocity.x : hx
            let vy = pace > 42 ? velocity.y : hy
            let measured = atan2(-vy, vx)
            if steering.accepts(candidate:measured,heading:facing,distance:hypot(hx,hy),
                                size:size,pace:pace,pressed:held != nil) {
                aim=measured
                if !dragging && abs(hx) > deadZone * 0.6 && abs(vx) > abs(vy) * 0.23 {
                    dragSide = vx > 0 ? 1 : -1
                }
                lastDirectionPoint = mouse
            }
        } else if lastDirectionPoint == nil { lastDirectionPoint = mouse }

        let age = CGFloat(now - lastTap)
        func ease(_ v: CGFloat) -> CGFloat {
            let u = max(0, min(1, v))
            return u*u*(3-2*u)
        }
        let assist = assistPaw.advance(dragging,dt:dt)
        let strike = pounce.sample(at: now)
        if strike.impact && !exercising && controls.sound && now - lastSound > 0.09 {
            controls.play("paw")
            lastSound = now
        }
        let holdingTap = held != nil && !doubleClickArmed && !dragging && paw != 2
        let tap = tapMotion.sample(at: now, held: holdingTap)
        if tapMotion.takeImpact(at: now) { soundTap(0, now: now) }
        let preparing = held == 0 && doubleClickArmed && !dragging && !pounce.isActive
        let ready = pressMotion.sample(at: now, pressedAt: preparing ? lastTap : nil, interval: 0.18)
        let armReach = max(tap, assist, strike.lead)
        let reach = max(armReach, strike.approach, 0.15*ready.dip + 0.22*ready.gather)
        let sleepGoal = ease(CGFloat(now - lastActive - 6) / 0.80)
        filteredSleep = wakeMotion.sample(now: now, current: filteredSleep, goal: sleepGoal, dt: dt)
        let nap = filteredSleep
        if nap > 0 && roll.isActive { roll.waitForWake(at: now) }
        let turnPose = roll.sample(at: now)
        if pointerScreen?.frame.contains(mouse) != true {
            pointerScreen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        }
        guard let screen = pointerScreen else { return }
        let screenRect = screen.frame
        let radius = size / 2
        let reachLeft = fileDrag.edges.left * assist
        let reachRight = fileDrag.edges.right * assist
        let leftRoom = (mouse.x - screenRect.minX - reachLeft) / size
        let rightRoom = (screenRect.maxX - mouse.x - reachRight) / size
        if dragging {
            dragSide = dragMotion.choose(x: mouse.x, now: now, size: size, side: dragSide,
                                         left: leftRoom, right: rightRoom)
            aim = dragSide > 0 ? 0 : .pi
        } else if let landing = dragMotion.release() {
            // Land on the last drawn path even if released halfway through
            // a side change. Do not snap to the next predicted contact point.
            steering.land(at: landing)
            followVelocity = .zero
            lastDirectionPoint = mouse
            velocity = .zero
            aim = dragSide > 0 ? 0 : .pi
        }
        let edge = 1 - ease((min(leftRoom, rightRoom) - 0.65) / 0.53)
        let side = !dragging && edge > 0 ? (leftRoom < rightRoom ? -1.0 : 1.0) : dragSide
        let trackingReach: CGFloat = dragMotion.released ? 0 : reach
        let touch = max(trackingReach, edge)
        let targetAngle = aim + atan2(sin((side > 0 ? 0 : CGFloat.pi)-aim),
                                       cos((side > 0 ? 0 : CGFloat.pi)-aim)) * touch
        let freedom = max(reach, turnPose.turnFreedom) * (1 - nap)
        let exchanging = dragging && dragMotion.established
        facing=steering.rotate(from:facing,toward:targetAngle,dt:dt,pace:pace/size,
                               freedom:freedom,contact:trackingReach,dragging:dragging,exchanging:exchanging)
        if nap>0 && sleepAngle==nil {sleepAngle=facing; sleepSince=now}
        if nap==0 {sleepAngle=nil}
        let angle = facing
        if turnPose.tuck<=0 {rollOrigin=nil}
        else if rollOrigin==nil || ((portrait.pose?.roll ?? 0)>0.84 && turnPose.phase<0.12) {rollOrigin=angle}
        tailYaw += (cos(angle) - tailYaw) * (1-exp(-dt*16))
        // Steering is independent of the distance to the cursor until paw contact.
        contact += ((dragging ? 1 : 0) - contact) * (1-exp(-dt * (dragging ? 72 : 23)))
        let offset=steering.track(dx:dx,dy:-dy,size:size,direction:targetAngle,angle:angle,
                                  contact:trackingReach,dt:dt,dragging:dragging)
        let clearance = fileDrag.edges.adjustment(angle: angle, assist: dragging ? assist : 0)
        // Cross above the icon with tucked paws. Ease the peak lateral speed.
        let cross: CGFloat = exchanging ? sin(angle)*sin(angle) : 0
        let chord = 1-2*acos(min(1,max(-1,cos(angle)))) / CGFloat.pi
        let arcWidth = 0.445 + (cos(angle) > 0 ? reachLeft : reachRight)/size
        let noseGap = 0.030 * cos(angle) * strike.approach
        let gap = offset.x - noseGap + clearance.x/size + (chord-cos(angle))*arcWidth*(exchanging ? 0.52 : 0)
        let vertical = 0.22 + 0.02*trackingReach + offset.y + clearance.y/size + 0.14*cross
        func confined(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(screenRect.maxX-radius, max(screenRect.minX+radius, p.x)),
                    y: min(screenRect.maxY-radius, max(screenRect.minY+radius, p.y)))
        }
        // After a click the paws settle clear of the text line and insertion point.
        if let origin = parkOrigin, dragging || hypot(mouse.x-origin.x,mouse.y-origin.y)>7 {
            parkOrigin = nil
        }
        let liftAway = pounce.isActive && paw == 2 ? ease((strike.phase-0.57)/0.43) : ease((age-0.29)/0.23)
        let retreat = parkOrigin == nil || pounce.holdsPosition ? 0 : liftAway * (1-reach)
        let safeOffset = mouse.y+size+14 < screenRect.maxY ? radius+14 : -radius-14
        let goal = confined(CGPoint(x: mouse.x - size * gap,
                                   y: mouse.y + size * vertical * (1-retreat) + safeOffset * retreat))
        let delta = hypot(goal.x - center.x, goal.y - center.y)
        // Analytic, critically damped spring. No distance threshold or instantaneous
        // teleport. Accelerate through long moves and coast into the final position.
        let chase = ease((delta / size - 0.5) / 3.5)
        let omega = 34 + 22 * chase + 30 * reach + 18 * contact
        let decay = exp(-omega * dt)
        let feed = contact * (1 - ease((travel / size - 0.8) / 2.0))
        func follow(_ x: CGFloat, _ v: inout CGFloat, _ target: CGFloat, _ movement: CGFloat) -> CGFloat {
            let error = x + feed * movement - target
            let k = v + omega * error
            v = (v - k * omega * dt) * decay
            return target + (error + k * dt) * decay
        }
        let cx = follow(center.x, &followVelocity.x, goal.x, dx)
        let cy = follow(center.y, &followVelocity.y, goal.y, dy)
        let previousCenter = center
        center = confined(CGPoint(x: cx, y: cy))
        if dragging {
            dragMotion.landing = CGPoint(x:(mouse.x-center.x)/size,y:(center.y-mouse.y)/size-0.22)
            dragMotion.lastCross = cross
        }
        // Use actual smoothed travel, not raw device event frequency. Ignore
        // vertical clearance after a click and the reach to a stationary icon.
        let stillPress = (parkOrigin != nil || reach > 0) && !dragging && travel < 0.4
        let motionWeight:CGFloat = stillPress ? 0 : (1-turnPose.tuck)*(1-nap)
        // Pushing follows the dragged item's speed, not the arm extension.
        let stepX = dragging ? dx*(1-cross) + (center.x-previousCenter.x)*cross : center.x-previousCenter.x
        let stepY = dragging ? dy*(1-cross) + (center.y-previousCenter.y)*cross : center.y-previousCenter.y
        strideClock.advance(dx:stepX,dy:stepY,size:size,dt:dt,weight:motionWeight)
        speed=strideClock.intensity
        tailPace=strideClock.tail
        let stride=(strideClock.phase+steering.stepPhase).truncatingRemainder(dividingBy:1)
        if cx != center.x { followVelocity.x = 0 }
        if cy != center.y { followVelocity.y = 0 }

        if !pounce.isActive, speed == 0, delta < 0.2, reach == 0, abs(steering.angularVelocity)<0.02, !roll.isActive, now - lastActive > 0.6,
           (nap == 1 || nap == 0), now - lastDraw < 0.026 { return }
        lastDraw = now
        let scale = screen.backingScaleFactor
        let frame = CGRect(x: ((center.x - radius) * scale).rounded() / scale,
                           y: ((center.y - radius) * scale).rounded() / scale, width: size, height: size)
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        let actualFrame = panel.frame
        let restingAngle = sleepAngle ?? angle
        let blendAngle = ease(nap*3.0)
        let drawAngle = angle + atan2(sin(restingAngle-angle),cos(restingAngle-angle))*blendAngle
        let gaitWeight = (1 - turnPose.tuck) * (1 - nap)
        let pawTuck = dragMotion.released ? dragMotion.lastCross : cross
        let extensionWeight = (1 - 0.90*pawTuck) * (1 - nap)
        // The lead paw stays on its own side until the other wrist joins.
        let visiblePaw = strike.lead > 0 ? 0 : paw
        portrait.pose = TigerPose(angle: drawAngle, speed: speed * gaitWeight, phase: stride, time: CGFloat(now),
                                  hit: armReach * extensionWeight, dragging: dragging, roll: turnPose.phase, sleep: nap, paw: visiblePaw,
                                  tailPace: tailPace * gaitWeight, tailYaw: tailYaw, tuck: turnPose.tuck, assist: assist * extensionWeight, rollOrigin:sleepAngle ?? rollOrigin, cycleLength:strideClock.cycleLength,
                                  headLead:steering.glance,steer:steering.bend,
                                  pivot:abs(steering.bend)*(1-ease((strideClock.pace-0.45)/1.4)),
                                  offsetX:(center.x-actualFrame.midX)*100/size,
                                  offsetY:(actualFrame.midY-center.y)*100/size,
                                  settle:strideClock.settle*gaitWeight, followThrough:strideClock.followThrough*gaitWeight,
                                  sleepTime:nap > 0 ? CGFloat(now-sleepSince) : 0,
                                  pounce:strike.phase, pounceWeight:strike.weight,
                                  anticipation:ready.dip, gather:ready.gather)
    }
}

if CommandLine.arguments.contains("--proof") {
    runProof()
    exit(0)
}
private let tigerApp = NSApplication.shared
private let tigerDelegate = CompanionDelegate()
tigerApp.setActivationPolicy(.accessory)
tigerApp.delegate = tigerDelegate
tigerApp.run()

import AppKit

private enum DeskStyle {
    static func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat(rgb >> 8 & 255)/255,
                blue: CGFloat(rgb & 255)/255, alpha: 1)
    }
    static let paper = color(0xFFFBF4)
    static let ink = color(0x302623)
    static let muted = color(0x796C64)
    static let accent = color(0xF76B34)
    static let copper = color(0xAC401B)
    static let edge = color(0xEBE2D8)
    static let peach = color(0xFFF0E4)
    static let live = color(0x349166)

    static func symbol(_ id: String, size: CGFloat = 14, weight:NSFont.Weight = .medium) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize:size,weight:weight)
        return NSImage(systemSymbolName:id,accessibilityDescription:nil)?.withSymbolConfiguration(config)
    }
    static func card(_ box: NSRect, radius: CGFloat, fill: NSColor, stroke: NSColor, depth: CGFloat) {
        let path=NSBezierPath(roundedRect:box.insetBy(dx:0.5,dy:0.5),xRadius:radius,yRadius:radius)
        NSGraphicsContext.saveGraphicsState()
        if depth > 0 {
            let shade=NSShadow()
            shade.shadowBlurRadius=depth
            shade.shadowOffset=NSSize(width:0,height:-depth*0.27)
            shade.shadowColor=ink.withAlphaComponent(0.065)
            shade.set()
        }
        fill.setFill()
        path.fill()
        NSGraphicsContext.restoreGraphicsState()
        stroke.setStroke()
        path.lineWidth=1
        path.stroke()
    }
    static func badge(_ box: NSRect) {
        let r=box.height*0.31
        let tile=NSBezierPath(roundedRect:box,xRadius:r,yRadius:r)
        NSGradient(starting:color(0xFFE1C1),ending:color(0xFFF3E3))?.draw(in:tile,angle:65)
        color(0xF8CFA9).withAlphaComponent(0.52).setStroke()
        tile.lineWidth=0.8
        tile.stroke()
    }
    static func dot(_ box:NSRect, paused:Bool) {
        (paused ? muted : live).setFill()
        NSBezierPath(ovalIn:box).fill()
    }
}

private final class SettingsBackdrop: NSView {
    static let size=NSSize(width:420,height:402)
    var paused=false { didSet { if paused != oldValue { needsDisplay=true } } }
    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        DeskStyle.paper.setFill()
        bounds.fill()
        DeskStyle.badge(NSRect(x:24,y:15,width:88,height:88))
        DeskStyle.dot(NSRect(x:132,y:72,width:7,height:7),paused:paused)
        DeskStyle.card(NSRect(x:22,y:124,width:376,height:189),radius:20,fill:.white,
                       stroke:DeskStyle.edge,depth:9)
        DeskStyle.edge.setFill()
        NSRect(x:43,y:224,width:334,height:1).fill()
        DeskStyle.card(NSRect(x:307,y:142,width:69,height:27),radius:10,
                       fill:DeskStyle.peach,stroke:.clear,depth:0)
    }
}

// Let AppKit own hit testing, key navigation, focus rings and control actions.
private final class DeskButton: NSButton {
    enum Style { case main, secondary }
    var style:Style = .secondary
    private var hover=false { didSet { needsDisplay=true } }
    private var area:NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area=area { removeTrackingArea(area) }
        let next=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],
                                owner:self,userInfo:nil)
        addTrackingArea(next)
        area=next
    }
    override func mouseEntered(with event:NSEvent) { hover=true }
    override func mouseExited(with event:NSEvent) { hover=false }
    override func draw(_ dirtyRect:NSRect) {
        let primary=style == .main
        let down=cell?.isHighlighted == true
        let bg:NSColor = primary ? (down ? DeskStyle.color(0xE95D29) : hover ? DeskStyle.color(0xFF7C45) : DeskStyle.accent)
                                  : (down ? DeskStyle.color(0xFFE5D1) : hover ? DeskStyle.peach : .white)
        DeskStyle.card(bounds,radius:bounds.height*0.35,fill:bg,stroke:primary ? .clear : DeskStyle.edge,depth:0)
        // NSButton reserves the full leading column for the symbol on later
        // macOS versions. Center icon and label as one group on every version.
        let ink=DeskStyle.ink
        let label=NSAttributedString(string:title,attributes:[
            .font:font ?? NSFont.systemFont(ofSize:13,weight:.semibold), .foregroundColor:ink])
        let size=label.size()
        let gap:CGFloat=7
        let glyph=image?.withSymbolConfiguration(.init(paletteColors:[ink]))
        let glyphSize=glyph?.size ?? .zero
        let left=floor(bounds.midX-(size.width+glyphSize.width+gap)/2)
        let dy:CGFloat=down ? (isFlipped ? 1 : -1) : 0
        let middle=bounds.midY+dy
        glyph?.draw(in:NSRect(x:left,y:round(middle-glyphSize.height/2),
                              width:glyphSize.width,height:glyphSize.height),
                    from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
        label.draw(at:NSPoint(x:left+glyphSize.width+gap,y:round(middle-size.height/2)))
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        let radius=bounds.height*0.35
        NSBezierPath(roundedRect:bounds,xRadius:radius,yRadius:radius).fill()
    }
}

private final class SizeTrack: NSSliderCell {
    override func drawBar(inside rect:NSRect,flipped:Bool) {
        let track = NSRect(x:rect.minX,y:rect.midY-3,width:rect.width,height:6)
        DeskStyle.color(0xEFE9E4).setFill()
        NSBezierPath(roundedRect:track,xRadius:3,yRadius:3).fill()
        var active=track
        active.size.width=max(0,min(track.width,knobRect(flipped:flipped).midX-track.minX))
        DeskStyle.accent.setFill()
        NSBezierPath(roundedRect:active,xRadius:3,yRadius:3).fill()
    }
}

// The menu header mirrors the applied partner, never an unconfirmed preview.
private final class MenuPartner: NSView {
    var portrait: NSImage?
    var name=""
    var paused=false
    override var isFlipped:Bool { true }
    override func draw(_ dirtyRect:NSRect) {
        DeskStyle.badge(NSRect(x:12,y:6,width:44,height:44))
        portrait?.draw(in:NSRect(x:8,y:4,width:52,height:52),from:.zero,operation:.sourceOver,
                       fraction:1,respectFlipped:true,hints:nil)
        (name as NSString).draw(at:NSPoint(x:66,y:8),withAttributes:[
            .font:NSFont.systemFont(ofSize:15,weight:.semibold),.foregroundColor:NSColor.labelColor])
        DeskStyle.dot(NSRect(x:67,y:35,width:6,height:6),paused:paused)
        let state=paused ? "已暂停" : "正在陪伴你"
        (state as NSString).draw(at:NSPoint(x:78,y:29),withAttributes:[
            .font:NSFont.systemFont(ofSize:12,weight:.medium),.foregroundColor:NSColor.secondaryLabelColor])
    }
}

final class TigerControls: NSObject {
    var onPounce: (() -> Void)?
    var onRoll: (() -> Void)?
    var onNap: (() -> Void)?
    var onChange: (() -> Void)?
    private let selection: PartnerSelection
    private let status: NSStatusItem?
    private let openItem=NSMenuItem()
    private let settingsItem=NSMenuItem()
    private let soundDetail=NSTextField(labelWithString:"")
    private let nameField=NSTextField(labelWithString:"")
    private var galleryWindow: NSWindow?
    private var gallery: PartnerGallery?
    private let pounceItem = NSMenuItem()
    private let rollItem = NSMenuItem()
    private let napItem = NSMenuItem()
    private let pauseItem = NSMenuItem()
    private let soundItem = NSMenuItem()
    private let sizeField = NSTextField(labelWithString: "")
    private let statusField = NSTextField(labelWithString: "")
    private let pauseButton = DeskButton()
    private let soundGlyph = NSImageView()
    private let menuPartner = MenuPartner(frame:NSRect(x:0,y:0,width:222,height:56))
    private let soundSwitch = NSSwitch()
    private let slider = NSSlider()
    private var settings: NSWindow?
    private let badge = NSImageView()
    private var sounds = [String: NSSound]()
    private var lastPaw = -1.0

    var paused = false {
        didSet { if paused { stopSounds() }; refresh() }
    }
    var sound: Bool {
        didSet {
            selection.defaults.set(sound, forKey:"tiger.sound")
            if !sound { stopSounds() }
            refresh()
        }
    }
    var size: CGFloat {
        didSet {
            selection.defaults.set(Double(size), forKey:"tiger.size")
            refresh()
        }
    }

    init(defaults:UserDefaults = .standard, installStatus:Bool = true) {
        selection=PartnerSelection(defaults:defaults)
        sound=defaults.bool(forKey:"tiger.sound")
        let v=defaults.double(forKey:"tiger.size")
        size=(36...105).contains(v) ? CGFloat(v):58
        let exercise=CommandLine.arguments.contains("--exercise")
        status=installStatus && !exercise ? NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength) : nil
        super.init()
        let saved=selection.saved
        PartnerLook.desktop = !exercise && saved.canRender ? saved : selection.classic
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.minimumWidth = 226
        let introduction = NSMenuItem()
        menuPartner.setAccessibilityElement(true)
        menuPartner.setAccessibilityRole(.staticText)
        introduction.view=menuPartner
        introduction.isEnabled=false
        menu.addItem(introduction)
        menu.addItem(.separator())
        func add(_ item:NSMenuItem, _ title:String, _ symbol:String, _ action:Selector, key:String = "") {
            item.title = title
            item.image = DeskStyle.symbol(symbol)
            item.action = action
            item.target = self
            item.keyEquivalent = key
            menu.addItem(item)
        }
        add(openItem,"选择伙伴…","square.grid.2x2",#selector(open),key:",")
        add(settingsItem,"桌面设置…","gearshape",#selector(openSettings))
        menu.addItem(.separator())
        add(pounceItem,"双爪扑拍","pawprint",#selector(pounceOnce))
        pounceItem.toolTip = "用触控板单指双击或鼠标左键双击，第二下松开时扑拍"
        add(rollItem,"打个滚","arrow.triangle.2.circlepath",#selector(rollOnce))
        add(napItem,"打个盹","moon.zzz",#selector(napOnce))
        menu.addItem(.separator())
        add(soundItem,"互动音效","speaker.wave.2",#selector(toggleSound))
        add(pauseItem,"暂停陪伴","pause.circle",#selector(togglePause))
        menu.addItem(.separator())
        add(NSMenuItem(),"退出爪印伙伴","power",#selector(quit),key:"q")
        status?.menu = menu
        updateBadge()
        refresh()
    }

    @objc func open() {
        let board=partnerBoard()
        if galleryWindow == nil {
            let window=NSWindow(contentRect:NSRect(origin:.zero,size:PartnerGallery.contentSize),
                                styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
            window.titlebarAppearsTransparent=true
            window.isReleasedWhenClosed=false
            window.isRestorable=false
            window.backgroundColor=DeskStyle.paper
            window.appearance=NSAppearance(named:.aqua)
            window.contentView=board
            window.center()
            galleryWindow=window
        }
        // Bringing a settings window back to the front must not silently
        // discard a preview. A closed gallery starts with the applied look.
        if galleryWindow?.isVisible != true { syncGallery() }
        refresh(notify:false)
        present(galleryWindow)
        galleryWindow?.makeFirstResponder(board)
    }

    private func partnerBoard() -> PartnerGallery {
        if let board=gallery { return board }
        let board=PartnerGallery(applied:.desktop,catTone:selection.catTone,dogTone:selection.dogTone,
                                 onApply:{ [weak self] in self?.applyPartner($0) },
                                 onSettings:{ [weak self] in self?.openSettings() })
        gallery=board
        return board
    }

    private func syncGallery() {
        gallery?.sync(applied:.desktop,catTone:selection.catTone,dogTone:selection.dogTone)
    }

    private func applyPartner(_ look:PartnerLook) {
        guard look != PartnerLook.desktop else { syncGallery(); return }
        guard look.canRender else {
            let alert=NSAlert()
            alert.messageText="暂时无法显示这个伙伴"
            alert.informativeText="桌面上的伙伴已保留。请重新打开应用后再试。"
            if let w=galleryWindow { alert.beginSheetModal(for:w,completionHandler:nil) }
            return
        }
        stopSounds()
        selection.commit(look)
        PartnerLook.desktop=look
        syncGallery()
        updateBadge()
        refresh()
    }

    @objc private func openSettings() {
        if settings==nil { settings=makeSettings() }
        updateBadge()
        refresh(notify:false)
        present(settings)
    }

    private func present(_ window:NSWindow?) {
        NSApp.activate(ignoringOtherApps:true)
        if window?.isMiniaturized==true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
    }

    private func updateBadge() {
        let look=PartnerLook.desktop
        nameField.stringValue=look.name
        soundDetail.stringValue=look.canMeow ? "左键轻拍，右键喵一声" : "点击时轻轻落爪"
        badge.image=NSImage(size:NSSize(width:104,height:104),flipped:true) { box in
            guard let context=NSGraphicsContext.current?.cgContext else {return false}
            return drawPet3D(context,in:box,pose:TigerPose(angle:0.91,phase:0.12,time:0.88),look:look)
        }
        badge.setAccessibilityLabel(look.name)
        menuPartner.name=look.name
        menuPartner.portrait=badge.image
        menuPartner.needsDisplay=true
    }

    func play(_ requested: String) {
        guard sound, !paused, requested == "paw" || requested == "mew" else { return }
        let name = PartnerLook.desktop.canMeow ? requested : "paw"
        if name == "paw" {
            let now = ProcessInfo.processInfo.systemUptime
            guard now - lastPaw >= 0.085 else { return }
            lastPaw = now
        }
        if sounds[name] == nil, let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            sounds[name] = NSSound(contentsOf: url, byReference: false)
        }
        guard let clip = sounds[name], !clip.isPlaying else { return }
        clip.play()
    }

    private func stopSounds() {
        for clip in sounds.values { clip.stop() }
    }

    private func refresh(notify: Bool = true) {
        let title = paused ? "继续陪伴" : "暂停陪伴"
        pounceItem.isEnabled = !paused
        rollItem.isEnabled = !paused
        napItem.isEnabled = !paused
        pauseItem.title = title
        pauseItem.image = DeskStyle.symbol(paused ? "play.circle" : "pause.circle")
        soundItem.state = sound ? .on : .off
        soundItem.image = DeskStyle.symbol(sound ? "speaker.wave.2" : "speaker.slash")
        soundGlyph.image = DeskStyle.symbol(sound ? "speaker.wave.2.fill" : "speaker.slash.fill",size:15,weight:.semibold)
        pauseButton.title = title
        pauseButton.image = DeskStyle.symbol(paused ? "play.fill" : "pause.fill",size:13,weight:.semibold)
        (settings?.contentView as? SettingsBackdrop)?.paused=paused
        menuPartner.paused=paused
        menuPartner.needsDisplay=true
        soundSwitch.state = soundItem.state
        statusField.stringValue = paused ? "休息中" : "正在陪伴你"
        sizeField.stringValue = "\(Int(size.rounded())) pt"
        slider.doubleValue = Double(size)
        let tip = "爪印伙伴 · " + PartnerLook.desktop.name + (paused ? "已暂停" : "正在陪伴你")
        let icon = NSImage(systemSymbolName: paused ? "pause.circle" : "pawprint.fill", accessibilityDescription: tip)
        icon?.isTemplate = true
        status?.button?.image = icon
        status?.button?.toolTip = tip
        menuPartner.setAccessibilityLabel(tip)
        galleryWindow?.title=paused ? "爪印伙伴 · 伙伴中心（桌面已暂停）" : "爪印伙伴 · 伙伴中心"
        if notify { onChange?() }
    }

    @objc private func pounceOnce() { onPounce?() }
    @objc private func rollOnce() { onRoll?() }
    @objc private func napOnce() { onNap?() }
    @objc private func togglePause() { paused.toggle() }
    @objc private func toggleSound() {
        sound.toggle()
        if sound { play("mew") }
    }
    @objc private func changeSize(_ sender: NSSlider) { size = CGFloat(sender.doubleValue.rounded()) }
    @objc private func quit() { NSApp.terminate(nil) }

    private func makeSettings() -> NSWindow {
        let frame=NSRect(origin:.zero,size:SettingsBackdrop.size)
        let window=NSWindow(contentRect:frame,styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title="爪印伙伴 · 桌面设置"
        window.titlebarAppearsTransparent=true
        window.isReleasedWhenClosed=false
        window.isRestorable=false
        window.backgroundColor=DeskStyle.paper
        window.appearance=NSAppearance(named:.aqua)
        let view=SettingsBackdrop(frame:frame)
        window.contentView=view
        func text(_ field:NSTextField, x:CGFloat, y:CGFloat, width:CGFloat, size:CGFloat,
                  weight:NSFont.Weight = .regular, color:NSColor=DeskStyle.ink) {
            field.font = .systemFont(ofSize:size,weight:weight)
            field.textColor=color
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines=1
            let h=ceil(field.intrinsicContentSize.height)
            field.frame=NSRect(x:x,y:round(y-h/2),width:width,height:h)
            view.addSubview(field)
        }
        func icon(_ image:NSImageView,_ id:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,
                  tint:NSColor = DeskStyle.copper) {
            image.frame = NSRect(x:x-12,y:y-12,width:24,height:24)
            image.image=DeskStyle.symbol(id,size:size,weight:.semibold)
            image.contentTintColor=tint
            image.setAccessibilityElement(false)
            view.addSubview(image)
        }
        func button(_ button:DeskButton,_ title:String,_ symbol:String,_ rect:NSRect,_ action:Selector) {
            button.frame=rect
            button.title=title
            button.isBordered=false
            button.bezelStyle = .rounded
            button.font = .systemFont(ofSize:button.style == .main ? 15 : 13,weight:.semibold)
            button.image=DeskStyle.symbol(symbol,size:13,weight:.semibold)
            button.imagePosition = .imageLeading
            button.alignment = .center
            button.contentTintColor=DeskStyle.ink
            button.target=self
            button.action=action
            button.setButtonType(.momentaryChange)
            view.addSubview(button)
        }

        badge.frame=NSRect(x:16,y:11,width:104,height:104)
        badge.imageScaling = .scaleProportionallyUpOrDown
        view.addSubview(badge)
        text(nameField,x:129,y:45,width:146,size:23,weight:.bold)
        text(statusField,x:144,y:75,width:139,size:13,weight:.medium,color:DeskStyle.muted)
        button(DeskButton(),"更换伙伴","square.grid.2x2",NSRect(x:284,y:40,width:112,height:38),#selector(open))

        icon(NSImageView(),"arrow.up.left.and.arrow.down.right",53,156,15)
        text(NSTextField(labelWithString:"伙伴大小"),x:72,y:156,width:173,size:15,weight:.semibold)
        text(sizeField,x:307,y:156,width:69,size:13,weight:.semibold,color:DeskStyle.copper)
        sizeField.alignment = .center
        sizeField.font = .monospacedDigitSystemFont(ofSize:13,weight:.semibold)
        icon(NSImageView(),"pawprint.fill",49,194,11,tint:DeskStyle.muted)
        icon(NSImageView(),"pawprint.fill",366,194,18,tint:DeskStyle.muted)
        slider.cell=SizeTrack()
        slider.frame=NSRect(x:65,y:180,width:277,height:28)
        slider.minValue=36
        slider.maxValue=105
        slider.doubleValue=Double(size)
        slider.target=self
        slider.isContinuous=true
        slider.action = #selector(changeSize(_:))
        slider.setAccessibilityLabel("伙伴大小")
        view.addSubview(slider)

        icon(soundGlyph,"speaker.wave.2.fill",53,257,15)
        text(NSTextField(labelWithString:"互动音效"),x:72,y:257,width:188,size:15,weight:.semibold)
        text(soundDetail,x:72,y:281,width:236,size:13,color:DeskStyle.muted)
        let switchSize=soundSwitch.intrinsicContentSize
        soundSwitch.frame=NSRect(x:376-switchSize.width,y:round(269-switchSize.height/2),
                                 width:switchSize.width,height:switchSize.height)
        soundSwitch.target=self
        soundSwitch.action = #selector(toggleSound)
        soundSwitch.setAccessibilityLabel("互动音效")
        view.addSubview(soundSwitch)

        pauseButton.style = .main
        button(pauseButton,"暂停陪伴","pause.fill",NSRect(x:22,y:333,width:223,height:46),#selector(togglePause))
        button(DeskButton(),"退出爪印伙伴","power",NSRect(x:257,y:333,width:141,height:46),#selector(quit))
        window.center()
        return window
    }
}

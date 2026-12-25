import Cocoa
import CoreText

/// Immutable appearance inputs keep gallery previews independent of the live pet.
private enum Art {
    static let scale: CGFloat = 2
    static let ink = 0x302623
    static let paper = 0xFFFBF4
    static let actions = ["待机","慢走","追跑","双爪扑拍","打滚","打盹"]
    static let cards = [
        (0xFFFAEF,0xFFEDCF,0xA47942),(0xF8F5FF,0xEDE9F8,0x856BA9),
        (0xFFF6E9,0xFFE1CA,0xB76437),(0xFFF6F6,0xFCE2E5,0xAB6878),
        (0xF3FBFE,0xDEF0FB,0x5786A5),(0xF6FAEF,0xE6EFDA,0x678458),
        (0xFFF7ED,0xF9EADA,0x987045),(0xFFFAEF,0xF8EAD7,0xA96F43)
    ]
    static let heroPixels = 772
    static let hero = TigerPose(angle:0.91,phase:0.12,time:0.88)
    static func rgb(_ value: Int,_ alpha:CGFloat=1) -> CGColor {
        CGColor(srgbRed: CGFloat(value >> 16) / 255, green: CGFloat(value >> 8 & 255) / 255,
                blue: CGFloat(value & 255) / 255, alpha: alpha)
    }

    static func canvas(_ w: CGFloat, _ h: CGFloat, background: Int? = nil) -> CGContext {
        let c = CGContext(data: nil, width: Int(w * scale), height: Int(h * scale), bitsPerComponent: 8,
                          bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
        c.translateBy(x: 0, y: h * scale)
        c.scaleBy(x: scale, y: -scale)
        let bounds = CGRect(x: 0, y: 0, width: w, height: h)
        c.clear(bounds)
        if let background {
            c.setFillColor(rgb(background))
            c.fill(bounds)
        }
        return c
    }

    static func label(_ c: CGContext, _ s: String, _ x: CGFloat, _ y: CGFloat,
                      size: CGFloat = 16, weight: NSFont.Weight = .medium, color: Int = ink,
                      anchor: CGFloat = 0.5) {
        let base=NSFont.systemFont(ofSize:size,weight:weight)
        let typeface=base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor:$0,size:size) } ?? base
        let string = NSAttributedString(string: s, attributes: [
            .font:typeface,
            .foregroundColor: NSColor(cgColor: rgb(color))!, .kern: s=="PawMate" ? -0.65 : 0.15
        ])
        let line = CTLineCreateWithAttributedString(string)
        let box = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        c.saveGState()
        c.translateBy(x: x - box.minX - box.width * anchor, y: y + box.midY)
        c.scaleBy(x: 1, y: -1)
        c.textMatrix = .identity
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }

    static func paw(_ c: CGContext, _ x: CGFloat, _ y: CGFloat) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: -0.22)
        c.setFillColor(rgb(orange))
        for sign: CGFloat in [-1, 1] {
            for i in 0...1 {
                c.saveGState()
                c.translateBy(x: sign * (i == 0 ? 4.3 : 11.9), y: i == 0 ? -10 : -4.5)
                c.rotate(by: sign * (i == 0 ? 0.15 : 0.45))
                c.fillEllipse(in: CGRect(x: -3.3, y: -4.35, width: 6.6, height: 8.7))
                c.restoreGState()
            }
        }
        c.move(to: CGPoint(x: -7, y: 2))
        c.addCurve(to: CGPoint(x: 7, y: 2), control1: CGPoint(x: -4, y: -5), control2: CGPoint(x: 4, y: -5))
        c.addCurve(to: CGPoint(x: 7, y: 13), control1: CGPoint(x: 12, y: 6), control2: CGPoint(x: 14, y: 13))
        c.addCurve(to: CGPoint(x: -7, y: 13), control1: CGPoint(x: 3, y: 13), control2: CGPoint(x: -3, y: 13))
        c.addCurve(to: CGPoint(x: -7, y: 2), control1: CGPoint(x: -14, y: 13), control2: CGPoint(x: -12, y: 6))
        c.fillPath()
        c.restoreGState()
    }


    static func round(_ c: CGContext, _ rect: CGRect, _ r: CGFloat, _ color: Int) {
        c.setFillColor(rgb(color))
        c.addPath(CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil))
        c.fillPath()
    }

    static let orange = 0xF76B34
    static let muted = 0x846D5E
    static let edge = 0xEADFD4
    static let active = 0x338263
    static let signs = ["heart.fill","shoeprints.fill","wind","pawprint.fill","arrow.triangle.2.circlepath","moon.zzz.fill"]

    static func path(_ rect:CGRect,_ r:CGFloat)->CGPath {
        CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil)
    }
    static func border(_ c:CGContext,_ rect:CGRect,_ r:CGFloat,_ color:Int,
                       _ weight:CGFloat=1,_ opacity:CGFloat=1) {
        c.saveGState()
        c.setLineWidth(weight)
        c.setStrokeColor(rgb(color,opacity))
        let d=weight/2
        c.addPath(path(rect.insetBy(dx:d,dy:d),r-d))
        c.strokePath()
        c.restoreGState()
    }
    static func raised(_ c:CGContext,_ rect:CGRect,_ radius:CGFloat,
                       tint:Int=0x713914, opacity:CGFloat=0.09, spread:CGFloat=7, lift:CGFloat=2) {
        c.saveGState()
        c.setShadow(offset:CGSize(width:0,height:lift),blur:spread,color:rgb(tint,opacity))
        round(c,rect,radius,0xFFFFFF)
        c.restoreGState()
    }
    static func gradient(_ c:CGContext,_ rect:CGRect,_ radius:CGFloat,_ from:Int,_ to:Int) {
        let colors=[rgb(from),rgb(to)] as CFArray
        let grad=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:colors,locations:nil)!
        c.saveGState()
        c.addPath(path(rect,radius)); c.clip()
        c.drawLinearGradient(grad,start:CGPoint(x:rect.midX,y:rect.minY),
                             end:CGPoint(x:rect.midX,y:rect.maxY),options:[])
        c.restoreGState()
    }
    static func halo(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:Int,_ strength:CGFloat) {
        let center=CGPoint(x:x,y:y)
        let colors=[rgb(color,strength),rgb(color,0)] as CFArray
        let grad=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB)!,colors:colors,locations:nil)!
        c.drawRadialGradient(grad,startCenter:center,startRadius:0,endCenter:center,endRadius:radius,options:[])
    }
    static func glint(_ c:CGContext,_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:Int,_ opacity:CGFloat=1) {
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.rotate(by:0.12)
        c.scaleBy(x:radius*0.8,y:radius)
        c.setFillColor(rgb(color,opacity))
        c.move(to:CGPoint(x:0,y:-1))
        c.addCurve(to:CGPoint(x:1,y:0),control1:CGPoint(x:0.18,y:-0.26),control2:CGPoint(x:0.24,y:-0.21))
        c.addCurve(to:CGPoint(x:0,y:1),control1:CGPoint(x:0.24,y:0.21),control2:CGPoint(x:0.18,y:0.26))
        c.addCurve(to:CGPoint(x:-1,y:0),control1:CGPoint(x:-0.18,y:0.26),control2:CGPoint(x:-0.24,y:0.21))
        c.addCurve(to:CGPoint(x:0,y:-1),control1:CGPoint(x:-0.24,y:-0.21),control2:CGPoint(x:-0.18,y:-0.26))
        c.fillPath()
        c.restoreGState()
    }

    // Cache native symbol masks at Retina size. Both screen and offscreen
    // proofs use this path, including the preview's play/pause state.
    static var masks=[String:CGImage]()
    static func icon(_ c:CGContext,_ name:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Int) {
        if masks[name] == nil {
            let source=NSImage(systemSymbolName:name,accessibilityDescription:nil)
                ?? NSImage(systemSymbolName:"pawprint.fill",accessibilityDescription:nil)
            let icon=source?.withSymbolConfiguration(.init(pointSize:32,weight:.semibold))
            masks[name]=icon?.cgImage(forProposedRect:nil,context:nil,hints:nil)
        }
        guard let mask=masks[name] else {return}
        let ratio=size/CGFloat(max(mask.width,mask.height))
        let w=CGFloat(mask.width)*ratio,h=CGFloat(mask.height)*ratio
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:1,y:-1)
        let box=CGRect(x:-w/2,y:-h/2,width:w,height:h)
        c.clip(to:box,mask:mask)
        c.setFillColor(rgb(color)); c.fill(box)
        c.restoreGState()
    }

    // The studio lighting, paper and ornaments are static: only draw these
    // once per gallery, instead of recomputing gradients for each Metal frame.
    static func studio(_ size:CGSize)->CGImage {
        let c=canvas(size.width,size.height)
        let r=CGRect(origin:.zero,size:size)
        c.addPath(path(r,24)); c.clip()
        gradient(c,r,24,0xFFF1D9,0xFFE5CC)
        halo(c,32,6,318,0xFFFDF3,0.80)
        halo(c,r.maxX,100,270,0xFFB36C,0.30)
        halo(c,r.midX,r.midY+5,215,0xFFFEF0,0.83)
        c.setFillColor(rgb(0xFFFAE8,0.45))
        c.fillEllipse(in:CGRect(x:-150,y:r.height-117,width:r.width+300,height:276))
        halo(c,200,r.maxY-84,150,0xFFF9E8,0.65)
        glint(c,68,162,13,0xFFB451)
        glint(c,85,146,6.5,0xFFB451,0.86)
        glint(c,403,113,15,0xFFFFFF)
        glint(c,424,132,6,0xFFFFFF,0.95)
        glint(c,424,266,11,0xFFAD54,0.87)
        glint(c,82,290,9,0xFFFFFF)
        border(c,r,24,0xF5C998,1,0.5)
        return c.makeImage()!
    }
    static func raster(_ id:Int, _ pose:TigerPose, pixels:Int) -> CGImage? {
        autoreleasepool {
            let side=CGFloat(pixels)/scale
            let c=canvas(side,side)
            guard drawPet3D(c,in:CGRect(x:0,y:0,width:side,height:side),pose:pose,look:PartnerLook(id))
                else {return nil}
            return c.makeImage()
        }
    }
    static func image(_ c: CGContext, _ image: CGImage, _ rect: CGRect) {
        c.saveGState()
        c.translateBy(x:rect.minX,y:rect.maxY)
        c.scaleBy(x:1,y:-1)
        c.draw(image,in:CGRect(origin:.zero,size:rect.size))
        c.restoreGState()
    }
}

final class PartnerGallery: NSView {
    static let contentSize=NSSize(width:910,height:650)
    private let stage=CGRect(x:24,y:67,width:490,height:403)
    private let reset=CGRect(x:421,y:84,width:34,height:34)
    private let pause=CGRect(x:463,y:84,width:34,height:34)
    private let settings=CGRect(x:778,y:15,width:108,height:35)
    private let apply=CGRect(x:280,y:569,width:234,height:55)
    private let tile=(0..<8).map { i in
        CGRect(x:536+181*(i%2),y:67+133*(i/2),width:169,height:i<6 ? 121 : 160)
    }
    private let actions=[75,75,75,105,75,75].enumerated().map { i,w in
        CGRect(x:29+i*75+(i>3 ? 30 : 0),y:490,width:w,height:40)
    }
    private let colors=[0x333042,0xf19b47,0x99a5c3,0xcda78d,0xd88b42,0x6c4437,0x505367,0xe1bc87]
    private let onApply:(PartnerLook)->Void
    private let onSettings:()->Void
    private var applied: PartnerLook
    private var selected: PartnerLook
    private var slots=Array(0...7)
    private var action=0, paused=false
    private var angle=Art.hero.angle, elapsed:CGFloat=0
    private var dragX:CGFloat?
    private var pressed:CGRect?
    private var timer:Timer?
    private var previous=CACurrentMediaTime()
    private var preview:CGImage?
    private var thumbs=[Int:CGImage]()
    private let worker=DispatchQueue(label:"local.wan.PawMate.GalleryPreview",qos:.userInitiated)
    private var inFlight=false, pending=false, failed=false
    private var revision=0

    private var hot:CGRect?
    private lazy var backdrop=Art.studio(stage.size)
    private var motionArea:NSTrackingArea?

    private func target(at p:CGPoint) -> CGRect? {
        if let i=colors.indices.first(where:{chip($0).contains(p)}) {return chip(i)}
        if let t=tile.first(where:{$0.contains(p)}) {return t}
        if let a=actions.first(where:{$0.contains(p)}) {return a}
        if let t=[pause,reset,settings].first(where:{$0.contains(p)}) {return t}
        return apply.contains(p) && !matches && !failed ? apply : nil
    }
    private func hover(_ target:CGRect?) {
        guard target != hot else {return}
        hot=target
        needsDisplay=true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let motionArea {removeTrackingArea(motionArea)}
        let area=NSTrackingArea(rect:bounds,options:[.activeInActiveApp,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited],
                                owner:self,userInfo:nil)
        addTrackingArea(area)
        motionArea=area
    }
    override func mouseEntered(with event:NSEvent) {mouseMoved(with:event)}
    override func mouseMoved(with event:NSEvent) {
        hover(target(at:convert(event.locationInWindow,from:nil)))
    }
    override func mouseExited(with event:NSEvent) {hover(nil)}

    private func refreshHints() {
        removeAllToolTips()
        for box in [pause,reset]+(0..<8).map({chip($0)}) {
            addToolTip(box,owner:self,userData:nil)
        }
    }
    @objc func view(_ view:NSView,stringForToolTip tag:NSView.ToolTipTag,point: NSPoint,
                    userData data:UnsafeMutableRawPointer?) -> String {
        if reset.contains(point) {return "重置视角"}
        if pause.contains(point) {return paused ? "播放预览（空格）" : "暂停预览（空格）"}
        if let i=colors.indices.first(where:{chip($0).contains(point)}) {return PartnerLook(6+i).name}
        return ""
    }


    init(applied:PartnerLook,catTone:Int,dogTone:Int,onApply:@escaping (PartnerLook)->Void,onSettings:@escaping ()->Void) {
        self.onApply=onApply
        self.onSettings=onSettings
        self.applied=applied
        self.selected=applied
        super.init(frame:NSRect(origin:.zero,size:Self.contentSize))
        refreshHints()
        sync(applied:applied,catTone:catTone,dogTone:dogTone)
    }
    required init?(coder:NSCoder) {nil}
    deinit {timer?.invalidate()}
    override var isFlipped:Bool {true}
    override var acceptsFirstResponder:Bool {true}
    override var isOpaque:Bool {true}
    private var matches:Bool {selected == applied}

    // Only the host confirms an applied appearance. Selecting even a legacy
    // color here never updates live rendering state or user preferences.
    func sync(applied:PartnerLook,catTone:Int,dogTone:Int) {
        self.applied=applied
        slots[6]=6+min(3,max(0,catTone))
        slots[7]=10+min(3,max(0,dogTone))
        select(applied.id)
    }
    private func select(_ id:Int) {
        if id>=6 {slots[id<10 ? 6 : 7]=id}
        if selected.id != id {
            selected=PartnerLook(id)
            preview=nil
            elapsed=0
            failed=false
        }
        changed()
    }
    private func chip(_ index:Int) -> CGRect {
        let t=tile[6+index/4]
        return CGRect(x:t.midX-60+CGFloat(index%4)*30,y:t.maxY-43,width:30,height:30)
    }
    private func rotation(_ delta:CGFloat) {
        let wake=action==5
        if wake {action=0;elapsed=0}
        angle=atan2(sin(angle+delta),cos(angle+delta))
        // Rotation accepts the last completed frame. On a fast trackpad
        // there may be many input samples before the GPU finishes one view.
        if wake {changed()}
        else if window != nil {requestFrame()}
    }
    private func begin(_ p:CGPoint) {
        if let i=colors.indices.first(where:{chip($0).contains(p)}) {select(i+6)}
        else if let i=tile.firstIndex(where:{$0.contains(p)}) {select(slots[i])}
        else if let i=actions.firstIndex(where:{$0.contains(p)}) {
            action=i; elapsed=0; paused=false; changed()
        }
        else if pause.contains(p) {paused.toggle(); changed()}
        else if reset.contains(p) {angle=Art.hero.angle; elapsed=0; changed()}
        else if stage.contains(p) {dragX=p.x}
        else if settings.contains(p) {pressed=settings; needsDisplay=true}
        else if apply.contains(p) && !matches && !failed {pressed=apply; needsDisplay=true}
    }
    private func end(_ p:CGPoint) {
        dragX=nil
        guard let start=pressed else {return}
        pressed=nil
        needsDisplay=true
        guard start.contains(p) else {return}
        if start==apply && !matches && !failed {onApply(selected)}
        if start==settings {onSettings()}
    }

    override func resetCursorRects() {
        addCursorRect(CGRect(x:stage.minX,y:stage.minY+56,width:stage.width,height:stage.height-56),cursor:.openHand)
        for box in tile+actions+[pause,reset,settings,apply] {addCursorRect(box,cursor:.pointingHand)}
    }
    override func mouseDown(with event:NSEvent) {
        window?.makeFirstResponder(self)
        begin(convert(event.locationInWindow,from:nil))
    }
    override func mouseDragged(with event:NSEvent) {
        guard let start=dragX else{return}
        let x=convert(event.locationInWindow,from:nil).x
        rotation((start-x)*0.014)
        dragX=x
    }
    override func mouseUp(with event:NSEvent) {end(convert(event.locationInWindow,from:nil))}
    override func keyDown(with event:NSEvent) {
        guard event.modifierFlags.intersection([.command,.control,.option]).isEmpty else {
            super.keyDown(with:event); return
        }
        if let s=event.charactersIgnoringModifiers,let choice=Int(s),(1...8).contains(choice) {
            select(slots[choice-1]); return
        }
        switch event.keyCode {
        case 49: if !event.isARepeat {paused.toggle();changed()}
        case 123: rotation(0.13)
        case 124: rotation(-0.13)
        case 53: window?.performClose(nil)
        default: super.keyDown(with:event)
        }
    }
    private func pose() -> TigerPose {
        let t=elapsed
        var p=TigerPose(angle:angle,phase:0.12,time:t+0.88)
        switch action {
        case 1,2:
            p.speed=action==1 ? 0.32 : 1
            p.cycleLength=action==1 ? 0.72 : 0.44
            p.phase=(0.12+t/p.cycleLength).truncatingRemainder(dividingBy:1)
        case 3:
            p.paw=2
            p.pounce=min(1,t.truncatingRemainder(dividingBy:1.38)/0.52)
        case 4:
            let u=t.truncatingRemainder(dividingBy:1.58)
            p.roll=u<0.9 ? u/0.9 : 0
            p.rollOrigin=angle
        case 5:
            let u=min(1,t/1.34)
            p.sleep=u*u*(3-2*u)
            p.sleepTime=t
        default: break
        }
        return p
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        let event=NSWindow.didChangeOcclusionStateNotification
        NotificationCenter.default.removeObserver(self,name:event,object:nil)
        guard let window else {return}
        NotificationCenter.default.addObserver(self,selector:#selector(refreshTimer),name:event,object:window)
        previous=CACurrentMediaTime()
        let tick=Timer(timeInterval:1.0/120,repeats:true) { [weak self] _ in self?.updateFrame() }
        RunLoop.main.add(tick,forMode:.common)
        timer=tick
        refreshTimer()
        if thumbs.isEmpty {
            let order=slots+Array(6..<14).filter{!slots.contains($0)}
            for id in order {
                worker.async { [weak self] in
                    let thumb=Art.raster(id,Art.hero,pixels:208)
                    DispatchQueue.main.async { [weak self] in
                        self?.thumbs[id]=thumb
                        self?.needsDisplay=true
                    }
                }
            }
        }
        changed()
    }
    private func changed() {
        revision &+= 1
        needsDisplay=true
        if window != nil {requestFrame()}
    }
    @objc private func refreshTimer() {
        previous=CACurrentMediaTime()
        timer?.fireDate = window?.occlusionState.contains(.visible) == true ? Date() : .distantFuture
    }
    private func updateFrame() {
        let now=CACurrentMediaTime()
        let hz:Double=(action==0 || action==5) ? 24 : 30
        guard now-previous>=0.92/hz else{return}
        defer {previous=now}
        guard !paused,let w=window,w.occlusionState.contains(.visible) else{return}
        elapsed+=min(0.085,now-previous)
        requestFrame()
    }
    // One readback at a time off the event thread. Coalesce new input while
    // waiting and reject outdated frames after a change of look or action.
    private func requestFrame() {
        guard !inFlight else {pending=true;return}
        inFlight=true
        let id=selected.id, stamp=revision, state=pose()
        worker.async { [weak self] in
            let image=Art.raster(id,state,pixels:Art.heroPixels)
            DispatchQueue.main.async { [weak self] in
                guard let self else{return}
                self.inFlight=false
                if self.revision==stamp {
                    self.preview=image
                    self.failed=image==nil
                    self.setNeedsDisplay(self.stage)
                }
                if self.pending {
                    self.pending=false
                    if self.window != nil {self.requestFrame()}
                }
            }
        }
    }

    override func draw(_ dirtyRect:NSRect) {
        guard let c=NSGraphicsContext.current?.cgContext else{return}
        paint(c,dirty:dirtyRect)
    }
    private func paint(_ c:CGContext,dirty:CGRect) {
        c.saveGState()
        c.clip(to:dirty)
        defer {c.restoreGState()}
        c.setFillColor(Art.rgb(Art.paper)); c.fill(dirty)
        if !stage.contains(dirty) {
            header(c)
            for i in tile.indices { card(c,i) }
            actionBar(c)
            confirmation(c)
        }
        if dirty.intersects(stage) { studio(c) }
    }

    private func header(_ c:CGContext) {
        Art.paw(c,41,32)
        Art.label(c,"PawMate",65,32,size:23,weight:.heavy,anchor:0)
        Art.round(c,CGRect(x:181,y:24,width:1,height:17),0.5,0xEADBCD)
        Art.label(c,"爪印伙伴",196,33,size:15,weight:.semibold,color:0x766154,anchor:0)
        Art.label(c,"伙伴图鉴",536,33,size:18,weight:.bold,anchor:0)
        Art.icon(c,"keyboard",636,33,17,Art.muted)
        Art.label(c,"1–8",651,33,size:12,weight:.medium,color:Art.muted,anchor:0)
        let box=settings
        Art.raised(c,box,13,opacity:0.07,spread:5)
        Art.round(c,box,13,pressed==box ? 0xFCE3CF : hot==box ? 0xFFF5E7 : 0xFFFEFC)
        Art.border(c,box,13,hot==box ? 0xF5BC95 : Art.edge)
        Art.icon(c,"slider.horizontal.3",box.minX+21,box.midY,17,0x685041)
        Art.label(c,"桌面设置",box.minX+37,box.midY,size:13.5,weight:.semibold,anchor:0)
    }
    private func card(_ c:CGContext,_ i:Int) {
        let r=tile[i], id=slots[i]
        let current=id==applied.id, chosen=id==selected.id, hovered=hot==r
        let (light,base,accent)=Art.cards[i]
        Art.raised(c,r,18,tint:chosen ? Art.orange : 0x7E5032,
                   opacity:chosen ? 0.17 : hovered ? 0.13 : 0.055,spread:chosen ? 9 : 6)
        Art.gradient(c,r,18,light,base)
        Art.border(c,r,18,chosen ? Art.orange : hovered ? 0xE9AE88 : accent,
                   chosen ? 1.8 : 1,chosen || hovered ? 1 : 0.12)
        if chosen {Art.border(c,r.insetBy(dx:1.8,dy:1.8),16,0xFFFFFF,1,0.9)}
        if current {
            let badge=CGRect(x:r.minX+8,y:r.minY+8,width:38,height:19)
            Art.round(c,badge,9.5,0xFFFFFF)
            c.setFillColor(Art.rgb(Art.active))
            c.fillEllipse(in:CGRect(x:badge.minX+6,y:badge.midY-2.5,width:5,height:5))
            Art.label(c,"桌面",badge.minX+13.5,badge.midY,size:10,weight:.semibold,color:Art.active,anchor:0)
        } else {
            Art.label(c,String(format:"%02d",i+1),r.minX+14,r.minY+18,size:11.5,
                      weight:.semibold,color:accent,anchor:0)
        }
        if chosen {
            let mark=CGRect(x:r.maxX-29,y:r.minY+10,width:19,height:19)
            Art.round(c,mark,9.5,Art.orange)
            Art.icon(c,"checkmark",mark.midX,mark.midY,13,0xFFFFFF)
        }
        if let image=thumbs[id] {
            let side:CGFloat=hovered ? 114 : 110
            let box=CGRect(x:r.midX-side/2,y:r.minY+53-side/2,width:side,height:side)
            Art.image(c,image,box)
        }
        Art.label(c,PartnerLook(id).name,r.midX,r.minY+101,size:14.5,weight:.semibold,
                  color:chosen ? 0xB64515 : Art.ink)
        if i < 6 {return}
        for j in 0..<4 {
            let n=(i-6)*4+j, hit=chip(n)
            let selectedSlot=id==n+6
            let d:CGFloat=hot==hit ? 24 : 22
            let circle=CGRect(x:hit.midX-d/2,y:hit.midY-d/2,width:d,height:d)
            c.setFillColor(Art.rgb(0xFFFFFF));c.fillEllipse(in:circle)
            c.setFillColor(Art.rgb(colors[n]));c.fillEllipse(in:circle.insetBy(dx:3,dy:3))
            c.setStrokeColor(Art.rgb(selectedSlot ? Art.ink : 0x77452B,selectedSlot ? 0.91 : 0.16))
            c.setLineWidth(selectedSlot ? 1.5 : 0.7)
            c.strokeEllipse(in:circle)
        }
    }
    private func actionBar(_ c:CGContext) {
        let bar=CGRect(x:24,y:485,width:490,height:50)
        Art.round(c,bar,16,0xF6EFE6)
        Art.border(c,bar,16,0xEFE5D8)
        for (i,r) in actions.enumerated() {
            let active=action==i, highlight=hot==r
            if active {
                Art.raised(c,r,12,opacity:0.13,spread:5)
                Art.border(c,r,12,0xEDDCCB,0.7)
            } else if highlight {
                Art.round(c,r,12,0xFFFAF2)
            }
            Art.icon(c,Art.signs[i],r.midX-(i==3 ? 21 : 10)-7,r.midY,17,
                     active || highlight ? Art.orange : 0x806653)
            Art.label(c,Art.actions[i],r.midX+11,r.midY,size:13.5,weight:active ? .bold : .medium,
                      color:active ? 0xB64617 : 0x695243)
        }
    }
    private func confirmation(_ c:CGContext) {
        Art.round(c,CGRect(x:24,y:552,width:490,height:1),0.5,0xEFE5D9)
        let plate=CGRect(x:24,y:570,width:53,height:53)
        Art.round(c,plate,17,0xFFF0DB)
        Art.border(c,plate,17,0xF9E1C8)
        if let image=thumbs[applied.id] {
            Art.image(c,image,plate.insetBy(dx:-4,dy:-4))
        }
        c.setFillColor(Art.rgb(Art.active))
        c.fillEllipse(in:CGRect(x:90,y:582,width:7,height:7))
        Art.label(c,"当前桌面",103,585,size:12.5,weight:.medium,color:Art.muted,anchor:0)
        Art.label(c,applied.name,90,608,size:18,weight:.bold,anchor:0)
        let enabled = !matches && !failed
        let down=pressed==apply && enabled
        let box=apply.offsetBy(dx:0,dy:down ? 1 : 0)
        if enabled {
            let hover=hot==apply
            Art.raised(c,box,17,tint:0xDB541C,opacity:down ? 0.11 : 0.23,spread:down ? 5 : 10,lift:3)
            Art.gradient(c,box,17,down ? 0xED5D27 : hover ? 0xFF9255 : 0xFF8447,
                         down ? 0xDC4E19 : hover ? Art.orange : 0xF05A24)
            Art.border(c,box,17,0xDF4F18,1,0.55)
            Art.border(c,box.insetBy(dx:1,dy:1),16,0xFFFFFF,1,0.26)
        } else {
            Art.round(c,box,17,0xFFE9D8)
            Art.border(c,box,17,0xF9DCC4)
        }
        let color=enabled ? 0xFFFFFF : 0xA9512B
        Art.icon(c,matches ? "checkmark.circle.fill" : "display",box.midX-54,box.midY,21,color)
        Art.label(c,matches ? "已应用到桌面" : "应用到桌面",box.midX+15,box.midY,size:16.5,weight:.bold,color:color)
    }

    private func studio(_ c:CGContext) {
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to:stage)
        Art.image(c,backdrop,stage)
        if let image=preview ?? thumbs[selected.id] {
            let side=CGFloat(Art.heroPixels)/Art.scale
            let box=CGRect(x:stage.midX-side/2,y:stage.midY-side/2+11,width:side,height:side)
            Art.image(c,image,box)
        } else {
            Art.label(c,failed ? "暂时无法加载三维模型" : "正在加载…",stage.midX,stage.midY,size:17)
        }
        Art.label(c,selected.name,stage.minX+23,stage.minY+35,size:24,weight:.bold,anchor:0)
        if !matches {
            let tag=CGRect(x:stage.minX+34+CGFloat(selected.name.count)*24,y:stage.minY+24,width:51,height:22)
            Art.round(c,tag,11,0xFFE2C2)
            Art.label(c,"预览中",tag.midX,tag.midY,size:11.5,weight:.semibold,color:0xAB491E)
        }
        for (r,s) in [(reset,"arrow.counterclockwise"),(pause,paused ? "play.fill" : "pause.fill")] {
            let hover=hot==r
            Art.raised(c,r,17,opacity:hover ? 0.14 : 0.07,spread:5)
            Art.round(c,r,17,hover ? 0xFFFFFF : 0xFFFAF1)
            Art.border(c,r,17,hover ? 0xF0B990 : 0xFFFFFF)
            Art.icon(c,s,r.midX,r.midY,r==reset ? 18 : 15,hover ? Art.orange : 0x604633)
        }
        let y=stage.maxY-23
        let hint=action==5 ? "拖动唤醒并旋转" : "左右拖动旋转"
        Art.icon(c,"arrow.left.and.right",stage.midX-CGFloat(hint.count)*6.4-5,y,17,0x956845)
        Art.label(c,hint,stage.midX+13,y,size:12.5,weight:.medium,color:0x8A6042)
    }
}


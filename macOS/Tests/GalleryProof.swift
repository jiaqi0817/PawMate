
import ImageIO
import UniformTypeIdentifiers

@main
private enum GalleryProof {
    static func main() throws {
        _ = NSApplication.shared
        try PartnerGallery.check()
    }
}

private extension PartnerGallery {
    static func check() throws {
        let original=PartnerLook.desktop
        let globalDog=isDog, globalTone=tigerTone
        let host=NSPanel(contentRect:NSRect(origin:.zero,size:contentSize),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        var applies=[Int](), settingsCount=0
        let view=PartnerGallery(applied:PartnerLook(11),catTone:1,dogTone:1,
                                onApply:{applies.append($0.id)},onSettings:{settingsCount+=1})
        host.contentView=view
        func clearQueue() {
            let end=Date().addingTimeInterval(4)
            while (view.inFlight || view.thumbs.count<14) && Date()<end {
                RunLoop.main.run(until:Date().addingTimeInterval(0.005))
            }
            precondition(!host.isVisible && !view.inFlight && !view.failed)
            precondition(view.preview != nil && view.thumbs.count==14)
            precondition(PartnerLook.desktop==original && globalDog==isDog && globalTone==tigerTone)
        }
        func click(_ frame:CGRect) {
            let point=CGPoint(x:frame.midX,y:frame.midY)
            let position=view.convert(point,to:nil)
            func event(_ type:NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with:type,location:position,modifierFlags:[],timestamp:CACurrentMediaTime(),
                                   windowNumber:host.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            }
            // Explicitly call the hidden view. No events are posted to the OS.
            view.mouseDown(with:event(.leftMouseDown))
            view.mouseUp(with:event(.leftMouseUp))
        }
        func capture(_ name:String) throws {
            clearQueue()
            let out=URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(name+".png")
            let bitmap=Art.canvas(contentSize.width,contentSize.height)
            view.paint(bitmap,dirty:view.bounds)
            let target=CGImageDestinationCreateWithURL(out as CFURL,UTType.png.identifier as CFString,1,nil)!
            let opts=[kCGImagePropertyDPIWidth:144,kCGImagePropertyDPIHeight:144] as CFDictionary
            CGImageDestinationAddImage(target,bitmap.makeImage()!,opts)
            precondition(CGImageDestinationFinalize(target))
        }
        // Hovering a card, an action or a coat should never select it.
        func hover(_ frame:CGRect) {
            let p=view.convert(CGPoint(x:frame.midX,y:frame.midY),to:nil)
            let event=NSEvent.mouseEvent(with:.mouseMoved,location:p,modifierFlags:[],timestamp:CACurrentMediaTime(),
                                         windowNumber:host.windowNumber,context:nil,eventNumber:0,clickCount:0,pressure:0)!
            view.mouseMoved(with:event)
        }
        try capture("applied")
        let controls=view.tile+view.actions+[view.reset,view.pause,view.settings,view.apply]
        for rect in controls {
            precondition(view.bounds.contains(rect))
            precondition(controls.filter({$0.intersects(rect)}).count==1)
        }
        for i in 0..<8 {
            let chip=view.chip(i)
            precondition(view.tile[6+i/4].contains(chip))
            hover(chip)
            precondition(view.hot==chip)
        }
        for rect in controls {
            hover(rect)
            if rect==view.apply {precondition(view.hot==nil)}
            else {precondition(view.hot==rect)}
        }
        precondition(view.selected.id==11 && view.action==0 && !view.paused && applies.isEmpty && settingsCount==0)
        click(view.apply)
        precondition(applies.isEmpty)
        click(view.tile[2])
        hover(view.apply)
        precondition(view.hot==view.apply)
        hover(view.stage)
        try capture("preview")
        precondition(view.selected.id==2 && view.applied.id==11)
        view.begin(CGPoint(x:view.apply.midX,y:view.apply.midY));view.end(.zero)
        click(view.settings)
        precondition(applies.isEmpty && settingsCount==1)
        click(view.tile[6]);precondition(view.selected.id==7)
        click(view.tile[7]);precondition(view.selected.id==11)
        click(view.chip(2));try capture("classic")
        var distinct=Set<Data>()
        for id in 0..<14 {
            if id<6 {click(view.tile[id])} else {click(view.chip(id-6))}
            clearQueue()
            distinct.insert(view.preview!.dataProvider!.data! as Data)
            precondition(view.selected==PartnerLook(id) && applies.count==id)
            click(view.apply)
            precondition(applies.count==id+1 && applies.last==id)
            view.sync(applied:PartnerLook(id),catTone:1,dogTone:1)
            precondition(view.matches)
            click(view.apply)
            precondition(applies.count==id+1)
        }
        precondition(distinct.count==14)
        click(view.tile[0])
        for (index,action) in view.actions.enumerated() {
            click(action)
            view.elapsed=[0.0,0.12,0.35,0.17,0.46,2.05][index]
            view.changed()
            clearQueue()
            precondition(index==view.action)
            if index==3 {try capture("pounce")}
            if index==4 {try capture("roll")}
            if index==5 {try capture("sleep")}
        }
        click(view.pause)
        view.rotation(0.52)
        precondition(view.paused && view.action==0 && view.angle != Art.hero.angle)
        click(view.reset)
        precondition(view.angle==Art.hero.angle && view.elapsed==0)
        for _ in 0..<4 {for i in 0...5 {click(view.tile[i])}}
        clearQueue()
        let last=Art.raster(5,view.pose(),pixels:Art.heroPixels)!
        precondition((last.dataProvider!.data! as Data) == (view.preview!.dataProvider!.data! as Data))
        let stamp=view.revision
        let first=view.preview!
        let frameBeforeRotation=view.pose()
        view.rotation(0.2)
        let firstRotation=view.pose()
        for _ in 0..<300 {view.rotation(0.004)}
        precondition(view.revision==stamp && view.inFlight && view.pending)
        precondition(abs(firstRotation.angle-frameBeforeRotation.angle)>0.15)
        clearQueue()
        let latest=Art.raster(5,view.pose(),pixels:Art.heroPixels)!
        precondition((latest.dataProvider!.data! as Data) == (view.preview!.dataProvider!.data! as Data))
        precondition((first.dataProvider!.data! as Data) != (view.preview!.dataProvider!.data! as Data))
        precondition(applies==Array(0..<14) && settingsCount==1)
        precondition(!host.isVisible && !host.isKeyWindow)
        host.contentView=nil
        print("Hidden gallery: 14 unique previews, 14 explicit applies, settings, cancelled release, 6 actions, reset, pause, switching, 301 rotations and isolation passed")
    }
}

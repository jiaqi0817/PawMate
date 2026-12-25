// Concatenated with Control.swift and PartnerGallery.swift only in the test target.
import ImageIO
import UniformTypeIdentifiers
@main
private enum CheckPartnerSwitch {
    static func main() throws {
        _=NSApplication.shared
        let domain="local.wan.PawMate.tests."+UUID().uuidString
        let db=UserDefaults(suiteName:domain)!
        defer { db.removePersistentDomain(forName:domain) }
        let store=PartnerSelection(defaults:db)
        db.set(1,forKey:"partner.cat.tone")
        db.set(3,forKey:"partner.dog.tone")
        db.set(false,forKey:"partner.isDog")
        db.set(105,forKey:"tiger.size")
        db.set(true,forKey:"tiger.sound")
        db.set("future-pet",forKey:"partner.model")
        precondition(store.saved.id==7)
        db.removeObject(forKey:"partner.model")
        let ctl=TigerControls(defaults:db,installStatus:false)
        precondition(PartnerLook.desktop.id==7)
        var changes=0
        ctl.onChange={changes+=1}
        let window=NSPanel(contentRect:NSRect(origin:.zero,size:PartnerGallery.contentSize),
                           styleMask:[.titled,.closable],backing:.buffered,defer:false)
        let view=ctl.partnerBoard()
        window.contentView=view
        let prefs=ctl.makeSettings()
        ctl.settings=prefs
        ctl.updateBadge()
        ctl.refresh(notify:false)
        func click(_ rect:CGRect, cancel:Bool=false) {
            let pt=view.convert(CGPoint(x:rect.midX,y:rect.midY),to:nil)
            func event(_ type:NSEvent.EventType,_ point:CGPoint)->NSEvent {
                NSEvent.mouseEvent(with:type,location:point,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
                    windowNumber:window.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
            }
            view.mouseDown(with:event(.leftMouseDown,pt))
            view.mouseUp(with:event(.leftMouseUp,cancel ? .zero : pt))
        }
        func slot(_ id:Int)->CGRect { id<6 ? view.tile[id] : view.chip(id-6) }
        func waitForPaint() {
            let end=Date().addingTimeInterval(5)
            while (view.inFlight || view.thumbs.count<14) && Date()<end {
                RunLoop.main.run(until:Date().addingTimeInterval(0.01))
            }
            precondition(!view.inFlight && !view.failed && view.preview != nil && view.thumbs.count==14)
        }
        func capture(_ obj:NSView,_ name:String) throws {
            obj.layoutSubtreeIfNeeded()
            let r=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(obj.bounds.width*2),
                          pixelsHigh:Int(obj.bounds.height*2),bitsPerSample:8,samplesPerPixel:4,
                          hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            r.size=obj.bounds.size
            obj.cacheDisplay(in:obj.bounds,to:r)
            try r.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name+".png"))
        }
        let first=store.saved
        let prior=db.persistentDomain(forName:domain)! as NSDictionary
        click(slot(2))
        waitForPaint()
        precondition(view.selected.id==2 && view.applied==first)
        try capture(view,"selected")
        click(view.apply,cancel:true)
        precondition(PartnerLook.desktop==first && changes==0 && prior.isEqual(to:db.persistentDomain(forName:domain)!))
        ctl.sound=false
        ctl.size=82
        ctl.paused=true
        precondition(view.selected.id==2 && view.applied==first)
        ctl.sound=true
        ctl.size=105
        ctl.paused=false
        changes=0
        for id in [2,3,4,5,0,1,6,7,8,9,10,11,12,13,4,7] {
            let before=PartnerLook.desktop,oldChanges=changes
            let beforePrefs=db.persistentDomain(forName:domain)! as NSDictionary
            click(slot(id))
            waitForPaint()
            precondition(changes==oldChanges && PartnerLook.desktop==before && store.saved==before)
            precondition(view.selected.id==id && beforePrefs.isEqual(to:db.persistentDomain(forName:domain)!))
            click(view.apply)
            precondition(changes==oldChanges+1 && view.matches && view.applied.id==id && PartnerLook.desktop.id==id)
            precondition(ctl.nameField.stringValue==PartnerLook.desktop.name)
            precondition(ctl.size==105 && ctl.sound && !ctl.paused)
            precondition(store.saved.id==id && store.dogTone==view.slots[7]-10 && store.catTone==view.slots[6]-6)
            click(view.apply)
            precondition(changes==oldChanges+1)
            waitForPaint()
            if id==2 {
                try capture(view,"confirmed")
                try capture(prefs.contentView!,"settings")
            }
            // Simulate a fresh launch via a new controls object and fresh defaults handle.
            PartnerLook.desktop=PartnerLook((id+5)%14)
            let relaunched=TigerControls(defaults:UserDefaults(suiteName:domain)!,installStatus:false)
            precondition(PartnerLook.desktop.id==id && relaunched.size==ctl.size && relaunched.sound==ctl.sound)
        }
        precondition(!window.isVisible && !prefs.isVisible && store.dogTone==3 && store.catTone==1)
        window.contentView=nil
        print("16 preview → Apply → relaunch cycles, 14 models, separate cat/dog coats, cancelled release, no double commit and unchanged sound, pause and size passed")
    }
}

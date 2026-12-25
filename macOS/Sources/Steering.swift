import Foundation
import CoreGraphics

/// The pet may turn without translating. Only cursor travel pays for changing
/// sides, so a change of heading alone cannot throw the pet around the cursor.
struct Steering {
    private(set) var gap = CGPoint(x:0.55,y:0)
    private(set) var angularVelocity:CGFloat=0
    private(set) var glance:CGFloat=0
    private(set) var bend:CGFloat=0
    private(set) var stepPhase:CGFloat=0
    private var anticipation:CGFloat=0
    private var glanceTimer:CGFloat=0
    private var chooseSide:CGFloat=1
    private var provisional:CGFloat?
    private var wasReversing=false
    private var pathBias:CGFloat=0

    mutating func reset(heading: CGFloat) {
        self = Steering()
        gap = CGPoint(x: 0.55*cos(heading), y: 0.34*sin(heading))
    }

    mutating func land(at offset: CGPoint) {
        gap = offset
        provisional = nil
        pathBias = 0
    }

    private func clamp(_ x:CGFloat,_ lo:CGFloat,_ hi:CGFloat)->CGFloat {min(hi,max(lo,x))}
    private func short(_ x:CGFloat)->CGFloat {atan2(sin(x),cos(x))}
    private func eased(_ x:CGFloat)->CGFloat {
        let t=clamp(x,0,1)
        return t*t*(3-2*t)
    }

    /// Require more evidence for a U-turn than a small course correction.
    /// Leave the anchor in place while accumulating a reversal.
    mutating func accepts(candidate:CGFloat,heading:CGFloat,distance:CGFloat,
                          size:CGFloat,pace:CGFloat,pressed:Bool) -> Bool {
        let arc=short(candidate-heading)
        let limit=min(16,max(8.5,0.135*size))
        let reverse=eased((abs(arc)-1.55)/1.16)
        let required=limit*reverse*(1-0.68*eased((pace/size-0.85)/2.5))
        if !pressed && distance<required {
            let side:CGFloat = abs(arc)>2.72 ? (cos(heading)>=0 ? 1:-1) : (arc>0 ? 1:-1)
            anticipation=side*(0.13+0.29*min(1,distance/limit))
            glanceTimer=0.13
            provisional=candidate
            return false
        }
        provisional=nil
        glanceTimer=0
        return true
    }

    /// Acceleration and braking are integrated in angular space. At a 180°
    /// turn choose one arc and stick to it even if the hand trembles a bit.
    mutating func rotate(from heading:CGFloat,toward target:CGFloat,dt:CGFloat,
                         pace:CGFloat,freedom:CGFloat,contact:CGFloat,dragging:Bool, exchanging:Bool=false)->CGFloat {
        let raw=short(target+pathBias*freedom*(1-contact)-heading)
        var angle=raw
        if abs(raw)>2.72 {
            if !wasReversing {
                if abs(angularVelocity)>2.0 { chooseSide=angularVelocity>0 ? 1:-1 }
                else if abs(raw)>2.98 { chooseSide=cos(heading)>=0 ? 1:-1 }
                else { chooseSide=raw>0 ? 1:-1 }
            }
            if raw*chooseSide<0 {angle=raw+2*CGFloat.pi*chooseSide}
            wasReversing=true
        } else {wasReversing=false}
        let fast=eased((pace-0.85)/3.7)
        let touch=dragging ? 1:contact
        let cap = exchanging ? 10.8 + 1.6*fast : (10.8+4.9*fast)*(1-touch)+28*touch
        let frequency = exchanging ? 19 : (17.5+7.2*fast)*(1-touch)+46*touch
        let desired=clamp(angle*frequency,-cap,cap)
        let rate: CGFloat = exchanging ? 35 : dragging ? 76 : 24+8*fast+20*touch
        let gain=1-exp(-dt*rate)
        angularVelocity+=(desired-angularVelocity)*gain
        if abs(angle)<0.065 && angularVelocity*angle<=0 {angularVelocity*=exp(-dt*50)}
        var change=angularVelocity*dt*freedom
        if change*angle>=0 && abs(change)>=abs(angle) {
            change=angle;angularVelocity=0
        }
        if freedom<0.01 { angularVelocity=0 }
        if abs(change)<0.00005 && abs(angle)<0.0001 {
            change=angle;angularVelocity=0
        }
        if glanceTimer>0 {
            glanceTimer-=dt
            if glanceTimer<=0 {provisional=nil}
        } else {anticipation*=exp(-dt*10)}
        let lead=clamp(angle*0.38+angularVelocity*0.009+anticipation,-0.54,0.54)
        glance+=(lead*(1-touch)*freedom-glance)*(1-exp(-dt*22))
        let flex=clamp(angularVelocity/9.8,-1,1)*(1-touch)*freedom
        bend+=(flex-bend)*(1-exp(-dt*23))
        let pivot=1-eased((pace-0.42)/1.95)
        stepPhase=(stepPhase+abs(change)*0.264*pivot*(1-touch)).truncatingRemainder(dividingBy:1)
        return short(heading+change)
    }

    /// Pointer coordinates and gap coordinates both have positive y down.
    /// Change the gap along the chord between old and new offsets, never
    /// along a full semicircle. A fixed pointer cannot increase this budget.
    mutating func track(dx:CGFloat,dy:CGFloat,size:CGFloat,direction:CGFloat,angle:CGFloat,
                        contact:CGFloat,dt:CGFloat,dragging:Bool) -> CGPoint {
        let course=provisional ?? direction
        let gx=0.55*cos(course), gy=0.34*sin(course)
        let tx=gx-gap.x,ty=gy-gap.y
        let remaining=hypot(tx,ty)
        let oldGap=gap
        if remaining>0.00001 {
            let along=max(0,(dx*tx+dy*ty)/remaining)/size
            let travel=hypot(dx,dy)/size
            let amount=min(remaining, min(0.88*travel,0.80*along+0.14*travel))
            gap.x+=tx*amount/remaining
            gap.y+=ty*amount/remaining
        }
        let mx=dx-size*(gap.x-oldGap.x), my=dy-size*(gap.y-oldGap.y)
        let translating=hypot(mx,my)>max(0.12,dt*size*0.10)
        // A right-angle bend rounds the path of the body. Keep its paws
        // aligned with this chord, while its head anticipates the exit.
        let bias=short(atan2(my,mx)-direction)
        let correct=translating && abs(bias)<1.06 && provisional==nil && contact<0.1
        pathBias+=((correct ? bias*0.93:0)-pathBias)*(1-exp(-dt*19))
        let contactX=cos(angle)*0.445
        if contact>0.001 {
            let blend=1-exp(-dt*contact*(dragging ? 32:15))
            gap.x+=(contactX-gap.x)*blend
            gap.y*=1-blend
        }
        return CGPoint(x:gap.x+(contactX-gap.x)*contact, y:gap.y*(1-contact))
    }
}

/// Keep the point being pushed on the same side for small corrections. Measure
/// the reversal from the furthest point of the stroke instead of a per-frame dx.
struct DragMotion {
    private var extreme: CGFloat = 0
    private var began: Double?
    private var desired: CGFloat = 1
    private(set) var established = false
    private(set) var released = false
    var lastCross: CGFloat = 0
    var landing: CGPoint?

    mutating func press(x: CGFloat, side: CGFloat) {
        self = DragMotion()
        extreme = x
        desired = side
    }

    mutating func choose(x: CGFloat, now: Double, size: CGFloat, side: CGFloat,
                         left: CGFloat, right: CGFloat) -> CGFloat {
        if began == nil { began = now }
        established = now - (began ?? now) >= 0.12
        let change = (x - extreme) * desired
        let threshold = established ? max(11, min(22, size * 0.15)) : 3
        if change > 0 {
            extreme = x
        } else if change <= -threshold {
            desired = -desired
            extreme = x
        }
        // Keep the last valid side until the entire pet can fit again.
        if left < 0.99 { return -1 }
        if right < 0.99 { return 1 }
        if (desired > 0 ? left : right) < 1.18 { return side }
        return desired
    }

    mutating func release() -> CGPoint? {
        guard let offset = landing else { return nil }
        released = true
        landing = nil
        return offset
    }
}

/// Both click styles begin with the same weight transfer. Continue it through
/// the second press, then hand off to the tap, pounce or drag without a reset.
struct PressMotion {
    struct Sample {
        var dip: CGFloat = 0
        var gather: CGFloat = 0
    }

    private var start: Double?
    private var end: Double?
    private var origin = Sample()
    private var current = Sample()

    mutating func sample(at now: Double, pressedAt: Double?, interval: Double) -> Sample {
        func smooth(_ t: Double) -> CGFloat {
            let u = CGFloat(min(1, max(0, t)))
            return u*u*(3-2*u)
        }
        if let pressedAt {
            if start == nil {
                start = pressedAt
                end = nil
                origin = current
            }
            let t = now - (start ?? now)
            // Dip quickly, then gather both wrists together. Keep the last
            // bit of follow-through moving even for slower double clicks.
            let lift = 0.76*smooth((t-0.038)/0.16) + 0.24*smooth((t-0.17)/max(0.10, interval-0.17))
            current.dip = origin.dip + (1-origin.dip)*smooth(t/0.068) - 0.52*smooth((t-0.068)/0.155)
            current.gather = origin.gather + (1-origin.gather)*lift
        } else if start != nil || end != nil {
            if end == nil {
                end = now
                start = nil
                origin = current
            }
            let weight = 1 - smooth((now - (end ?? now))/0.092)
            current = Sample(dip: origin.dip*weight, gather: origin.gather*weight)
            if weight == 0 { end = nil }
        }
        return current
    }
}

/// Start on mouse-down, with no classification timer ahead of the stroke.
/// A held button keeps the paw down until the hand actually lets go.
struct TapMotion {
    private var origin: CGFloat = 0
    private var release: Double = 0
    private var start: Double?
    private(set) var value: CGFloat = 0
    private var extensionTime = 0.12
    private var retractingSince: Double?
    private var impactPending = false
    private var joining = false

    mutating func press(at now: Double, primary: Bool = false) {
        origin = value
        start = now
        joining = false
        retractingSince = nil
        impactPending = primary
        extensionTime = primary ? 0.115 : 0.12
        release = now + (primary ? 0.23 : 0.17)
    }

    // Keep the last displayed position, even if the hand was already
    // withdrawing. The two-paw lift takes over from here on mouse-up.
    mutating func join() {
        joining = true
        impactPending = false
    }

    mutating func retract(at now: Double) {
        joining = false
        guard start != nil, retractingSince == nil else { return }
        impactPending = false
        origin = value
        retractingSince = now
    }

    mutating func takeImpact(at now: Double) -> Bool {
        // An already extended wrist is not a new contact. Wait for this
        // stroke to land, including when polling precedes the event monitor.
        guard impactPending, let start, now-start >= 0.094, value >= 0.94 else { return false }
        impactPending = false
        return true
    }

    mutating func sample(at now: Double, held: Bool) -> CGFloat {
        guard let start else { return 0 }
        if joining { return value }
        func ease(_ f: Double) -> CGFloat {
            let x = max(0, min(1, f))
            return CGFloat(x*x*(3-2*x))
        }
        if let retractingSince {
            value = origin * (1 - ease((now-retractingSince)/0.085))
            if value == 0 { self = TapMotion() }
            return value
        }
        let age = now - start
        if held { release = max(release, now) }
        let dip = origin * 0.32 * ease(age/0.052) * (1-ease((age-0.052)/0.068))
        value = (origin + (1-origin)*ease(age/extensionTime) - dip) * (1-ease((now-release)/0.25))
        return value
    }
}

/// Wake according to elapsed time since input, never the previous idle frame's duration.
struct WakeMotion {
    private var since: Double?
    private var initial: CGFloat = 0
    mutating func sample(now: Double, current: CGFloat, goal: CGFloat, dt: CGFloat) -> CGFloat {
        if goal >= current {
            since = nil
            let result = current + (goal - current)*(1-exp(-dt*22))
            return result > 0.999 ? 1 : result
        }
        if since == nil { since = now; initial = current }
        let f = CGFloat(min(1, max(0, (now-(since ?? now))/0.18)))
        return initial * (1-f*f*(3-2*f))
    }
}

/// A primary double click plays the full stroke even between two display ticks.
/// Another double click can queue one more cycle without resetting the lift.
struct PounceMotion {
    static let duration = 0.52
    static let contact = 0.32
    private var start: Double?
    private var stopped: Double?
    private var queued = false
    private var sounded = false
    private var leadReach: CGFloat = 0
    var isActive: Bool { start != nil }
    // Do not rise to the text-clearance position between two queued strikes.
    var holdsPosition: Bool { isActive && queued }
    struct Sample {
        var phase: CGFloat = 0
        var weight: CGFloat = 0
        var approach: CGFloat = 0
        var lead: CGFloat = 0
        var impact = false
    }
    mutating func press(at now: Double, delay: Double, reach: CGFloat = 0, sounded: Bool = false) {
        if let start, stopped == nil, now < start + Self.duration {
            queued = true
            return
        }
        self = PounceMotion()
        start = now + delay
        leadReach = reach
        self.sounded = sounded
    }
    mutating func interrupt(at now: Double) {
        queued = false
        if start != nil && stopped == nil { stopped = now }
    }
    mutating func sample(at now: Double) -> Sample {
        guard var first = start else { return Sample() }
        func ease(_ x: Double) -> CGFloat {
            let z = CGFloat(min(1, max(0,x)))
            return z*z*(3-2*z)
        }
        if queued && now >= first + Self.duration {
            first += Self.duration
            self = PounceMotion()
            start = first
        }
        let weight = stopped.map { 1-ease((now-$0)/0.095) } ?? 1
        let u = ((stopped ?? now) - first) / Self.duration
        guard weight > 0, u < 1 else { self = PounceMotion(); return Sample() }
        guard u >= 0 else { return Sample(lead: leadReach*weight) }
        let contact = !sounded && stopped == nil && u >= Self.contact && u < 0.58
        if contact { sounded = true }
        let approach = ease(u/0.21) * (1-ease((u-0.57)/0.40)) * weight
        // Keep the lead wrist forward until the shared raised pose dominates.
        let lead = leadReach * (1 - ease((u-0.14)/0.08)) * weight
        return Sample(phase: CGFloat(u), weight: weight, approach: approach, lead: lead, impact: contact)
    }
}

import Foundation
import CoreGraphics

/// Distance in panel widths, time in seconds. The walking feet and trajectory
/// use the same distance per cycle. A slow tracking gesture therefore advances
/// the feet only by the distance covered, including very small movements.
struct StrideClock {
    private(set) var phase: CGFloat = 0
    private(set) var intensity: CGFloat = 0
    private(set) var cycleLength: CGFloat = 0.50
    private(set) var tail: CGFloat = 0
    private(set) var pace: CGFloat = 0
    private var filtered = CGPoint.zero
    private var quiet: CGFloat = 1
    private var lastTarget: CGFloat = 0
    private var cadence: CGFloat = 0
    private var slowDrive: CGFloat = 0
    private(set) var settle: CGFloat = 0
    private(set) var followThrough: CGFloat = 0

    private func ease(_ x:CGFloat)->CGFloat {
        let t=max(0,min(1,x))
        return t*t*(3-2*t)
    }

    mutating func advance(dx:CGFloat, dy:CGFloat, size:CGFloat, dt:CGFloat, weight:CGFloat=1) {
        guard dt>0 && size>0 else { return }
        let nx=dx/size*weight, ny=dy/size*weight
        let distance=hypot(nx,ny)
        let smoothing=1-exp(-dt*29)
        filtered.x+=(nx/dt-filtered.x)*smoothing
        filtered.y+=(ny/dt-filtered.y)*smoothing
        pace=hypot(filtered.x,filtered.y)
        // Ignore sub-pixel alternating corrections. Keep a partly completed
        // step through the gaps between slow trackpad events.
        if pace>0.019 && distance/dt>0.011 {
            quiet=0
            let walk=min(0.395,0.13+0.216*pace)
            let gallop=ease((pace-1.02)/1.55)
            lastTarget=walk+(1-walk)*gallop
        } else {quiet+=dt}
        let goal=quiet<0.054 ? lastTarget:0
        intensity+=(goal-intensity)*(1-exp(-dt*(goal>intensity ? 26:18)))
        if goal==0 && intensity<0.008 {intensity=0}
        let run=ease((intensity-0.36)/0.60)
        let desired=0.30+0.20*ease((pace-0.04)/0.65)
        if quiet==0 {
            cycleLength+=(desired-cycleLength)*(1-exp(-dt*17))
        }
        // Integrate cadence over the display interval. Even sparse trackpad
        // reports contribute a continuous step, and airborne feet finish landing.
        let runHz=2.27+0.71*(1-exp(-max(0,pace-2.45)*0.30))
        let walkHz=min(2.40, pace/cycleLength)
        let requested = intensity>0 ? walkHz*(1-run)+run*runHz : 0
        let gain: CGFloat = 38
        let previousRate = cadence
        cadence += (requested-cadence)*(1-exp(-gain*dt))
        let advance = requested*dt+(previousRate-cadence)/gain
        if cadence<0.0005 && intensity==0 { cadence=0 }
        if previousRate>0 || cadence>0 {
            phase=(phase + max(0,min(advance,3*dt))).truncatingRemainder(dividingBy:1)
        }
        // Chest reacts to the change in speed first, ears and tail follow.
        let drive=min(1,pace/2.55)
        slowDrive += (drive-slowDrive)*(1-exp(-dt*9.8))
        let impulse = min(1,max(-1,1.67*(slowDrive-drive)))
        settle += (impulse-settle)*(1-exp(-dt*29))
        followThrough += (settle-followThrough)*(1-exp(-dt*13))
        // A tail takes longer to rise after braking than it takes to stream back.
        tail+=(run-tail)*(1-exp(-dt*(run>tail ? 13:7.5)))
        if tail<0.001 {tail=0}
    }
}

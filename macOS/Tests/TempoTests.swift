import Foundation
@main struct TempoTests {
    static func main() {
        for hz:CGFloat in [30,60,120,144] {
            var s=StrideClock()
            let dt=1.0/hz
            var maxDelta:CGFloat=0, peakDrop:CGFloat=0
            var last:CGFloat=0
            for frame in 0..<Int(2*hz) {
                let fast=frame<Int(hz)
                let p=s.phase
                s.advance(dx:fast ? 430*dt:0, dy:0, size:105, dt:dt)
                let rate=(s.phase-p+(s.phase<p ? 1:0))*hz
                peakDrop=max(peakDrop,last-rate)
                last=rate
                maxDelta=max(maxDelta,rate)
            }
            print("stop",Int(hz),"peak drop",peakDrop,"Hz, final",last)
            if !CommandLine.arguments.contains("--baseline") {
                precondition(maxDelta<3.01 && last==0)
                precondition(peakDrop < 37*dt)
            }
        }
        // Ten points per second, sampled in 0.5pt pulses.
        var c = StrideClock(), v=[CGFloat]()
        let hz:CGFloat=120
        for i in 0..<720 {
            let phase=c.phase
            c.advance(dx:i%6==0 ? 0.5 : 0,dy:0,size:105,dt:1/hz)
            if i>=240 {v.append((c.phase-phase+(c.phase<phase ? 1:0))*hz)}
        }
        let mean=v.reduce(0,+)/CGFloat(v.count)
        print("pulsed movement: cadence range",v.min()!,v.max()!,"mean",mean)
        if !CommandLine.arguments.contains("--baseline") {
            precondition(v.max()! - v.min()! < 0.65 && mean>0.26 && mean<0.33)
        }
    }
}

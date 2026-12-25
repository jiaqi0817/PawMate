import Foundation
@main struct CheckStride {
    static func main(){
        for fps in [30,60,90,120,144] {
            for sz:CGFloat in [36,58,105] {
                let dt:CGFloat=1/CGFloat(fps)
                var s=StrideClock(),phases=[CGFloat]()
                for rate:CGFloat in [0.06,0.2,0.4,0.694444,1.10,2.8,7.5] {
                    var turns:CGFloat=0
                    for i in 0..<(fps*3) {
                        let last=s.phase
                        s.advance(dx:rate*sz*dt,dy:0,size:sz,dt:dt)
                        let delta=s.phase-last+(s.phase<last ? 1:0)
                        precondition(delta < 3.01*dt && delta>=0)
                        if i>=fps*2 { turns+=delta }
                    }
                    if rate<1.11 {
                        precondition(abs(turns*s.cycleLength-rate)<0.005)
                        precondition(s.intensity>0.12 && s.intensity<0.4 && s.tail<0.03)
                    } else { precondition(s.intensity>0.95 && s.tail>0.97) }
                    phases.append(turns)
                }
                for i in 1..<phases.count {precondition(phases[i]>phases[i-1])}
                if sz==105 && fps==60 { print("cycles per second",phases) }
                for _ in 0..<fps { s.advance(dx:0,dy:0,size:sz,dt:dt) }
                precondition(s.intensity==0 && s.tail<0.02)
                let phase=s.phase
                for _ in 0..<fps { s.advance(dx:0,dy:0,size:sz,dt:dt) }
                precondition(s.phase==phase)
            }
        }
        print("Distance, speed transitions, tail and stop verified at 5 frame rates × 3 sizes")
    }
}

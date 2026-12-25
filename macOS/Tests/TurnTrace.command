#!/bin/zsh
# Run ./Tests/TurnTrace.command oldtrace before a change, then ./Tests/TurnTrace.command newtrace.
# The JSON snapshots stay under .build/turn. No NSApplication, mouse, or defaults access.
set -eu
cd "${0:A:h:h}"
python3 - "$@" <<'PY'
import json, math, os, re, subprocess, sys
from pathlib import Path

label=sys.argv[1] if len(sys.argv)>1 else 'newtrace'
if not re.fullmatch('[A-Za-z0-9_-]+',label):
    raise SystemExit("Pass a simple trace name, e.g. newtrace")
src=Path(os.environ.get("TURN_SOURCE","Sources"))
work=Path('.build/turn')
work.mkdir(exist_ok=True,parents=True)
dest=work/(label+'.json')
if label=='oldtrace' and dest.exists():
    raise SystemExit("Baseline exists. Choose a new label to avoid replacing it.")
main=(src/'main.swift').read_text()
tiger=(src/'Tiger.swift').read_text()

def section(text,start,end):
    i=text.index(start)
    j=text.index(end,i+len(start))
    return text[i:j]

# Use real model fields, setup, button logic and advance(). Substitute only UI
# dependencies in a temporary translation unit. Keep changes outside Sources/.
code='''import AppKit
import QuartzCore
struct VirtualScreen {
    static let main: VirtualScreen? = VirtualScreen()
    static let screens = [VirtualScreen()]
    let frame = CGRect(x:0, y:0, width:1920, height:1080)
    let backingScaleFactor: CGFloat = 2
}
final class TigerPanel {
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
    func play(_ name: String) { fatalError("Unexpected sound") }
}
struct Record: Codable {
    let scene: String
    let frame: Int
    let mouse, center: CGPoint
    let angle, speed, phase, time, tailPace, tailYaw, cycleLength: CGFloat
    let headLead, steer, pivot: CGFloat
}
'''
code+=section(tiger,'struct PawContact','private typealias Pt')
code+=section(main,'private struct TypingGuard','private final class TigerPanel')
code+='private final class Trace {\n'
code+=section(main,'    private var controls:', '    func applicationDidFinishLaunching')
code+='''    init(_ initial: CGPoint) {
        controls = TigerControls()
        panel = TigerPanel()
'''
setup=section(main,'        lastTick = CACurrentMediaTime()', '        let mask:')
code+=setup.replace('CACurrentMediaTime()', '20').replace('NSEvent.mouseLocation','initial')
code+='    }\n'
code+=section(main,'    private func beginPress(', '    private func handle(')
code+=section(main,'    private func advance(', '\n}\n\nif CommandLine.arguments.contains("--proof")')
code+='''
    func step(_ scene:String, _ frame:Int, _ mouse:CGPoint) -> Record {
        advance(now:20 + Double(frame)/60, mouse:mouse, buttons:0)
        guard let p = portrait.pose else { fatalError("Missing pose") }
        return Record(scene:scene, frame:frame, mouse:mouse, center:center,
                      angle:p.angle, speed:p.speed, phase:p.phase, time:p.time,
                      tailPace:p.tailPace ?? p.speed, tailYaw:p.tailYaw ?? cos(p.angle),
                      cycleLength:p.cycleLength,headLead:p.headLead,steer:p.steer,pivot:p.pivot)
    }
}

func point(_ scene:String,_ f:Int) -> CGPoint {
    // Mouse reaches (960,540) in AppKit coordinates at f=60. The stroke
    // after the corner always ends by f=150 so we capture braking, too.
    let t = CGFloat(f-60)/60
    let speed: CGFloat = scene=="fast" ? 630 : scene=="corner" ? 120 : 60
    if t <= 0 {return CGPoint(x:960+t*speed,y:540)}
    switch scene {
    case "micro": return CGPoint(x:960-min(8,t*48),y:540)
    case "reverse": return CGPoint(x:960-speed*min(t,1.5),y:540)
    case "corner": return CGPoint(x:960,y:540-speed*min(t,1.5))
    default:
        let dx = t <= 0.5 ? -t : (t <= 1 ? t-1 : 1-min(t,1.5))
        return CGPoint(x:960+speed*dx,y:540)
    }
}
var records=[Record]()
for scene in ["micro","reverse","corner","fast"] {
    let trace = Trace(point(scene,0))
    for f in 0..<180 { records.append(trace.step(scene,f,point(scene,f))) }
}
let encoder=JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(records).write(to:URL(fileURLWithPath:CommandLine.arguments[1]),options:.atomic)
'''
if 'mutating func perform(at' in (src/'ScrollRoll.swift').read_text() and (src/'Steering.swift').exists():
    code=code.replace('    func step(_ scene:', '    func trick() { roll.perform(at: 20.0) }\n    func step(_ scene:')
    code=code.replace('let encoder=JSONEncoder()', """
let origin=CGPoint(x:960,y:540)
private let afterRoll=Trace(origin)
afterRoll.trick()
var previous=origin
var highest:CGFloat=0
var finalAngle:CGFloat=0
for f in 0..<180 {
    let p=CGPoint(x:origin.x-CGFloat(max(0,min(90,f-54))), y:origin.y)
    let sample=afterRoll.step("roll",f,p)
    if f>0 { precondition(hypot(sample.center.x-previous.x,sample.center.y-previous.y)<1.5) }
    precondition(abs(sample.center.y-563.1)<0.1)
    previous=sample.center
    highest=max(highest, sample.rollCheck)
    finalAngle=sample.angle
    if f>=55 { precondition(sample.rollCheck==0) }
}
precondition(highest>0.96 && cos(finalAngle) < -0.98)
print("Turn after roll: playback, landing, side drift and heading passed")
let encoder=JSONEncoder()
""").replace('    let headLead, steer, pivot: CGFloat','    let headLead, steer, pivot: CGFloat\n    let rollCheck: CGFloat').replace('pivot:p.pivot)', 'pivot:p.pivot,rollCheck:p.roll)')
if 'var headLead:' not in tiger:
    code=code.replace('headLead:p.headLead,steer:p.steer,pivot:p.pivot','headLead:0,steer:0,pivot:0')
code=code.replace('NSScreen','VirtualScreen')
assert not any(x in code for x in ['NSApplication','NSEvent.','UserDefaults','CGEvent','CACurrentMediaTime()'])
unit=work/(label+'-unit')
unit.mkdir(exist_ok=True)
(unit/'main.swift').write_text(code)
deps=[str(src/name) for name in ('ScrollRoll.swift','Stride.swift','Steering.swift','FileDrag.swift') if (src/name).exists()]
exe=unit/'simulate'
subprocess.run(['swiftc','-O','-swift-version','5',*deps,str(unit/'main.swift'),'-o',str(exe)],check=True)
subprocess.run([str(exe),str(dest)],check=True)

def measure(rows):
    assert len(rows)==180 and rows[60]['mouse']==[960,540]
    focus=rows[60:]
    # Heading in flipped view axes -> positive-y-up world direction.
    stats=dict(mouse=0.0, center=0.0, lateral=0.0, backward=0.0,
               maxStep=0.0, maxYaw=0.0, peakSpeed=0.0, excursion=0.0)
    for a,b in zip(focus,focus[1:]):
        dx,dy=(j-i for i,j in zip(a['center'],b['center']))
        step=math.hypot(dx,dy)
        angle=b['angle']
        stats['mouse']+=math.dist(a['mouse'],b['mouse'])
        stats['center']+=step
        stats['lateral']+=abs(dx*math.sin(angle)+dy*math.cos(angle))
        stats['backward']+=max(0.0,dy*math.sin(angle)-dx*math.cos(angle))
        stats['maxStep']=max(stats['maxStep'],step)
        stats['maxYaw']=max(stats['maxYaw'],abs(math.degrees(math.remainder(angle-a['angle'],2*math.pi))))
        stats['peakSpeed']=max(stats['peakSpeed'],b['speed'])
        stats['excursion']=max(stats['excursion'],math.dist(b['center'],focus[0]['center']))
    return stats

def metrics(rows):
    return {scene:measure([row for row in rows if row['scene']==scene]) for scene in ('micro','reverse','corner','fast')}

rows=json.loads(dest.read_text())
stats=metrics(rows)
if label=='newtrace':
    assert stats['micro']['excursion']<6 and stats['micro']['maxYaw']<1
    assert stats['reverse']['lateral']<8 and stats['reverse']['maxStep']<1.5
    assert stats['corner']['lateral']<25 and stats['fast']['lateral']<45
    assert max(v['maxYaw'] for v in stats.values())<18
(work/(label+'-metrics.json')).write_text(json.dumps(stats,indent=2)+'\n')
baseline=work/'oldtrace.json'
prior=None
if label!='oldtrace' and baseline.exists():
    old=json.loads(baseline.read_text())
    assert [(r['scene'],r['frame'],r['mouse']) for r in old]==[(r['scene'],r['frame'],r['mouse']) for r in rows]
    prior=metrics(old)
print(dest, '105pt 60 Hz | frame 60...179 | lengths in pt, maxYaw in degrees/frame, peakSpeed normalized')
for scene,values in stats.items():
    print(f'{scene:8s}', ' '.join(f'{k}={v:.3f}' for k,v in values.items()))
    if prior:
        print('  delta ', ' '.join(f'{k}={v-prior[scene][k]:+.3f}' for k,v in values.items() if k!='mouse'))
PY

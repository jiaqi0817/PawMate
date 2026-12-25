#!/bin/zsh
# Run ./Tests/InteractionTrace.command baseline once. Re-run without arguments for current.
# Set INTERACTION_VERIFY=1 to enforce motion limits after the fix.
# The JSON snapshots stay under .build/interaction. No NSApplication, mouse, or defaults access.
set -eu
cd "${0:A:h:h}"
python3 - "$@" <<'PY'
import json, math, os, re, subprocess, sys
from pathlib import Path

label=sys.argv[1] if len(sys.argv)>1 else 'current'
if not re.fullmatch('[A-Za-z0-9_-]+',label):
    raise SystemExit("Pass a simple trace name, e.g. current")
src=Path(os.environ.get("INTERACTION_SOURCE","Sources"))
work=Path('.build/interaction')
work.mkdir(exist_ok=True,parents=True)
dest=work/(label+'.json')
if label=='baseline' and dest.exists():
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
    var level = NSWindow.Level.statusBar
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
    let frame, hz: Int
    let hit, assist, roll, tuck, sleep: CGFloat
    let dragging, down: Bool
    let paw: Int
    let panelCenter: CGPoint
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
# Keep the real simulated icon branch in sample() and bypass keyboard/OS state.
code+=section(main, '    private func sample(', '        if privacy.hide(')
code+='        advance(now:now, mouse:mouse, buttons:buttons)\n    }\n'
code+=section(main,'    private func advance(', '\n}\n\nif CommandLine.arguments.contains("--proof")')
code+='''
    func step(_ scene:String, _ f:Int, _ hz:Int, _ point:CGPoint, _ down: Bool) -> Record {
        sample(now:20+Double(f)/Double(hz),mouse:point,buttons:down ? 1:0,idle:90,previewIcon:64)
        guard let p=portrait.pose else {fatalError("missing pose")}
        return Record(scene:scene,frame:f,hz:hz,hit:p.hit,assist:p.assist ?? 0,roll:p.roll,tuck:p.tuck ?? 0,
                      sleep:p.sleep,dragging:p.dragging,down:down,paw:p.paw,
                      panelCenter:CGPoint(x:panel.frame.midX,y:panel.frame.midY),
                      mouse:point,center:center,angle:p.angle,speed:p.speed,phase:p.phase,time:p.time,
                      tailPace:p.tailPace ?? p.speed,tailYaw:p.tailYaw ?? cos(p.angle),
                      cycleLength:p.cycleLength,headLead:p.headLead,steer:p.steer,pivot:p.pivot)
    }
}
func path(_ scene:String,_ f:Int,_ hz:Int) -> (CGPoint,Bool) {
    let t=CGFloat(f)/CGFloat(hz)
    // All gestures start at .2s. Drag at 180 pt/s; x=960 at the reversal.
    let base:CGFloat=960 - 180*max(0,1-max(0.2,t))
    var x:CGFloat
    switch scene {
    case "swap":
        x=base-180*min(1,max(0,t-1))+180*max(0,t-2)
    case "tiny":
        x=base-min(6,max(0,t-1)*36)
    case "drop":
        // Let the pet settle fully while held. Release at 1.4s, then resume at 2s.
        x=base+60*max(0,t-2)
    case "left": x=6+min(300,max(0,t-0.2)*180)
    case "right": x=1914-min(300,max(0,t-0.2)*180)
    default: fatalError("unknown")
    }
    return (CGPoint(x:x,y:540),t>=0.2 && (scene != "drop" || t<1.4))
}
var rows=[Record]()
for hz in [30,60,120] {
    for name in ["swap","tiny","drop","left","right"] {
        let trace=Trace(path(name,0,hz).0)
        for f in 0...3*hz {
            let (point,down)=path(name,f,hz)
            rows.append(trace.step(name,f,hz,point,down))
        }
    }
}
let encoder=JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(rows).write(to:URL(fileURLWithPath:CommandLine.arguments[1]),options:.atomic)
'''
code=code.replace('NSScreen','VirtualScreen')
assert not any(x in code for x in ['NSApplication','NSEvent.','UserDefaults','CGEvent','CACurrentMediaTime()'])
unit=work/(label+'-unit')
unit.mkdir(exist_ok=True)
(unit/'main.swift').write_text(code)
# Compile just the motion dependencies. The gallery, selection and menu use
# AppKit and real preferences, and must never participate in this replay.
deps = [str(src/name) for name in ('FileDrag.swift','ScrollRoll.swift','Steering.swift','Stride.swift')
        if 'INTERACTION_SOURCE' not in os.environ or (src/name).is_file()]
exe=unit/'simulate'
subprocess.run(['swiftc','-swift-version','5',*deps,str(unit/'main.swift'),'-o',str(exe)],check=True)
subprocess.run([str(exe),str(dest)],check=True)
def measure(rows):
    hz=rows[0]['hz']
    def dist(i,key='center'): return math.dist(rows[i][key],rows[i-1][key])
    def angle(i): return abs(math.degrees(math.remainder(rows[i]['angle']-rows[i-1]['angle'],math.tau)))
    which=range(1,len(rows))
    peak=max(which,key=dist)
    # Count actual side exchanges with a small neutral band around the cursor.
    sideChanges=0
    previousSide=0
    for r in rows:
        x=r['mouse'][0]-r['center'][0]
        if abs(x)<8: continue
        side=1 if x>0 else -1
        if side*previousSide<0: sideChanges+=1
        previousSide=side
    lastGap=rows[-1]['mouse'][0]-rows[-1]['center'][0]
    return dict(peak=dist(peak),pt_s=dist(peak)*hz,at=rows[peak]['frame']/hz,angle=max(map(angle,which)),
                body=sum(map(dist,which)),mouse=sum(dist(i,'mouse') for i in which),
                maxOffset=max(math.dist(r['center'],rows[0]['center']) for r in rows),peakSpeed=max(r['speed'] for r in rows),changes=sideChanges,finalGap=lastGap)
windows=[('swap',1,1.95),('swap',2,3),('tiny',1,2),('drop',1.4,2),('drop',2,3),('left',.65,2),('right',.65,2)]
def metrics(allrows):
    result={}
    for hz in [30,60,120]:
        for name,lo,hi in windows:
            rows=[r for r in allrows if r['hz']==hz and r['scene']==name and round(lo*hz)-int(name=='drop' and lo==1.4)<=r['frame']<=round(hi*hz)]
            result[f'{hz:3d} {name:5s} {lo:4g}s']=measure(rows)
    return result
rows=json.loads(dest.read_text())
stats=metrics(rows)
baseline=work/'baseline.json'
if baseline.exists() and label!='baseline':
    old=json.loads(baseline.read_text())
    assert [(r['scene'],r['frame'],r['hz'],r['down'],r['mouse']) for r in rows]==[(r['scene'],r['frame'],r['hz'],r['down'],r['mouse']) for r in old]
    prior=metrics(old)
else:
    prior=None
(work/(label+'-metrics.json')).write_text(json.dumps(stats,indent=2)+'\n')
print(dest, '105 pt pet, 64 pt Finder icon. Position in pt, time in seconds, angle in degrees/frame.')
for title,values in stats.items():
    print(title,' '.join(f'{k}={v:.2f}' for k,v in values.items()))
    if prior:
        print('    delta', ' '.join(f'{k}={values[k]-prior[title][k]:+.2f}' for k in ['pt_s','peak','maxOffset','changes']))
for r in rows:
    assert all(math.isfinite(v) for v in [*r['center'],r['angle'],r['speed'],r['hit'],r['phase']])
    assert 52.5<=r['panelCenter'][0]<=1920-52.5 and 52.5<=r['panelCenter'][1]<=1080-52.5
    assert 0<=r['hit']<=1 and 0<=r['assist']<=1
# Opt in to enforcing improvement rather than generating a diagnostic trace.
if os.environ.get('INTERACTION_VERIFY')=='1':
    for title,values in stats.items():
        hz,scene,start=title.split()
        if scene=='tiny':
            assert values['changes']==0 and values['maxOffset']<12,(title,values)
        elif scene in ('left','right','swap'):
            assert values['changes']==1 and values['pt_s']<1200,(title,values)
            assert abs(abs(values['finalGap'])-73.725)<2,(title,values)
        elif start=='1.4s':
            assert values['maxOffset']<8,(title,values)
        else:
            assert values['pt_s']<120 and values['body']>30,(title,values)
    print('Drag reversal, tiny corrections, release and restart passed at 30/60/120 Hz')
PY

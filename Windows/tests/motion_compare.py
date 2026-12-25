"""Compare the portable 0.18 motion controller with the real macOS 0.18 Swift code.

Run python3 tests/motion_compare.py from the Windows project on a Mac with
the original sibling application source. Compiles in isolation without
launching the Mac application, changing preferences or posting input.
"""
from pathlib import Path
from collections import defaultdict
import os
import math, json, subprocess, sys
root=Path(__file__).resolve().parent.parent
mac=root/'../../形象优化/爪印伙伴-0.18.0'
work=root/'.build/motion'
work.mkdir(parents=True,exist_ok=True)
# Add --windows after sourcing tools/wine-env.zsh to run the x64 binary.
win='--windows' in sys.argv
app=work/('motion_trace.exe' if win else 'motion_trace')
if win:
    assert 'WINEPREFIX' in os.environ, 'First source tools/wine-env.zsh'
    compile_args=[root/'.build/llvm/bin/x86_64-w64-mingw32-clang++','-static']
    run_args=['wine',app]
else:
    compile_args=['clang++']
    run_args=[app]
subprocess.run(compile_args+['-std=c++17','-O2','-Isrc','src/motion.cpp','tests/motion_trace.cpp','-o',app],cwd=root,check=True)
columns='alpha sound x y angle speed phase tailPace tailYaw cycleLength headLead steer pivot hit assist roll tuck sleep dragging paw pounce pounceWeight anticipation gather settle followThrough'.split()
first={}
worst=defaultdict(float)
def compare(key,text,expected):
    data=subprocess.run(run_args,input=text,text=True,capture_output=True,check=True).stdout.splitlines()
    assert len(data)==len(expected)
    for index,(line,item) in enumerate(zip(data,expected)):
        actual=dict(zip(columns,map(float,line.split())))
        for field in columns:
            if field not in item: continue
            diff=abs(item[field]-actual[field])
            if field=='angle': diff=abs(math.remainder(diff,math.tau))
            assert math.isfinite(diff)
            worst[key]=max(worst[key],diff)
            if diff>1e-6:
                first.setdefault((key,item.get('scene',''),field),(index,actual[field],item[field]))
    print(key, len(data), 'frames; maximum absolute deviation',worst[key])
def archive():
    for name,source,icon in [('turn','turn/newtrace.json',0),('drag','interaction/current.json',64)]:
        source=mac/'.build'/source
        if not source.is_file(): continue
        ref=json.loads(source.read_text())
        for row in ref:
            row['x'],row['y']=row['center']
        for scale in (1,2):
            rows=[]
            for row in ref:
                x,y=row['mouse']
                ts=20+row['frame']/row.get('hz',60)
                rows.append(f"{int(row['frame']==0)} {ts} {x} {y} {int(row.get('down',0))} {icon} {scale} 0")
            compare(name+str(scale)+'x','\n'.join(rows),ref)

def gestures():
    # Pull stubs and setup from the stock Swift test. This keeps the reference
    # independent of the C++ implementation without launching NSApplication.
    macMain=mac/'.build/pounce-trace/main.swift'
    if not macMain.is_file():
        raise SystemExit('Run Tests/PounceTrace.command in the Mac project first.')
    swift=macMain.read_text()
    template=swift[:swift.index('    func check(_ value:')]
    stub=swift[swift.index('struct FileDrag {'):]
    assert all(t not in template+stub for t in ('NSApplication','NSEvent.mouseLocation',
               'UserDefaults','CGEvent','RunLoop.main','NSWorkspace'))
    instrument=r'''
    func traceStep(_ now: Double,_ pt:CGPoint,_ mask:Int,_ action:Int) {
        controls.sound=true
        controls.played.removeAll()
        switch action {
        case 1: beginPress(0, at:pt, now:now, clicks:1)
        case 2: releasePress(0,at:pt,now:now,clicks:1)
        case 3: beginPress(0,at:pt,now:now,clicks:2)
        case 4: releasePress(0,at:pt,now:now,clicks:2)
        case 5: beginPress(1,at:pt,now:now,clicks:1)
        case 6: releasePress(1,at:pt,now:now,clicks:1)
        case 8: handle(Input(type:.scrollWheel,buttonNumber:2,clickCount:1,time:now,point:pt))
        case 9: roll.perform(at:now); lastActive=now
        case 10: startPounce(at:pt,now:now)
        case 11: beginNap(at:now)
        default: break
        }
        sample(now:now,mouse:pt,buttons:mask,idle:action==7 ? 0.001:90,previewIcon:64)
        guard panel.alphaValue>0,let v=portrait.pose else { print("0");return }
        let s:CGFloat=controls.played.first.map{$0=="paw" ? 1.0:2.0} ?? 0
        let data:[CGFloat]=[panel.alphaValue,s,center.x,center.y,v.angle,v.speed,v.phase,v.tailPace!,v.tailYaw!,
          v.cycleLength,v.headLead,v.steer,v.pivot,v.hit,v.assist!,v.roll,v.tuck!,v.sleep,
          v.dragging ? 1:0,CGFloat(v.paw),v.pounce,v.pounceWeight,v.anticipation,v.gather,v.settle,v.followThrough]
        print(data.map{String(Double($0))}.joined(separator:" "))
    }
}
private var trace=Trace(60)
while let line=readLine() {
    let row=line.split(separator:" ").map{Double($0)!}
    if row[0]==1 { trace=Trace(60) }
    trace.traceStep(row[1],CGPoint(x:row[2],y:row[3]),Int(row[4]),Int(row[7]))
}
'''
    src=work/'main.swift'
    src.write_text(template+instrument+stub)
    exe=work/'swift-trace'
    subprocess.run(['swiftc','-swift-version','5',*(mac/'Sources'/f for f in
       ('ScrollRoll.swift','Steering.swift','Stride.swift')),src,'-o',exe],cwd=work,check=True)
    inputs=[]
    for hz in (30,60,90,120,144):
        for direction in (-1,1):
            buttons=0
            events={}
            def put(t,a):
                frame=round(hz*t)
                while frame in events:frame+=1
                events[frame]=a
            for t,a in [(.2,1),(.23,2),(.82,1),(.87,2),(.91,3),(.94,4),
                       (1.8,1),(1.85,2),(2.02,3),(2.15,4),(2.85,5),(3.16,6),
                       (3.7,11),(5,8),(5.92,8),(6.1,1),(6.2,2),(7,1),(8.9,2),
                       (9.1,7),(10.5,10),(10.6,10),(11.9,9),(12.5,7),(12.9,1),(12.94,2)]:
                put(t,a)
            for i in range(14*hz):
                t=i/hz
                x=960+direction*180*max(0,min(t-7.05,8.85-t))
                if t>=9.2:x+=direction*(7 if t<9.55 else 8)
                y=540
                action=events.get(i,0)
                if action in [1,3,5]:buttons=2 if action==5 else 1
                if action in [2,4,6]:buttons=0
                inputs.append(f'{int(i==0)} {20+t} {x} {y} {buttons} 64 2 {action}')
    payload='\n'.join(inputs)+'\n'
    result=subprocess.run([exe],input=payload,text=True,capture_output=True,check=True)
    ref=[dict(zip(columns,map(float,row.split()))) for row in result.stdout.splitlines()]
    assert len(ref)==len(inputs)
    compare('gestures',payload,ref)
    if first:
        for key,(index,a,b) in first.items():
            if key[0]=='gestures': print(key,index,a,b,inputs[index])
archive()
gestures()
if first: print(*list(first.items())[:20],sep='\n')
assert not first


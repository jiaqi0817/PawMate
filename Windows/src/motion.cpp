// Windows implementation of the 0.18.0 desktop controller.
// Keep this file independent of the window system, DPI APIs and graphics backend.
// All units are screen pixels except normalized offsets and explicitly scaled DIPs.
#include "motion.h"
#include <algorithm>
#include <cmath>
#include <optional>

namespace {
using std::abs;
using std::atan2;
using std::cos;
using std::exp;
using std::hypot;
using std::max;
using std::min;
using std::sin;

constexpr double pi = 3.14159265358979323846;
using Stamp = std::optional<double>;
struct Point { double x = 0, y = 0; };

double clamp(double n, double lo, double hi) { return min(hi, max(lo,n)); }
double ease(double n) { double t = clamp(n,0,1); return t*t*(3-2*t); }
double shortest(double a) { return atan2(sin(a),cos(a)); }
double gain(double dt, double frequency) { return 1-exp(-dt*frequency); }
double distance(Point a, Point b) { return hypot(a.x-b.x,a.y-b.y); }

struct Screen {
    double l, t, r, b;
    Point confined(Point p, double radius) const {
        return { clamp(p.x,l+radius,r-radius),clamp(p.y,t+radius,b-radius) };
    }
};

// As on the Mac, motion along a new path pays for switching sides.
// An in-place head turn alone must never orbit the whole pet around the pointer.
struct Steering {
    Point gap{.55,0};
    double angularVelocity=0, glance=0, bend=0, stepPhase=0;
    double anticipation=0, glanceTimer=0, chooseSide=1;
    std::optional<double> provisional;
    bool wasReversing=false;
    double pathBias=0;

    void reset(double heading) {
        *this=Steering{};
        gap={.55*cos(heading),.34*sin(heading)};
    }
    void land(Point offset) {
        gap=offset;
        provisional.reset();
        pathBias=0;
    }
    bool accepts(double candidate,double heading,double travel,double size,
                 double pace,bool pressed,double scale) {
        double arc=shortest(candidate-heading);
        double limit=clamp(.135*size,8.5*scale,16*scale);
        double reverse=ease((abs(arc)-1.55)/1.16);
        double required=limit*reverse*(1-.68*ease((pace/size-.85)/2.5));
        if (!pressed && travel<required) {
            double side=abs(arc)>2.72 ? (cos(heading)>=0 ? 1:-1) : (arc>0 ? 1:-1);
            anticipation=side*(.13+.29*min(1.,travel/limit));
            glanceTimer=.13;
            provisional=candidate;
            return false;
        }
        provisional.reset();
        glanceTimer=0;
        return true;
    }

    double rotate(double heading,double target,double dt,double pace,double freedom,
                  double contact,bool dragging,bool exchanging) {
        double raw=shortest(target+pathBias*freedom*(1-contact)-heading);
        double angle=raw;
        if (abs(raw)>2.72) {
            if (!wasReversing) {
                if (abs(angularVelocity)>2) chooseSide=angularVelocity>0 ? 1:-1;
                else if (abs(raw)>2.98) chooseSide=cos(heading)>=0 ? 1:-1;
                else chooseSide=raw>0 ? 1:-1;
            }
            if (raw*chooseSide<0) angle=raw+2*pi*chooseSide;
            wasReversing=true;
        } else wasReversing=false;
        double fast=ease((pace-.85)/3.7);
        double touch=dragging ? 1:contact;
        double cap=exchanging ? 10.8+1.6*fast : (10.8+4.9*fast)*(1-touch)+28*touch;
        double frequency=exchanging ? 19 : (17.5+7.2*fast)*(1-touch)+46*touch;
        double desired=clamp(angle*frequency,-cap,cap);
        double rate=exchanging ? 35 : dragging ? 76 : 24+8*fast+20*touch;
        angularVelocity+=(desired-angularVelocity)*gain(dt,rate);
        if (abs(angle)<.065 && angularVelocity*angle<=0) angularVelocity*=exp(-dt*50);
        double change=angularVelocity*dt*freedom;
        if (change*angle>=0 && abs(change)>=abs(angle)) {
            change=angle; angularVelocity=0;
        }
        if (freedom<.01) angularVelocity=0;
        if (abs(change)<.00005 && abs(angle)<.0001) {
            change=angle; angularVelocity=0;
        }
        if (glanceTimer>0) {
            glanceTimer-=dt;
            if (glanceTimer<=0) provisional.reset();
        } else anticipation*=exp(-dt*10);
        double lead=clamp(angle*.38+angularVelocity*.009+anticipation,-.54,.54);
        glance+=(lead*(1-touch)*freedom-glance)*gain(dt,22);
        double flex=clamp(angularVelocity/9.8,-1,1)*(1-touch)*freedom;
        bend+=(flex-bend)*gain(dt,23);
        double pivot=1-ease((pace-.42)/1.95);
        stepPhase=std::fmod(stepPhase+abs(change)*.264*pivot*(1-touch),1.);
        return shortest(heading+change);
    }

    Point track(double dx,double dy,double size,double direction,double angle,
                double contact,double dt,bool dragging,double scale) {
        double course=provisional.value_or(direction);
        double tx=.55*cos(course)-gap.x, ty=.34*sin(course)-gap.y;
        double remaining=hypot(tx,ty);
        Point old=gap;
        if (remaining>.00001) {
            double along=max(0.,(dx*tx+dy*ty)/remaining)/size;
            double travel=hypot(dx,dy)/size;
            double amount=min(remaining,min(.88*travel,.80*along+.14*travel));
            gap.x+=tx*amount/remaining;
            gap.y+=ty*amount/remaining;
        }
        double mx=dx-size*(gap.x-old.x), my=dy-size*(gap.y-old.y);
        bool translating=hypot(mx,my)>max(.12*scale,dt*size*.10);
        double bias=shortest(atan2(my,mx)-direction);
        bool correct=translating && abs(bias)<1.06 && !provisional && contact<.1;
        pathBias+=((correct ? bias*.93:0)-pathBias)*gain(dt,19);
        double contactX=cos(angle)*.445;
        if (contact>.001) {
            double blend=gain(dt*contact,dragging ? 32:15);
            gap.x+=(contactX-gap.x)*blend;
            gap.y*=1-blend;
        }
        return {gap.x+(contactX-gap.x)*contact,gap.y*(1-contact)};
    }
};

// Distance-integrated stride with a separate braking impulse, ear and tail lag.
struct Stride {
    double phase=0,intensity=0,cycleLength=.5,tail=0,pace=0;
    Point filtered{};
    double quiet=1,lastTarget=0,cadence=0,slowDrive=0,settle=0,followThrough=0;
    void advance(double dx,double dy,double size,double dt,double weight) {
        double nx=dx/size*weight, ny=dy/size*weight;
        double travel=hypot(nx,ny);
        double smoothing=gain(dt,29);
        filtered.x+=(nx/dt-filtered.x)*smoothing;
        filtered.y+=(ny/dt-filtered.y)*smoothing;
        pace=hypot(filtered.x,filtered.y);
        if (pace>.019 && travel/dt>.011) {
            quiet=0;
            double walk=min(.395,.13+.216*pace);
            double gallop=ease((pace-1.02)/1.55);
            lastTarget=walk+(1-walk)*gallop;
        } else quiet+=dt;
        double goal=quiet<.054 ? lastTarget:0;
        intensity+=(goal-intensity)*gain(dt,goal>intensity ? 26:18);
        if (goal==0 && intensity<.008) intensity=0;
        double run=ease((intensity-.36)/.60);
        double desired=.30+.20*ease((pace-.04)/.65);
        if (quiet==0) cycleLength+=(desired-cycleLength)*gain(dt,17);
        double runHz=2.27+.71*(1-exp(-max(0.,pace-2.45)*.30));
        double walkHz=min(2.4,pace/cycleLength);
        double requested=intensity>0 ? walkHz*(1-run)+run*runHz:0;
        double previousRate=cadence;
        cadence+=(requested-cadence)*gain(dt,38);
        double step=requested*dt+(previousRate-cadence)/38;
        if (cadence<.0005 && intensity==0) cadence=0;
        if (previousRate>0 || cadence>0) phase=std::fmod(phase+clamp(step,0,3*dt),1.);
        double drive=min(1.,pace/2.55);
        slowDrive+=(drive-slowDrive)*gain(dt,9.8);
        double impulse=clamp(1.67*(slowDrive-drive),-1,1);
        settle+=(impulse-settle)*gain(dt,29);
        followThrough+=(settle-followThrough)*gain(dt,13);
        tail+=(run-tail)*gain(dt,run>tail ? 13:7.5);
        if (tail<.001) tail=0;
    }
};

struct Drag {
    double extreme=0, desired=1, lastCross=0;
    Stamp began;
    bool established=false, released=false;
    std::optional<Point> landing;
    void press(double x,double side) {
        *this=Drag{};
        extreme=x;
        desired=side;
    }
    double choose(double x,double now,double size,double side,double left,
                  double right,double scale) {
        if (!began) began=now;
        established=now-*began>=.12;
        double change=(x-extreme)*desired;
        double threshold=established ? clamp(size*.15,11*scale,22*scale):3*scale;
        if (change>0) extreme=x;
        else if (change<=-threshold) {
            desired=-desired;
            extreme=x;
        }
        if (left<.99) return -1;
        if (right<.99) return 1;
        if ((desired>0 ? left:right)<1.18) return side;
        return desired;
    }
};

struct Press {
    struct Sample { double dip=0, gather=0; };
    Stamp start, end;
    Sample origin{}, current{};
    Sample sample(double now,Stamp pressing) {
        if (pressing) {
            if (!start) { start=pressing; end.reset(); origin=current; }
            double t=now-*start;
            // Mac sample() uses a 0.18 s interval.
            double lift=.76*ease((t-.038)/.16)+.24*ease((t-.17)/.10);
            current.dip=origin.dip+(1-origin.dip)*ease(t/.068)-.52*ease((t-.068)/.155);
            current.gather=origin.gather+(1-origin.gather)*lift;
        } else if (start || end) {
            if (!end) { end=now; start.reset(); origin=current; }
            double weight=1-ease((now-*end)/.092);
            current={origin.dip*weight,origin.gather*weight};
            if (weight==0) end.reset();
        }
        return current;
    }
};

// Actuate on the first down event; a second click inherits the exact wrist pose.
struct Tap {
    double origin=0, release=0, value=0, extensionTime=.12;
    Stamp start,retracting;
    bool impactPending=false, joining=false;
    void press(double now,bool primary) {
        origin=value;
        start=now;
        joining=false;
        retracting.reset();
        impactPending=primary;
        extensionTime=primary ? .115:.12;
        release=now+(primary ? .23:.17);
    }
    void join() { joining=true; impactPending=false; }
    void retract(double now) {
        joining=false;
        if (!start || retracting) return;
        impactPending=false;
        origin=value;
        retracting=now;
    }
    bool takeImpact(double now) {
        if (!impactPending || !start || now-*start<.094 || value<.94) return false;
        impactPending=false;
        return true;
    }
    double sample(double now,bool held) {
        if (!start) return 0;
        if (joining) return value;
        if (retracting) {
            value=origin*(1-ease((now-*retracting)/.085));
            if (value==0) *this=Tap{};
            return value;
        }
        double age=now-*start;
        if (held) release=max(release,now);
        double dip=origin*.32*ease(age/.052)*(1-ease((age-.052)/.068));
        value=(origin+(1-origin)*ease(age/extensionTime)-dip)*(1-ease((now-release)/.25));
        return value;
    }
};

struct Wake {
    Stamp since;
    double initial=0;
    double sample(double now,double current,double goal,double dt) {
        if (goal>=current) {
            since.reset();
            double result=current+(goal-current)*gain(dt,22);
            return result>.999 ? 1:result;
        }
        if (!since) { since=now; initial=current; }
        return initial*(1-ease((now-*since)/.18));
    }
};

struct Pounce {
    static constexpr double duration=.52, contact=.32;
    Stamp start, stopped;
    bool queued=false, sounded=false;
    double leadReach=0;
    struct Sample { double phase=0,weight=0,approach=0,lead=0; bool impact=false; };
    bool active() const { return start.has_value(); }
    void press(double now,double delay,double reach,bool didSound) {
        if (start && !stopped && now<*start+duration) { queued=true;return; }
        *this=Pounce{};
        start=now+delay;
        leadReach=reach;
        sounded=didSound;
    }
    void interrupt(double now) {
        queued=false;
        if (start && !stopped) stopped=now;
    }
    Sample sample(double now) {
        if (!start) return {};
        double first=*start;
        if (queued && now>=first+duration) {
            first+=duration;
            *this=Pounce{};
            start=first;
        }
        double weight=stopped ? 1-ease((now-*stopped)/.095):1;
        double u=(stopped.value_or(now)-first)/duration;
        if (weight<=0 || u>=1) { *this=Pounce{}; return {}; }
        if (u<0) return {0,0,0,leadReach*weight,false};
        bool impact=!sounded && !stopped && u>=contact && u<.58;
        if (impact) sounded=true;
        double approach=ease(u/.21)*(1-ease((u-.57)/.40))*weight;
        double lead=leadReach*(1-ease((u-.14)/.08))*weight;
        return {u,weight,approach,lead,impact};
    }
};


// Wheel motion triggers one complete roll per gesture. If interrupted, take
// the shorter arc back to an upright stance while the click reaches forward.
struct Roll {
    struct Sample { double phase=0,tuck=0,freedom=1; };
    struct Turn {
        double start=0,duration=.90,from=0,to=1;
        bool landing=false;
        double progress(double now) const { return clamp((now-start)/duration,0,1); }
        static double arc(double x) {
            double f=ease((x-.08)/.83);
            return .42*x+.58*(f+.49*sin(2*pi*f)/(2*pi));
        }
        double phase(double t) const {
            if (!landing || t<=0 || t>=1) return from+(to-from)*t;
            double target=arc(from)*(1-t)+arc(to)*t;
            double a=min(from,to), b=max(from,to);
            for (int i=0;i<14;++i) {
                double mid=(a+b)*.5;
                if (arc(mid)<target) a=mid; else b=mid;
            }
            return (a+b)*.5;
        }
    };
    std::optional<Turn> current;
    bool queued=false, consumed=false;
    double lastInput=-100, charge=0;
    bool active() const { return current.has_value(); }
    void settle(double now) {
        while (current && now>=current->start+current->duration) {
            if (queued) current=Turn{current->start+current->duration};
            else current.reset();
            queued=false;
        }
    }
    void perform(double now) {
        settle(now);
        if (!current) current=Turn{now};
        else queued=true;
    }
    bool scroll(double now,double units,bool blocked) {
        double gap=max(0.,now-lastInput);
        if (gap>.34) { consumed=false;charge=0; }
        lastInput=now;
        if (blocked) { consumed=true;return false; }
        if (units==0) return false;
        if (consumed) return true;
        // Unphased Win32 wheel and trackpad packets use the same 120-unit detent.
        charge=charge*exp(-gap/.14)+abs(units)/120;
        if (charge<.5) return false;
        consumed=true;
        perform(now);
        return true;
    }
    void interrupt(double now) {
        queued=false;
        settle(now);
        if (!current || current->landing) return;
        double phase=current->progress(now);
        double end=phase<.5 ? 0:1;
        double duration=min(.125,abs(end-phase)*current->duration);
        if (duration>.001) current=Turn{now,duration,phase,end,true};
        else current.reset();
    }
    Sample sample(double now,bool waking) {
        if (waking && current && !current->landing) current=Turn{now};
        settle(now);
        if (!current) return {};
        double t=current->progress(now), phase=current->phase(t);
        double tuck=current->landing
            ? ease(min(current->from,1-current->from)/.20)*(1-ease((t-.23)/.77))
            : ease(min(phase,1-phase)/.20);
        return {phase,tuck,current->landing ? ease(t):ease((phase-.76)/.24)};
    }
};
} // namespace

struct Motion::Impl {
    Steering steering;
    Stride stride;
    Drag drag;
    Tap tap;
    Pounce pounce;
    Press press;
    Wake wake;
    Roll roll;
    double scale=1, lastTick=0, lastActive=0, lastTap=-10, lastSound=-10;
    double facing=0, aim=0, tailYaw=1, contact=0, assistProgress=0, dragSide=1;
    double nap=0, sleepSince=0, lastRoll=0, iconInset=0;
    int held=-1, paw=0, sound=0;
    bool initialized=false, dragging=false, waitingForClicks=false, armed=false, didSound=false;
    bool hidden=false;
    Point center{}, mouse{}, mouseDownAt{}, directionPoint{}, velocity{}, followVelocity{};
    std::optional<Point> park, keyAnchor;
    Stamp rollOrigin, sleepAngle, visibleSince;
    double lastKey=-100, lastDraw=-100, lastSize=0;
    Pose lastPose{};

    void reset(double now,Point pt,double size,double dpi) {
        *this=Impl{};
        initialized=true;
        lastTick=lastActive=now;
        scale=dpi;
        directionPoint=mouse=pt;
        center={mouse.x-.54*size,mouse.y-.22*size};
    }
    void emit(int id,double now,bool primary=false) {
        if (now-lastSound<=.09) return;
        if (primary) didSound=true;
        sound=id;
        lastSound=now;
    }
    void prepare(Point pt,double now) {
        lastTap=lastActive=now;
        directionPoint=pt;
        velocity={};
        mouseDownAt=pt;
        iconInset=0;
        park=pt;
        dragSide=center.x<=pt.x ? 1:-1;
        drag.press(pt.x,dragSide);
        dragging=false;
        roll.interrupt(now);
    }
    void startPounce(Point pt,double now,bool fromClick) {
        double reach=fromClick && paw==0 ? tap.value:0;
        bool sounded=fromClick && didSound;
        didSound=armed=false;
        prepare(pt,now);
        paw=2;
        tap=Tap{};
        double delay=nap>.1 ? .145 : (roll.active() ? .115:0);
        pounce.press(now,delay,reach,sounded);
    }
    void begin(int button,Point pt,double now,int clicks) {
        if (button!=0 && button!=1) return;
        bool fresh=held!=button;
        if (!fresh) {
            if (!waitingForClicks || clicks==0) return;
        } else {
            held=button;
            prepare(pt,now);
        }
        waitingForClicks=clicks==0;
        armed=button==0 && clicks==2 && !dragging;
        if (dragging) return;
        if (button==0) {
            if (clicks==1) didSound=false;
            if (armed) { tap.join(); return; }
            if (pounce.active() || clicks>1) return;
            if (fresh) { paw=0;tap.press(now,true); }
        } else {
            paw=button;
            pounce.interrupt(now);
            if (fresh) tap.press(now,false);
            if (clicks) emit(2,now);
        }
    }
    void checkDrag(Point pt,double now) {
        if (held<0 || dragging || distance(pt,mouseDownAt)<=3*scale) return;
        dragging=true;
        tap.retract(now);
        armed=false;
        paw=held;
        pounce.interrupt(now);
    }
    void release(int button,Point pt,double now,int clicks,bool polled) {
        if (held==button) {
            checkDrag(pt,now);
            if (button==0 && !dragging) {
                if (waitingForClicks && clicks==2) armed=true;
            } else if (button==1 && waitingForClicks && !dragging) emit(2,now);
            held=-1;
            waitingForClicks=false;
            dragging=false;
            lastActive=now;
        } else if (held>=0 || button!=0 || !armed) return;
        if (!armed) return;
        if (!polled && (clicks==2 || clicks==0)) startPounce(pt,now,true);
        else {
            tap.retract(now);
            if (!polled) armed=false;
        }
    }
    void type(double now,Point pt) {
        lastKey=now;
        keyAnchor=pt;
        // Cancel stale gestures even when a key and a later click both fall
        // between two display ticks. Never keep any key data.
        // Modifier-assisted drags continue while the button is held. If it is
        // released before sampling, the key should still cancel the gesture.
        if (held<0) clearForTyping();
    }
    void clearForTyping() {
        held=-1;
        paw=sound=0;
        dragging=false;
        contact=assistProgress=iconInset=0;
        drag=Drag{};
        press=Press{};
        tap=Tap{};
        pounce=Pounce{};
        waitingForClicks=armed=didSound=false;
        wake=Wake{};
        park.reset();
        lastTap=-10;
        aim=facing;
        steering.reset(facing);
        velocity=followVelocity={};
        stride=Stride{};
        tailYaw=cos(facing);
        roll=Roll{};
        rollOrigin.reset();
        nap=lastRoll=0;
        sleepAngle.reset();
        hidden=true;
    }

    MotionFrame frame(double now,Point pt,int buttons,const Screen& bounds,
                      double size,double dpi,double icon) {
        if (!initialized) reset(now,pt,size,dpi);
        scale=dpi;
        buttons&=3;
        double radius=size/2;
        if (keyAnchor && (buttons || lastTap>=lastKey || distance(pt,*keyAnchor)>7*scale))
            keyAnchor.reset();
        if (keyAnchor) {
            if (!hidden) clearForTyping();
            mouse=pt;
            lastTick=now;
            MotionFrame result;
            result.fps=30;
            return result;
        }
        if (hidden) {
            hidden=false;
            visibleSince=now;
            lastDraw=-100;
            Point g=steering.gap;
            center=bounds.confined({pt.x-size*g.x,pt.y-size*(.22+g.y)},radius);
            dragSide=center.x<=pt.x ? 1:-1;
            directionPoint=mouse=pt;
            lastActive=now;
        }
        double dt=clamp(now-lastTick,.001,.05);
        lastTick=now;
        double dx=pt.x-mouse.x,dy=pt.y-mouse.y;
        double travel=hypot(dx,dy);
        mouse=pt;
        if (held>=0 && (buttons & (1<<held))==0) release(held,pt,now,0,true);
        if (held<0 && buttons) begin((buttons&1)?0:1,pt,now,0);
        if (held>=0) {
            checkDrag(pt,now);
            lastActive=now;
        }
        if (dragging && held==0 && icon>0)
            iconInset=max(0.,min(128*scale,icon)/2-5*scale);
        if (travel>.001*scale) lastActive=now;
        double weight=gain(dt,34);
        velocity.x+=(dx/dt-velocity.x)*weight;
        velocity.y+=(dy/dt-velocity.y)*weight;
        double pace=hypot(velocity.x,velocity.y);
        double hx=pt.x-directionPoint.x, hy=pt.y-directionPoint.y;
        double deadZone=dragging ? 3*scale:clamp(size*.055,2.5*scale,5*scale);
        if (travel>.001*scale && hypot(hx,hy)>=deadZone) {
            double vx=pace>42*scale ? velocity.x:hx;
            double vy=pace>42*scale ? velocity.y:hy;
            double measured=atan2(vy,vx);
            if (steering.accepts(measured,facing,hypot(hx,hy),size,pace,held>=0,scale)) {
                aim=measured;
                if (!dragging && abs(hx)>deadZone*.6 && abs(vx)>abs(vy)*.23)
                    dragSide=vx>0 ? 1:-1;
                directionPoint=pt;
            }
        }
        double age=now-lastTap;
        assistProgress=clamp(assistProgress+(dragging ? dt/.083:-dt/.145),0,1);
        double assist=ease(assistProgress);
        auto strike=pounce.sample(now);
        if (strike.impact) emit(1,now);
        bool holding=held>=0 && !armed && !dragging && paw!=2;
        double extension=tap.sample(now,holding);
        if (tap.takeImpact(now)) emit(1,now,true);
        bool preparing=held==0 && armed && !dragging && !pounce.active();
        auto ready=press.sample(now,preparing ? Stamp(lastTap):std::nullopt);
        double armReach=max({extension,assist,strike.lead});
        double reach=max({armReach,strike.approach,.15*ready.dip+.22*ready.gather});
        nap=wake.sample(now,nap,ease((now-lastActive-6)/.80),dt);
        auto turn=roll.sample(now,nap>0);
        double clearance=iconInset*assist;
        double leftRoom=(pt.x-bounds.l-clearance)/size;
        double rightRoom=(bounds.r-pt.x-clearance)/size;
        if (dragging) {
            dragSide=drag.choose(pt.x,now,size,dragSide,leftRoom,rightRoom,scale);
            aim=dragSide>0 ? 0:pi;
        } else if (drag.landing) {
            steering.land(*drag.landing);
            drag.released=true;
            drag.landing.reset();
            followVelocity=velocity={};
            directionPoint=pt;
            aim=dragSide>0 ? 0:pi;
        }
        double edge=1-ease((min(leftRoom,rightRoom)-.65)/.53);
        double side=!dragging && edge>0 ? (leftRoom<rightRoom ? -1.:1.):dragSide;
        double tracking=drag.released ? 0:reach;
        double touch=max(tracking,edge);
        double target=aim+shortest((side>0 ? 0:pi)-aim)*touch;
        double freedom=max(reach,turn.freedom)*(1-nap);
        bool swap=dragging && drag.established;
        facing=steering.rotate(facing,target,dt,pace/size,freedom,tracking,dragging,swap);
        if (nap>0 && !sleepAngle) { sleepAngle=facing;sleepSince=now; }
        if (nap==0) sleepAngle.reset();
        if (turn.tuck<=0) rollOrigin.reset();
        else if (!rollOrigin || (lastRoll>.84 && turn.phase<.12)) rollOrigin=facing;
        lastRoll=turn.phase;
        double cosine=cos(facing);
        tailYaw+=(cosine-tailYaw)*gain(dt,16);
        contact+=((dragging ? 1:0)-contact)*gain(dt,dragging ? 72:23);
        auto off=steering.track(dx,dy,size,target,facing,tracking,dt,dragging,scale);
        double clearanceX=dragging ? cosine*clearance:0;
        double clearanceY=dragging ? (1-cosine*cosine)*min(34*scale,iconInset)*assist:0;
        double cross=swap ? sin(facing)*sin(facing):0;
        double chord=1-2*std::acos(clamp(cosine,-1,1))/pi;
        double arcWidth=.445+clearance/size;
        double noseGap=.030*cosine*strike.approach;
        double gap=off.x-noseGap+clearanceX/size+(chord-cosine)*arcWidth*(swap ? .52:0);
        double vertical=.22+.02*tracking+off.y+clearanceY/size+.14*cross;
        if (park && (dragging || distance(*park,pt)>7*scale)) park.reset();
        double lift=pounce.active() && paw==2 ? ease((strike.phase-.57)/.43):ease((age-.29)/.23);
        double retreat=!park || (pounce.active() && pounce.queued) ? 0:lift*(1-reach);
        double safe=pt.y-size-14*scale>bounds.t ? radius+14*scale:-radius-14*scale;
        Point goal=bounds.confined({pt.x-size*gap,pt.y-size*vertical*(1-retreat)-safe*retreat},radius);

        // Analytic critically damped spring with drag-only pointer feed-forward.
        double delta=distance(goal,center);
        double chase=ease((delta/size-.5)/3.5);
        double omega=34+22*chase+30*reach+18*contact;
        double decay=exp(-omega*dt);
        double feed=contact*(1-ease((travel/size-.8)/2));
        auto follow=[&](double x,double& v,double to,double movement) {
            double error=x+feed*movement-to;
            double k=v+omega*error;
            v=(v-k*omega*dt)*decay;
            return to+(error+k*dt)*decay;
        };
        double cx=follow(center.x,followVelocity.x,goal.x,dx);
        double cy=follow(center.y,followVelocity.y,goal.y,dy);
        Point previous=center;
        center=bounds.confined({cx,cy},radius);
        if (dragging) {
            drag.landing=Point{(pt.x-center.x)/size,(pt.y-center.y)/size-.22};
            drag.lastCross=cross;
        }
        bool still=(park || reach>0) && !dragging && travel<.4*scale;
        double gait=(1-turn.tuck)*(1-nap);
        double movedX=center.x-previous.x, movedY=center.y-previous.y;
        double stepX=dragging ? dx*(1-cross)+movedX*cross:movedX;
        double stepY=dragging ? dy*(1-cross)+movedY*cross:movedY;
        stride.advance(stepX,stepY,size,dt,still ? 0:gait);
        if (cx!=center.x) followVelocity.x=0;
        if (cy!=center.y) followVelocity.y=0;

        MotionFrame result;
        result.x=center.x;
        result.y=center.y;
        result.left=int(std::round(center.x-radius));
        result.top=int(std::round(center.y-radius));
        result.alpha=visibleSince ? .06+.94*ease((now-*visibleSince)/.11):1;
        bool resting=!pounce.active() && now-lastActive>.85 && stride.intensity<.015 &&
                     !roll.active() && (nap==0 || nap==1);
        result.fps=resting ? (nap==1 ? 24:30):120;
        result.sound=sound;
        sound=0;

        double tuck=drag.released ? drag.lastCross:cross;
        double factor=(1-.9*tuck)*(1-nap);
        Pose& pose=result.pose;
        pose.angle=facing+shortest(sleepAngle.value_or(facing)-facing)*ease(nap*3);
        pose.speed=stride.intensity*gait;
        pose.phase=std::fmod(stride.phase+steering.stepPhase,1.);
        pose.time=now;
        pose.hit=armReach*factor;
        pose.dragging=dragging;
        pose.roll=turn.phase;
        pose.sleep=nap;
        pose.paw=strike.lead>0 ? 0:paw;
        pose.tailPace=stride.tail*gait;
        pose.tailYaw=tailYaw;
        pose.tuck=turn.tuck;
        pose.assist=assist*factor;
        pose.rollOrigin=sleepAngle.value_or(rollOrigin.value_or(pose.angle));
        pose.cycleLength=stride.cycleLength;
        pose.headLead=steering.glance;
        pose.steer=steering.bend;
        pose.pivot=abs(steering.bend)*(1-ease((stride.pace-.45)/1.4));
        pose.offsetX=(center.x-(result.left+radius))*100/size;
        pose.offsetY=(center.y-(result.top+radius))*100/size;
        pose.settle=stride.settle*gait;
        pose.followThrough=stride.followThrough*gait;
        pose.sleepTime=nap>0 ? now-sleepSince:0;
        pose.pounce=strike.phase;
        pose.pounceWeight=strike.weight;
        pose.anticipation=ready.dip;
        pose.gather=ready.gather;
        // Match the Mac display link's quiet-frame throttle. Preserve fractional
        // placement even on a cached frame if the follow spring is still settling.
        if (!pounce.active() && stride.intensity==0 && delta<.2*scale && reach==0 &&
            abs(steering.angularVelocity)<.02 && !roll.active() && now-lastActive>.6 &&
            (nap==0 || nap==1) && now-lastDraw<.026 && size==lastSize) {
            double ox=pose.offsetX, oy=pose.offsetY;
            pose=lastPose;
            pose.offsetX=ox;
            pose.offsetY=oy;
        } else {
            lastDraw=now;
            lastPose=pose;
            lastSize=size;
        }
        return result;
    }
};

Motion::Motion():p(std::make_unique<Impl>()) {}
Motion::~Motion()=default;
void Motion::reset(double now,double x,double y,double size,double scale) { p->reset(now,{x,y},size,scale); }
void Motion::down(double now,double x,double y,int button,int clicks) {
    p->begin(button,{x,y},now,clicks);
}
void Motion::up(double now,double x,double y,int button,int clicks) {
    if (button==0 || button==1) p->release(button,{x,y},now,clicks,false);
}
void Motion::key(double now,double x,double y) { p->type(now,{x,y}); }
void Motion::wheel(double now,double delta) {
    bool blocked=p->pounce.active() || p->held>=0 || p->dragging || p->contact>.02 ||
                 now-p->lastTap<.42 || p->hidden;
    if (p->roll.scroll(now,delta,blocked)) { p->park.reset(); p->lastActive=now; }
}
void Motion::pounce(double now,double x,double y) {
    if (!p->hidden && p->held<0 && !p->dragging) p->startPounce({x,y},now,false);
}
void Motion::roll(double now) {
    if (p->hidden || p->held>=0 || p->dragging || p->pounce.active() || now-p->lastTap<.42) return;
    p->lastActive=now;
    p->roll.perform(now);
}
void Motion::nap(double now) {
    if (!p->hidden && p->held<0 && !p->dragging && !p->roll.active() && !p->pounce.active() &&
        p->nap==0 && now-p->lastTap>=.42 && now-p->lastActive>=.12) p->lastActive=now-6;
}
MotionFrame Motion::tick(double now,double x,double y,int buttons,double left,double top,
                         double right,double bottom,double size,double scale,double icon) {
    return p->frame(now,{x,y},buttons,{left,top,right,bottom},max(1.,size),max(.1,scale),icon);
}


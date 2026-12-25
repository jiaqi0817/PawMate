// Build standalone with src/motion.cpp and -Isrc. No native input or UI.
#include "motion.h"
#include <algorithm>
#include <cassert>
#include <cmath>
#include <cstdio>

struct Sim {
    Motion engine;
    double now=20;
    int hz;
    double dt, x, y, w, h, scale, size;
    MotionFrame result{};
    int buttons=0, taps=0, rights=0;
    Sim(int rate,double dpi,double pts): hz(rate),dt(1./hz),x(-840*dpi),y(430*dpi),
        w(1920*dpi),h(1080*dpi),scale(dpi),size(std::round(pts*dpi)) {
        engine.reset(now,x,y,size,scale);
    }
    void down(int click=1,int button=0,double fraction=.1) {
        engine.down(now+dt*fraction,x,y,button,click);
        buttons|=1<<button;
    }
    void up(int click=0,int button=0,double fraction=.2) {
        engine.up(now+dt*fraction,x,y,button,click);
        buttons&=~(1<<button);
    }
    const Pose& step(double delta=0) {
        now+=delta>0 ? delta:dt;
        result=engine.tick(now,x,y,buttons,-w,0,0,h,size,scale,64*scale);
        taps+=result.sound==1;
        rights+=result.sound==2;
        const auto &p=result.pose;
        assert(result.alpha>=0 && result.alpha<=1);
        if (result.alpha>0) {
            assert(result.left>=-w && result.left+size<=0);
            assert(result.top>=0 && result.top+size<=h);
            assert(std::abs(result.left+size*.5+p.offsetX*size/100-result.x)<1e-8);
            assert(std::abs(result.top+size*.5+p.offsetY*size/100-result.y)<1e-8);
            assert(p.speed>=0 && p.speed<=1 && p.hit>=0 && p.hit<=1);
            assert(p.roll>=0 && p.roll<=1 && p.pounce>=0 && p.pounce<=1);
            assert(p.assist>=0 && p.assist<=1 && p.tuck>=0 && p.tuck<=1);
            assert(p.sleep*p.roll==0 && p.sleep*p.tuck==0);
            float data[28];
            makeUniforms(p,7,data);
            for (float v:data) assert(std::isfinite(v));
        }
        return p;
    }
    void wait(double seconds) { for (int i=0;i<seconds*hz;++i) step(); }
    void single() {
        wait(.85);
        down();
        const double start=now+dt*.1;
        assert(step().hit>0 && taps==0);
        while (step().hit<.999) assert(now-start<.115+dt);
        assert(taps==1 && std::abs(now-start-.115)<.01+dt);
        wait(1.05);
        assert(result.pose.hit==1 && taps==1);
        up();wait(.7);
        assert(result.pose.hit==0 && taps==1);
        down(1,1);up(1,1);
        assert(step().paw==1 && rights==1);
        wait(.6);
        down(1,2);up(1,2);
        assert(step().hit==0 && rights==1 && taps==1);
    }
    void pair(int kind) {
        wait(.4);
        down();up();
        if (kind==1) wait(.10);
        if (kind==2) wait(.48);
        down(2,0,.55); up(0,0,.75);
        double duration=0,previous=0;
        for (int i=0;i<hz;++i) {
            auto& p=step();
            if (p.pounce>0) {
                assert(p.pounce>previous);
                previous=p.pounce;
                duration+=dt;
                if (p.pounce>=.32) assert(p.hit==0 && p.paw==2);
            }
        }
        assert(std::abs(duration-.52)<=1.5*dt && taps==1 && rights==0);
    }
    void drag(double side) {
        wait(.5);
        down();up();step();
        down(2);
        for (int i=1;i<=hz;++i) { x+=side*180*dt*scale;step(); }
        assert(result.pose.dragging && result.pose.hit>.98);
        assert(std::abs((x-result.x)*side-.445*size-27*scale)<scale*.75);
        assert(std::abs(y-result.y-.24*size)<scale*.75);
        x-=6*scale*side;wait(.4);
        assert((x-result.x)*side>0);
        bool switched=false;
        for (int i=1;i<=hz;++i) {
            x-=side*180*dt*scale;
            if (step().hit<.28) {
                auto fixed=result;
                up(2);
                for(int j=0;j<hz;++j) {
                    const auto& p=step();
                    assert(!p.dragging && !p.pounce && p.hit<=fixed.pose.hit+.01);
                    assert(std::hypot(result.x-fixed.x,result.y-fixed.y)<scale);
                }
                switched=true;
                break;
            }
        }
        assert(switched);
    }
    void naps() {
        wait(.25);
        engine.nap(now);wait(1.2);
        assert(result.pose.sleep==1 && result.fps==24);
        engine.wheel(now,120);
        assert(step(1./15).sleep==1);
        double peak=0;
        for (int i=0;i<hz*2;++i) {
            if (i%3==0) engine.wheel(now,120);
            auto& p=step();
            peak=std::max(peak,p.roll);
            if (i>hz*1.2) assert(p.roll==0);
        }
        assert(peak>.95);
        wait(7.2);
        assert(result.pose.sleep==1);
        x+=.5*scale;
        wait(.25);
        assert(result.pose.sleep==0);
        engine.roll(now);wait(.4);
        assert(result.pose.roll>.4);
        down();up();
        wait(.16);
        assert(result.pose.hit>.95 && result.pose.roll==0);
    }
    void typing(double side) {
        for (int i=0;i<hz;++i) { x+=side*240*dt*scale;step(); }
        wait(.8);
        engine.key(now,x,y);
        step();assert(result.alpha==0);
        x+=7*scale;
        step(3.1);assert(result.alpha==0);
        x+=scale;
        step();
        assert(result.alpha>0 && result.alpha<.2);
        assert(result.pose.speed==0 && std::cos(result.pose.angle)*side>.9);
        wait(.3);
        assert(result.alpha==1 && result.pose.speed==0);
        engine.key(now,x,y);
        step();assert(result.alpha==0);
        down();up();step();
        assert(result.pose.hit>0 && result.alpha>0);
        engine.key(now,x,y);step();assert(result.alpha==0);
        down();
        for(int i=0;i<hz;++i){ x+=side*130*dt*scale;step(); }
        assert(result.pose.dragging);
        engine.key(now,x,y);
        buttons=0;
        step();
        assert(result.alpha==0);
        x+=9*scale; step();
        assert(result.alpha>0 && result.pose.speed==0 && result.pose.assist==0);
    }
};
int main(){
    int configurations=0;
    for(int hz:{30,60,90,120,144}) for (double dpi:{1.,1.25,1.5,2.,3.})
      for(double pt:{36.,58.,105.}) {
        Sim(hz,dpi,pt).single();
        for(int kind=0;kind<3;++kind) Sim(hz,dpi,pt).pair(kind);
        for(double side:{-1.,1.}){
            Sim(hz,dpi,pt).drag(side);
            Sim(hz,dpi,pt).typing(side);
        }
        Sim(hz,dpi,pt).naps();
        ++configurations;
    }
    std::printf("%d rate/DPI/size configurations passed on a negative-X screen.\n",configurations);
}

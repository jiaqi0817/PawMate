// The preview controller has no HWND or rendering dependency, so this test
// also runs natively on the Mac that produces the Windows release.
#include "ui_state.h"
#include <cassert>
#include <cstdio>
using namespace pawui;
static bool closeTo(double a,double b){return std::abs(a-b)<1e-9;}
int main(){
    for (int scale:{70,80,90,100,125,150,200,225,300}){
        for (int id=Card; id<=ExitApp; ++id) {
            Box b=location(id);
            auto input=[=](float n){return std::round(n*scale/100)*100/scale;};
            assert(hit(id>=ToGallery,input(b.cx()),input(b.cy()),true)==id);
        }
        for(int n=36;n<=105;++n){
            float x=std::round(knobPosition(n)*scale/100)*100/scale;
            assert(sliderValue(x)==n);
        }
    }
    assert(hit(false,300,584,false)==Nothing);
    assert(hit(false,301,567,true)==Nothing);
    assert(hit(false,location(Apply).cx(),location(Apply).cy(),true)==Apply);
    assert(sliderValue(-3)==36&&sliderValue(999)==105);
    printf("All controls visible/hittable at 9 scales, 70 slider values OK\n");
    Settings s{};s.size=99;s.sound=true;s.paused=true;s.catTone=1;s.dogTone=2;s.look=7;
    Preview g;g.sync(s);
    assert(g.selected==7&&g.slots[6]==7&&g.slots[7]==12);
    g.activate(Tone+3);g.activate(Tone+5);g.activate(Card+3);
    assert(s.catTone==1&&s.dogTone==2&&s.look==7);
    g.sync(s);
    assert(g.selected==7&&g.slots[6]==7&&g.slots[7]==12);
    for(int i=0;i<14;i++){
        g.activate(i<6?Card+i:Tone+i-6);
        assert(g.selected==i&&s.look!=i);
        assert(g.apply(s));
        assert(!g.apply(s));
        assert(s.look==i&&s.size==99&&s.sound&&s.paused);
        Preview fresh;fresh.sync(s);assert(fresh.selected==i);
        if(i>=6)assert(fresh.slots[i>=10?7:6]==i);
    }
    g.activate(Card+6);assert(g.selected==9);
    g.activate(Card+7);assert(g.selected==13);
    printf("All 14 choices, isolated coats, staged selection, explicit single apply OK\n");
    for(int hz:{24,30,60,120,144}){
        for(int i=0;i<6;i++){
            g.activate(Action+i);
            assert(g.elapsed==0&&!g.paused);
            for(int tick=0;tick<4*hz;tick++){
                g.advance(1./hz);
                Pose p=g.pose();
                auto t=g.elapsed;
                assert(closeTo(t,(tick+1.)/hz));
                assert(closeTo(p.time,t+.88));
                assert(closeTo(p.angle,.91));
                if(i==1||i==2){
                    assert(closeTo(p.speed,i==1?.32:1.));
                    auto cycle=i==1?.72:.44;
                    assert(closeTo(p.phase,std::fmod(.12+t/cycle,1.)));
                    assert(closeTo(p.cycleLength,cycle));
                } else if(i==3) {
                    assert(p.paw==2&&closeTo(p.pounce,std::min(1.,std::fmod(t,1.38)/.52)));
                } else if(i==4) {
                    double v=std::fmod(t,1.58);
                    assert(closeTo(p.roll,v<.9?v/.9:0.)&&closeTo(p.rollOrigin,p.angle));
                } else if(i==5) {
                    double u=std::min(1.,t/1.34);
                    assert(closeTo(p.sleep,u*u*(3-2*u))&&closeTo(p.sleepTime,t));
                }
            }
            g.activate(Hold);assert(g.paused);
            double t=g.elapsed;g.advance(.085);assert(g.elapsed==t);
            g.rotate(.13);
            assert(closeTo(g.angle,1.04)&&g.action==(i==5?0:i));
            g.activate(Reset);assert(g.elapsed==0&&closeTo(g.angle,.91));
        }
    }
    printf("6 preview actions at 5 refresh rates, rotation, wake, pause and reset OK\n");
}

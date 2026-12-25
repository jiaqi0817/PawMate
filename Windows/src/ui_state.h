#pragma once
#include "common.h"
#include <algorithm>
#include <array>
#include <cmath>

// All drawing and input use the same Mac 0.18 logical coordinates. A single
// transform per HWND maps them to pixels, including across different monitors.
namespace pawui {
struct Box {
    float x, y, w, h;
    constexpr float cx() const { return x + w / 2; }
    constexpr float cy() const { return y + h / 2; }
    constexpr bool contains(float px, float py) const {
        return px >= x && py >= y && px < x + w && py < y + h;
    }
    constexpr Box inset(float d) const { return {x+d,y+d,w-2*d,h-2*d}; }
    constexpr Box offset(float dx,float dy) const { return {x+dx,y+dy,w,h}; }
};
constexpr int galleryW=910, galleryH=650, deskW=420, deskH=402;
constexpr Box stage{24,67,490,403};
constexpr Box hero{stage.cx()-193,stage.cy()-182,386,386};
constexpr Box card(int i) {
    return {536.f+181*(i%2),67.f+133*(i/2),169.f,i<6?121.f:160.f};
}
constexpr Box swatch(int i) {
    auto b=card(6+i/4);
    return {b.cx()-60+30*(i%4),b.y+b.h-43,30,30};
}
constexpr Box actionBox(int i) {
    return {29.f+i*75+(i>3?30:0),490.f,i==3?105.f:75.f,40.f};
}
enum {
    Nothing=0, Card=1, Tone=9, Action=17, Reset=23, Hold, ToSettings, Apply, Rotate,
    ToGallery, SizeSlider, Audio, ToggleDesktop, ExitApp
};
constexpr Box location(int id) {
    if(id>=Card&&id<Tone) return card(id-Card);
    if(id>=Tone&&id<Action) return swatch(id-Tone);
    if(id>=Action&&id<Reset) return actionBox(id-Action);
    switch(id){
        case Reset:return {421,84,34,34};
        case Hold:return {463,84,34,34};
        case ToSettings:return {778,15,108,35};
        case Apply:return {280,569,234,55};
        case Rotate:return stage;
        case ToGallery:return {284,40,112,38};
        case SizeSlider:return {61,176,285,36};
        case Audio:return {43,235,333,64};
        case ToggleDesktop:return {22,333,223,46};
        case ExitApp:return {257,333,141,46};
        default:return {};
    }
}
constexpr int hit(bool desk,float x,float y,bool canApply) {
    if(!desk) {
        // Swatches live inside cards and take precedence.
        for(int i=Tone;i<Action;++i) if(location(i).contains(x,y)) return i;
    }
    for(int i=desk?ToGallery:Card;i<=(desk?ExitApp:Rotate);++i)
        if((i!=Apply||canApply)&&location(i).contains(x,y)) return i;
    return Nothing;
}
inline int sliderValue(float x) {
    return std::clamp(int(std::lround(36+(x-65)*69/277)),36,105);
}
inline float knobPosition(int v) {
    return 65.f+277.f*(v-36)/69.f;
}

struct Preview {
    static constexpr double initial=.91;
    std::array<int,8> slots{0,1,2,3,4,5,6,10};
    int selected=6, action=0;
    bool paused=false;
    double angle=initial, elapsed=0;
    void sync(const Settings& s) {
        slots[6]=6+std::clamp(s.catTone,0,3);
        slots[7]=10+std::clamp(s.dogTone,0,3);
        select(s.look);
    }
    void select(int id) {
        if(id<0 || id>=14) return;
        if(id>=6) slots[id<10?6:7]=id;
        if(selected!=id) { selected=id; elapsed=0; }
    }
    void activate(int id) {
        if(id>=Card && id<Tone) select(slots[id-Card]);
        else if(id>=Tone && id<Action) select(6+id-Tone);
        else if(id>=Action && id<Reset) {action=id-Action;elapsed=0;paused=false;}
        else if(id==Hold) paused=!paused;
        else if(id==Reset) {angle=initial;elapsed=0;}
    }
    void rotate(double delta) {
        if(action==5) {action=0;elapsed=0;}
        angle=std::atan2(std::sin(angle+delta),std::cos(angle+delta));
    }
    bool apply(Settings& s) {
        if(selected==s.look) return false;
        s.look=selected;
        if(selected>=10) s.dogTone=selected-10;
        else if(selected>=6) s.catTone=selected-6;
        sync(s);
        return true;
    }
    int rate() const { return action==0||action==5 ? 24:30; }
    void advance(double dt) {
        if(!paused) elapsed+=std::clamp(dt,0.,.085);
    }
    Pose pose() const {
        Pose p{};
        p.angle=angle;p.phase=.12;p.time=elapsed+.88;
        if(action==1||action==2) {
            p.speed=action==1?.32:1;
            p.cycleLength=action==1?.72:.44;
            p.phase=std::fmod(.12+elapsed/p.cycleLength,1.);
        } else if(action==3) {
            p.paw=2;
            p.pounce=std::min(1.,std::fmod(elapsed,1.38)/.52);
        } else if(action==4) {
            double u=std::fmod(elapsed,1.58);
            p.roll=u<.9?u/.9:0;
            p.rollOrigin=angle;
        } else if(action==5) {
            double u=std::min(1.,elapsed/1.34);
            p.sleep=u*u*(3-2*u);
            p.sleepTime=elapsed;
        }
        return p;
    }
};
} // namespace pawui

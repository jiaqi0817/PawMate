#pragma once
#include <string>
#include <cmath>
#include <algorithm>
// Windows and the original 0.18 renderer share exactly the same camera and pose parameters.
struct Pose {
    double angle=2.42, speed=0, phase=0, time=0, hit=0;
    bool dragging=false;
    double roll=0, sleep=0;
    int paw=0;
    double tailPace=NAN, tailYaw=NAN, tuck=NAN, assist=NAN, rollOrigin=NAN, cycleLength=.5;
    double headLead=0, steer=0, pivot=0, offsetX=0, offsetY=0, settle=0, followThrough=0;
    double sleepTime=NAN, pounce=0, pounceWeight=1, anticipation=0, gather=0;
};
inline void makeUniforms(const Pose& p,int look,float* data){
    auto ease=[](double x){x=std::clamp(x,0.,1.);return x*x*(3-2*x);};
    auto value=[](double x,double d){return std::isfinite(x)?x:d;};
    double u[28]={
        p.angle,p.speed,p.phase,std::fmod(p.time,4096.),
        !std::isfinite(p.assist)&&p.dragging?1.:p.hit,value(p.assist,p.dragging?1.:0.),p.roll,p.sleep,
        value(p.tailPace,ease((p.speed-.36)/.60)),value(p.tailYaw,std::cos(p.angle)),value(p.tuck,ease(std::min(p.roll,1.-p.roll)/.20)),double(p.paw),
        look==1||look>=10?1.:0.,double(look<6?look:(look-6)%4),value(p.rollOrigin,p.angle),p.cycleLength,
        p.headLead,p.steer,p.pivot,value(p.sleepTime,p.time),
        p.offsetX,p.offsetY,p.settle,p.followThrough,
        p.pounce,p.pounceWeight,p.anticipation,p.gather
    };
    for(int i=0;i<28;i++)data[i]=float(u[i]);
}
struct Settings {int look=6,catTone=0,dogTone=0,size=58;bool sound=false,paused=false;};
extern Settings prefs;
extern const wchar_t* const petNames[14];
void settingsChanged();
void requestQuit();
void playEffect(int id);
double monotime();
std::wstring assetPath(const std::wstring& relative);
bool renderPet(const Pose& pose,int look,int side,unsigned char *bgra);


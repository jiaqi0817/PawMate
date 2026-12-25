// Send one row per frame, matching the Windows host in physical screen pixels.
// For exact comparison, use Mac's 105-point view on a 2x monitor.
#include "motion.h"
#include <iomanip>
#include <iostream>
int main() {
    Motion m;
    std::cout << std::setprecision(17);
    double now,x,y,icon,scale;
    int reset,buttons,action;
    while(std::cin>>reset>>now>>x>>y>>buttons>>icon>>scale>>action){
        double unit=105*scale;
        x*=scale;
        y=(1080-y)*scale;
        if (reset) m.reset(now,x,y,unit,scale);
        switch(action){
            case 1: m.down(now,x,y,0);break;
            case 2: m.up(now,x,y,0,1);break;
            case 3: m.down(now,x,y,0,2);break;
            case 4: m.up(now,x,y,0,2);break;
            case 5: m.down(now,x,y,1);break;
            case 6: m.up(now,x,y,1,1);break;
            case 7: m.key(now,x,y);break;
            case 8: m.wheel(now,120);break;
            case 9: m.roll(now);break;
            case 10: m.pounce(now,x,y);break;
            case 11: m.nap(now);break;
        }
        auto f=m.tick(now,x,y,buttons,0,0,1920*scale,1080*scale,unit,scale,icon*scale);
        auto &p=f.pose;
        std::cout<<f.alpha<<" "<<f.sound<<" "<<f.x/scale<<" "<<1080-f.y/scale<<" "
            <<p.angle<<" "<<p.speed<<" "<<p.phase<<" "<<p.tailPace<<" "<<p.tailYaw<<" "
            <<p.cycleLength<<" "<<p.headLead<<" "<<p.steer<<" "<<p.pivot<<" "
            <<p.hit<<" "<<p.assist<<" "<<p.roll<<" "<<p.tuck<<" "<<p.sleep<<" "
            <<p.dragging<<" "<<p.paw<<" "<<p.pounce<<" "<<p.pounceWeight<<" "
            <<p.anticipation<<" "<<p.gather<<" "<<p.settle<<" "<<p.followThrough<<"\n";
    }
}

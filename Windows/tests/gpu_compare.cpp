#include "common.h"
#include "gpu.h"
#include <cassert>
#include <chrono>
#include <vector>
#include <cstdio>

struct Sample { const char* name; int side; Pose pose; };
static std::vector<Sample> poses(){
    std::vector<Sample> out;
    Pose p;
    p.angle=.91;p.phase=.12;p.time=.88;
    out.push_back({"desktop",105,p});
    out.push_back({"retina",210,p});
    p.angle=3.141592653589793/2;out.push_back({"front",210,p});
    p.angle=.91;out.push_back({"gallery",356,p});
    p=Pose{};p.angle=2.2;p.speed=.28;p.phase=.25;p.time=.18;p.cycleLength=.72;out.push_back({"walk",128,p});
    p=Pose{};p.angle=.17;p.speed=1;p.phase=.945;p.time=.5;p.cycleLength=.44;out.push_back({"run",210,p});
    p=Pose{};p.angle=4.8;p.speed=.76;p.phase=.43;p.time=1.18;p.tailPace=1;p.tailYaw=.8;p.headLead=.32;p.steer=.9;p.pivot=.52;p.followThrough=.8;out.push_back({"turn",144,p});
    p=Pose{};p.angle=2.47;p.time=.115;p.hit=1;p.paw=0;out.push_back({"tap",105,p});
    p=Pose{};p.angle=.12;p.speed=.56;p.phase=.5;p.time=.5;p.hit=1;p.dragging=true;p.paw=1;p.assist=1;out.push_back({"drag",210,p});
    p=Pose{};p.angle=2.84;p.time=.104;p.paw=2;p.pounce=.20;out.push_back({"pounce_lift",210,p});
    p=Pose{};p.angle=.3;p.time=.1664;p.paw=2;p.pounce=.32;out.push_back({"pounce_land",210,p});
    p=Pose{};p.angle=2.84;p.time=.45;p.roll=.5;p.rollOrigin=2.84;out.push_back({"roll",128,p});
    p=Pose{};p.angle=.9;p.time=.6;p.sleep=.6;p.sleepTime=.6;out.push_back({"sleep_entry",128,p});
    p=Pose{};p.angle=.9;p.time=1.2;p.sleep=1;p.sleepTime=1.2;out.push_back({"sleep",210,p});
    return out;
}
using Clock=std::chrono::steady_clock;
double ms(Clock::time_point t){return std::chrono::duration<double,std::milli>(Clock::now()-t).count();}
int main(int argc,char** argv){
    const bool files=argc>=2;
    std::vector<unsigned char> pixels(4*1024*1024);
    auto t=Clock::now();
    std::vector<Sample> frames=poses();
    assert(!gpuRender(Pose{},14,105,pixels.data()));
    assert(!gpuRender(Pose{},0,0,pixels.data()));
    assert(!gpuRender(Pose{},6,105,nullptr));
    if(!gpuRender(Pose{},6,105,pixels.data())){
        std::fprintf(stderr,"OpenGL initialization failed\n");return 2;
    }
    std::printf("cold start %.1fms\n",ms(t));
    t=Clock::now();
    if(!gpuRender(Pose{},0,105,pixels.data()))return 3;
    std::printf("first switch %.1fms\n",ms(t));
    for(int i=0;i<14;++i){
        int look=i%2?i/2:13-i/2;
        for(const auto& sample:frames){
            if(!gpuRender(sample.pose,look,sample.side,pixels.data()))return 4;
            int solid=0;
            for(int j=0;j<sample.side*sample.side*4;j+=4){
                if(pixels[j+3]==255)++solid;
                if(std::max({pixels[j],pixels[j+1],pixels[j+2]})>pixels[j+3])return 5;
            }
            if(solid<sample.side*sample.side/24||pixels[3]>0||pixels[sample.side*sample.side*4-1]>0)return 6;
            if(files){
                char name[512];
                std::snprintf(name,sizeof(name),"%s/%d-%s.bgra",argv[1],look,sample.name);
                FILE* f=std::fopen(name,"wb");
                if(!f)return 7;
                std::fwrite(pixels.data(),4,sample.side*sample.side,f);
                std::fclose(f);
            }
        }
    }
    for(int side:{105,210,356,540}){
        std::vector<double> elapsed;
        for(int k=0;k<80;k++){
            Pose p=frames[5].pose;
            p.time=k/60.;p.phase=fmod(.16+k/26.4,1.);
            auto start=Clock::now();
            if(!gpuRender(p,k%14,side,pixels.data()))return 8;
            elapsed.push_back(ms(start));
        }
        std::sort(elapsed.begin(),elapsed.end());
        std::printf("side %d median %.3fms 95th %.3fms\n",side,elapsed[40],elapsed[75]);
    }
    gpuShutdown();
    if(!gpuRender(Pose{},3,90,pixels.data()))return 9;
    gpuShutdown();
    std::printf("PASS 14 looks x 14 states, transparent background, alpha, switching, restart\n");
}

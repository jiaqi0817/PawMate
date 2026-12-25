#include "render.h"
#include "gpu.h"
#include <webp/decode.h>
#include <cstdio>
#include <memory>
#include <vector>
#include <cstdint>

namespace {
constexpr int Cell=160, Side=16*Cell;
struct Atlas {
    int id=-1;
    std::vector<uint8_t> pixels;
    bool open(int look){
        if(id==look)return true;
        const auto path=assetPath(L"atlas\\"+std::to_wstring(look)+L".webp");
        std::unique_ptr<FILE,decltype(&fclose)> f(_wfopen(path.c_str(),L"rb"),&fclose);
        if(!f || fseek(f.get(),0,SEEK_END)!=0)return false;
        auto n=ftell(f.get());
        if(n<10||n>1024*1024*6)return false;
        rewind(f.get());
        std::vector<uint8_t> data(n);
        if(fread(data.data(),1,n,f.get())!=size_t(n))return false;
        int w=0,h=0;
        if(!WebPGetInfo(data.data(),data.size(),&w,&h)||w!=Side||h!=Side)return false;
        id=-1;
        pixels.resize(Side*Side*4);
        if(!WebPDecodeBGRAInto(data.data(),data.size(),pixels.data(),pixels.size(),Side*4))return false;
        for(size_t k=0;k<pixels.size();k+=4){
            auto a=pixels[k+3];
            for(int i=0;i<3;i++)pixels[k+i]=uint8_t((pixels[k+i]*a+127)/255);
        }
        id=look;
        return true;
    }
};
Atlas active,preview;
struct Clip { int row; double t; bool flipped; };
Clip choose(const Pose& p){
    double angle=std::atan2(std::sin(p.angle),std::cos(p.angle));
    const double s=std::sin(angle);
    const double f=std::abs(std::cos(angle));
    const bool left=std::cos(angle)<0;
    auto phase=[](double v){return 16*(v-std::floor(v));};
    if(p.pounce>0.001&&p.pounce<.999&&p.pounceWeight>0.01)
        return {4,15*p.pounce,left};
    if(p.roll>.0001&&p.roll<.9999)return {5,15*p.roll,std::cos(std::isfinite(p.rollOrigin)?p.rollOrigin:angle)<0};
    if(p.sleep>.001){
        double t=std::isfinite(p.sleepTime)?p.sleepTime:p.time;
        return {6,p.sleep<.997?11*p.sleep:13-2*std::cos(std::max(0.,t-.8)*2.3),left};
    }
    if(p.dragging||p.assist>.01){
        if(p.assist<.99 && p.hit>.92)return {15,15*p.assist,left};
        if(p.assist<.3 && p.hit<.92)return {3,15*p.hit,left};
        return {10,phase(p.phase),left};
    }
    if(p.hit>.01)return {p.paw==1?9:3,p.hit*15,left};
    if(p.speed>.034){
        bool run=p.speed>.53;
        return {f<.57?(s>0?11:12)+(run?2:0):run?2:1,phase(p.phase),left};
    }
    if(s>.53&&s<.91 && std::abs(p.steer)<.05)return {0,phase(p.time/3.7),left};
    return {s>=0?7:8,std::asin(std::abs(s))*30./3.141592653589793,left};
}
}

// Software path uses original-rig poses only, with no decoding dependency on
// OS-installed codecs. Two cached looks keep preview and desktop independent.
bool atlasRender(const Pose& p,int look,int side,unsigned char* out){
    if(look<0||look>=14||!out||side<=0||side>2048)return false;
    Atlas& a=look==prefs.look?active:preview;
    if(!a.open(look))return false;
    auto clip=choose(p);
    int col=int(std::round(clip.t))&15;
    const auto* src=a.pixels.data()+4*(Cell*clip.row*Side+col*Cell);
    const double step=double(Cell)/side;
    for(int y=0;y<side;y++){
        double v=std::clamp((y+.5)*step-.5-p.offsetY*Cell/100.,0.,Cell-1.001);
        int yi=int(v),fy=int((v-yi)*256);
        const auto* line=src+yi*(4*Side);
        for(int x=0;x<side;x++){
            double u=(x+.5)*step-.5-p.offsetX*Cell/100.;
            u=std::clamp(clip.flipped?Cell-1.-u:u,0.,Cell-1.001);
            int xi=int(u),fx=int((u-xi)*256);
            const auto* px=line+xi*4;
            for(int c=0;c<4;c++,px++){
                int a=px[0]*(256-fx)+px[4]*fx;
                int b=px[4*Side]*(256-fx)+px[4*Side+4]*fx;
                *out++=uint8_t((a*(256-fy)+b*fy+32768)>>16);
            }
        }
    }
    return true;
}
bool renderPet(const Pose& p,int look,int side,unsigned char* out){
    return gpuRender(p,look,side,out)||atlasRender(p,look,side,out);
}
void finishRendering(){gpuShutdown();active={};preview={};}


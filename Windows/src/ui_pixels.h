#pragma once
#include <vector>
#include <cstdint>
#include <cmath>
#include <algorithm>

namespace pawui {
// Both the GL and software renderers return a tightly packed top-down
// premultiplied BGRA texture. Composite the small animated area only.
// All intermediate products fit in a 32-bit pair of unsigned channels.
using Pixel=std::uint32_t;
inline Pixel over(Pixel src, Pixel dst) {
    unsigned a=src>>24;
    if(!a)return dst;
    if(a==255)return src;
    constexpr Pixel pairs=0xff00ff;
    auto rb=(dst&pairs)*(255-a)+0x800080;
    auto g=((dst>>8)&255)*(255-a)+128;
    rb=(rb+((rb>>8)&pairs))>>8;
    g=(g+(g>>8))>>8;
    return (src+(rb&pairs)+(g<<8))|0xff000000;
}
inline Pixel interp(Pixel a, Pixel b, unsigned w) {
    constexpr Pixel mask=0xff00ff;
    Pixel lo=((a&mask)*(256-w)+(b&mask)*w+0x800080)>>8;
    Pixel hi=((a>>8&mask)*(256-w)+(b>>8&mask)*w+0x800080);
    return (lo&mask)|(hi&0xff00ff00);
}
struct Map {
    int i;
    unsigned w;
    Map(int p,int src,int dst) {
        double v=std::clamp((p+.5)*src/dst-.5,0.,src-1.);
        i=std::min(int(v),src-2);
        w=unsigned(std::lround(256*(v-i)));
    }
};
inline void combine(const Pixel* pixels,int side,const Pixel* base,const Pixel* overlay,
                    Pixel* out,int stride,int left,int top,int w,int h) {
    const bool exact=side==w&&side==h;
    std::vector<Map> xs;
    if(!exact){
        xs.reserve(w);
        for(int x=0;x<w;x++)xs.emplace_back(x,side,w);
    }
    for(int y=0;y<h;++y){
        int offset=(y+top)*stride+left;
        const Pixel *a=base+offset,*b=overlay+offset;
        Pixel *dst=out+offset;
        if(exact){
            const Pixel* line=pixels+y*side;
            for(int x=0;x<w;++x)dst[x]=over(b[x],over(line[x],a[x]));
        } else {
            Map m(y,side,h);
            auto row=pixels+m.i*side;
            for(int x=0;x<w;++x) {
                const auto& k=xs[x];
                const auto px=row+k.i;
                const Pixel v=interp(interp(px[0],px[1],k.w),interp(px[side],px[side+1],k.w),m.w);
                dst[x]=over(b[x],over(v,a[x]));
            }
        }
    }
}
} // namespace pawui


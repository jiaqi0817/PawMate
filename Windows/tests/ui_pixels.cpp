#include "ui_pixels.h"
#include <array>
#include <cassert>
#include <cstdio>
using namespace pawui;
int main(){
    for(unsigned a=0;a<256;++a)for(unsigned j=0;j<256;++j){
        Pixel src=a<<24 | a<<16 | (a/2)<<8 | (a/3);
        Pixel dst=0xff000000 | ((255-j)<<16) | (j<<8) | (j/4);
        auto val=over(src,dst);
        for(unsigned n:{0,8,16}) {
            unsigned x=(src>>n)&255,y=(dst>>n)&255;
            assert(((val>>n)&255)==x+(y*(255-a)+127)/255);
            for(unsigned w:{0,1,64,128,151,255,256})
                assert(((interp(src,dst,w)>>n)&255)==(x*(256-w)+y*w+128)/256);
        }
    }
    std::array<Pixel,4> src{0xff123456,0xff645321,0xff98abce,0xffedffdc};
    std::array<Pixel,20> transparent{},out{},bg{};
    combine(src.data(),2,bg.data(),transparent.data(),out.data(),5,1,1,3,3);
    assert(out[6]==src[0]&&out[8]==src[1]&&out[16]==src[2]&&out[18]==src[3]);
    std::puts("UI premultiplied compositing, alpha and bilinear scaling passed");
}

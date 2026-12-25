#include "gpu.h"
#include "common.h"
#include <windows.h>
#include <cstdio>
#include <vector>
#include <chrono>
#include <cassert>
using Clock = std::chrono::steady_clock;
static double elapsed(Clock::time_point t){
    return std::chrono::duration<double,std::milli>(Clock::now()-t).count();
}
static void pump(){
    MSG msg;
    while(PeekMessageW(&msg,nullptr,0,0,PM_REMOVE)){
        assert(msg.message!=WM_QUIT);
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}
static void clean(){
    assert(!wglGetCurrentContext());
    WNDCLASSW wc{};
    assert(!GetClassInfoW(GetModuleHandleW(nullptr),L"PawMate.OffscreenGL.018",&wc));
}
int main(){
    std::vector<unsigned char> bgra(210*210*4);
    std::vector<unsigned char> first;
    for(int iter=0;iter<5;iter++){
        auto start=Clock::now();
        gpuWarmup();
        gpuWarmup();
        double startup=elapsed(start);
        int skipped=0;
        if(iter!=1&&iter!=3){
            while(!gpuRender(Pose{},0,210,bgra.data())){
                ++skipped;
                if(elapsed(start)>30000)return 2;
                pump();Sleep(5);
            }
            assert(wglGetCurrentContext()!=nullptr);
            if(!first.empty())assert(first==bgra);
            first=bgra;
            for(int look=0;look<14;look++){
                assert(gpuRender(Pose{},look,105,bgra.data()));
                int solid=0;
                for(int i=0;i<105*105;i++)if(bgra[4*i+3]==255)solid++;
                assert(solid>750);
            }
        } else if(iter==3)Sleep(30);
        double running=elapsed(start);
        gpuShutdown();
        gpuShutdown();
        clean();
        std::printf("trial %d init %.1fms fallbacks %d ready/quit %.1fms shutdown %.1fms\n",iter, startup,skipped,running,elapsed(start)-running);
        std::fflush(stdout);
    }
    std::puts("PASS rendering after worker to owner transfer; immediate and mid-initialization exit; repeated teardown");
}

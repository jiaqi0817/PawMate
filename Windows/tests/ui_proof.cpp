// Cross-build test harness. Run in an isolated Wine prefix from project root.
// No keyboard/desktop hooks, no settings persistence, and no visible windows.
#include "ui.h"
#include "common.h"
#include "render.h"
#include "gpu.h"
#include <cstdio>
#include <cstdlib>
Settings prefs;
const wchar_t* const petNames[14]={L"三花猫",L"比熊犬",L"小熊猫",L"垂耳兔",L"雪狐",L"大熊猫",L"墨黑猫",L"橘子猫",L"蓝灰猫",L"奶茶猫",L"焦糖犬",L"可可犬",L"芝麻犬",L"奶油犬"};
#ifdef PAWMATE_TEST_SOFTWARE
bool gpuRender(const Pose&,int,int,unsigned char*){ return false; }
void gpuShutdown(){}
#endif
std::wstring assetPath(const std::wstring& path){return L"assets\\"+path;}
void settingsChanged(){std::abort();}
void requestQuit(){std::abort();}
void playEffect(int){std::abort();}
double monotime(){return 0;}
int main(){
    bool ok=uiProof(L".build\\ui");
    uiShutdown();
    finishRendering();
    std::printf("UI proof %s\n",ok?"ok":"failed");
    return ok?0:1;
}

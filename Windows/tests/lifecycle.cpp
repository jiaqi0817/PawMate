// Test host for our app inside a disposable Wine prefix. Only addresses the
// specific PID it creates. No system-wide input generation or screen capture.
#include <windows.h>
#include <cstdio>
#include <string>
#include <cstdlib>
#include <algorithm>
struct Probe { DWORD pid=0;HWND ctrl=0, pet=0, gallery=0;};
BOOL CALLBACK scan(HWND w,LPARAM l){
    auto& p=*reinterpret_cast<Probe*>(l);
    DWORD id=0;GetWindowThreadProcessId(w,&id);
    if(id!=p.pid)return TRUE;
    wchar_t s[96]{};GetClassNameW(w,s,96);
    if(!wcscmp(s,L"Uolaland.PawMate.Controller"))p.ctrl=w;
    if(!wcscmp(s,L"PawMate.Actor"))p.pet=w;
    if(!wcscmp(s,L"PawMate.Panel.018")&&IsWindowVisible(w))p.gallery=w;
    return TRUE;
}
int getPref(const wchar_t* key){
    DWORD v=0,n=sizeof v;
    return RegGetValueW(HKEY_CURRENT_USER,L"Software\\Uolaland\\PawMate",key,RRF_RT_DWORD,nullptr,&v,&n)==0?int(v):-1;
}
int wmain(int argc,wchar_t** argv){
    if(argc!=2 || !GetProcAddress(GetModuleHandleW(L"ntdll.dll"),"wine_get_version"))return 1;
    std::wstring cmd=L"\""+std::wstring(argv[1])+L"\" --welcome";
    STARTUPINFOW si{sizeof si};PROCESS_INFORMATION pi{};
    if(!CreateProcessW(nullptr,cmd.data(),nullptr,nullptr,FALSE,0,nullptr,nullptr,&si,&pi))return 2;
    CloseHandle(pi.hThread);
    Probe p{pi.dwProcessId};
    auto wait=[&](bool gallery){
        for(int i=0;i<130;i++){
            Sleep(60);p=Probe{pi.dwProcessId};EnumWindows(scan,(LPARAM)&p);
            if(p.ctrl&&p.pet&&IsWindowVisible(p.pet)&&bool(p.gallery)==gallery)return true;
        }
        return false;
    };
    int code=0;
    if(wait(true)){
        LONG_PTR styles=GetWindowLongPtrW(p.pet,GWL_EXSTYLE);
        LONG_PTR required=WS_EX_TRANSPARENT|WS_EX_LAYERED|WS_EX_NOACTIVATE|WS_EX_TOOLWINDOW|WS_EX_TOPMOST;
        RECT r{};GetWindowRect(p.pet,&r);
        printf("Layered actor displayed: %ld x %ld; flags %lx; gallery present\n",r.right-r.left,r.bottom-r.top,long(styles));
        if((styles&required)!=required||r.right-r.left<36)code=3;
        int before=getPref(L"Pet"),target=before==2?5:2;
        PostMessageW(p.gallery,WM_KEYDOWN,'1'+target,0);
        Sleep(420);
        if(getPref(L"Pet")!=before && before!=-1)code=4;
        PostMessageW(p.gallery,WM_KEYDOWN,VK_RETURN,0);
        for(int i=0;i<60&&getPref(L"Pet")!=target;i++)Sleep(50);
        printf("Preview and applied look: %d -> %d (expected %d)\n",before,getPref(L"Pet"),target);
        if(getPref(L"Pet")!=target)code=5;
        PostMessageW(p.gallery,WM_CLOSE,0,0);
        if(!wait(false))code=6;
        PROCESS_INFORMATION other{};
        if(!CreateProcessW(nullptr,cmd.data(),nullptr,nullptr,FALSE,0,nullptr,nullptr,&si,&other))code=7;
        else{
            if(WaitForSingleObject(other.hProcess,4500)!=WAIT_OBJECT_0||!wait(true))code=8;
            CloseHandle(other.hThread);CloseHandle(other.hProcess);
        }
    }else{
        printf("controller=%p pet=%p gallery=%p\n",p.ctrl,p.pet,p.gallery);code=9;
    }
    if(p.ctrl)PostMessageW(p.ctrl,WM_CLOSE,0,0);
    if(WaitForSingleObject(pi.hProcess,10000)!=WAIT_OBJECT_0)code=10;
    CloseHandle(pi.hProcess);printf("lifecycle status %d\n",code);return code;
}

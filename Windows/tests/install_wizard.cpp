// Isolated QA for the installer we built. Execute only in a disposable Wine prefix.
// Delivers the default command to the child dialog, never moves the system mouse.
#include <windows.h>
#include <string>
#include <cstdio>
struct State{DWORD pid;HWND dialog;bool body;};
static BOOL CALLBACK bodyTest(HWND w,LPARAM data){
    auto& st=*reinterpret_cast<State*>(data);
    wchar_t text[1800]{};
    DWORD_PTR res=0;
    SendMessageTimeoutW(w,WM_GETTEXT,1800,(LPARAM)text,SMTO_ABORTIFHUNG,500,&res);
    if(wcsstr(text,L"14")&&wcslen(text)>45)st.body=true;
    return TRUE;
}
static BOOL CALLBACK wizard(HWND w,LPARAM data){
    auto& st=*reinterpret_cast<State*>(data);DWORD pid=0;GetWindowThreadProcessId(w,&pid);
    if(st.pid!=pid||!IsWindowVisible(w))return TRUE;
    HWND ok=GetDlgItem(w,IDOK);
    if(!ok||!IsWindowVisible(ok)||!IsWindowEnabled(ok))return TRUE;
    EnumChildWindows(w,bodyTest,data);
    if(st.body)st.dialog=w;
    return TRUE;
}
int wmain(int argc,wchar_t** argv){
    if(argc!=2||!GetProcAddress(GetModuleHandleW(L"ntdll.dll"),"wine_get_version"))return 1;
    STARTUPINFOW s{sizeof s};PROCESS_INFORMATION p{};
    std::wstring cmd=L"\""+std::wstring(argv[1])+L"\"";
    if(!CreateProcessW(nullptr,cmd.data(),nullptr,nullptr,FALSE,0,nullptr,nullptr,&s,&p))return 2;
    CloseHandle(p.hThread);
    State st{p.dwProcessId,nullptr,false};
    for(int i=0;i<150&&!st.dialog;i++){Sleep(80);EnumWindows(wizard,(LPARAM)&st);}
    if(!st.dialog){puts("setup page not found");return 3;}
    puts("Setup is showing the product introduction and an enabled primary action.");
    PostMessageW(GetDlgItem(st.dialog,IDOK),BM_CLICK,0,0);
    if(WaitForSingleObject(p.hProcess,22000)!=WAIT_OBJECT_0)return 4;
    DWORD rc=0;GetExitCodeProcess(p.hProcess,&rc);CloseHandle(p.hProcess);
    printf("Setup returned %lu\n",rc);
    if(rc!=0)return 5;
    HWND ctrl=nullptr,gallery=nullptr;
    for(int i=0;i<100&&!gallery;i++){
        Sleep(80);
        ctrl=FindWindowW(L"Uolaland.PawMate.Controller",nullptr);
        if(ctrl)gallery=FindWindowW(L"PawMate.Panel.018",nullptr);
        if(gallery&&!IsWindowVisible(gallery))gallery=nullptr;
    }
    if(!gallery||!ctrl)return 6;
    DWORD p1,p2;
    GetWindowThreadProcessId(ctrl,&p1);GetWindowThreadProcessId(gallery,&p2);
    if(p1!=p2)return 7;
    puts("First launch after interactive installation: gallery visible.");
    return 0;
}

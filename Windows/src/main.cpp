// PawMate desktop host. No service, elevated privileges or network access.
// Everything, including both GL surfaces and the transparent overlay, lives
// on this thread. Raw keyboard messages are read with RID_HEADER only.
#include <windows.h>
#include <windowsx.h>
#include <commctrl.h>
#include <shellapi.h>
#include <shellscalingapi.h>
#include <mmsystem.h>
#include <string>
#include <array>
#include <vector>
#include <cstdint>
#include <cstdio>
#include <cmath>
#include "common.h"
#include "motion.h"
#include "render.h"
#include "gpu.h"
#include "ui.h"

Settings prefs;
const wchar_t* const petNames[14]={L"三花猫",L"比熊犬",L"小熊猫",L"垂耳兔",L"雪狐",L"大熊猫",L"墨黑猫",L"橘子猫",L"蓝灰猫",L"奶茶猫",L"焦糖犬",L"可可犬",L"芝麻犬",L"奶油犬"};
static std::wstring base;
std::wstring assetPath(const std::wstring& relative){return base+L"assets\\"+relative;}
double monotime(){
    static double inv=[](){LARGE_INTEGER hz; QueryPerformanceFrequency(&hz);return 1./hz.QuadPart;}();
    LARGE_INTEGER v; QueryPerformanceCounter(&v);
    return double(v.QuadPart)*inv;
}
namespace {
constexpr auto regPath=L"Software\\Uolaland\\PawMate";
constexpr auto cls=L"Uolaland.PawMate.Controller";
constexpr auto singleton=L"Local\\Uolaland.PawMate.Instance";
constexpr UINT trayMsg=WM_APP+9, reopen=WM_APP+10, shut=WM_APP+11;
enum {T_POUNCE=301,T_ROLL,T_NAP,T_REGISTER,T_SAVE,T_OPEN};
HINSTANCE instance;
HWND host=nullptr;
bool testing=false,closing=false,trackingMenu=false,pendingReset=true,dirty=false;
bool trayV4=false,trayReady=false,rawMouse=false,rawKeys=false;
HICON trayIcon=nullptr;
UINT taskCreated=0;
Motion motion;
double due=0;
int buttons=0;
struct Screen {
    HMONITOR id=nullptr;
    RECT r{};
    int hz=60;
    double scale=1.;
    int size()const {return std::clamp(int(std::round(scale*prefs.size)),36,480);}
    bool update(POINT pt){
        HMONITOR m=MonitorFromPoint(pt,MONITOR_DEFAULTTONEAREST);
        if(m==id&&id)return false;
        MONITORINFOEXW info{};
        info.cbSize=sizeof info;
        if(!GetMonitorInfoW(m,&info))return false;
        id=m;r=info.rcMonitor;
        UINT dx=96,dy=96;
        scale=SUCCEEDED(GetDpiForMonitor(m,MDT_EFFECTIVE_DPI,&dx,&dy))?std::clamp(dx/96.,.75,5.):1.;
        DEVMODEW mode{};mode.dmSize=sizeof mode;
        hz=EnumDisplaySettingsW(info.szDevice,ENUM_CURRENT_SETTINGS,&mode)&&mode.dmDisplayFrequency>=24?
            std::clamp(int(mode.dmDisplayFrequency),24,144):60;
        return true;
    }
} screen;

int readPref(const wchar_t* name,int fallback,int lo,int hi){
    DWORD n=sizeof(DWORD),v=0;
    if(RegGetValueW(HKEY_CURRENT_USER,regPath,name,RRF_RT_DWORD,nullptr,&v,&n)!=ERROR_SUCCESS ||
       v>DWORD(hi)||v<DWORD(lo))return fallback;
    return int(v);
}
void save(){
    if(testing||!dirty)return;
    HKEY key=nullptr;
    if(RegCreateKeyExW(HKEY_CURRENT_USER,regPath,0,nullptr,0,KEY_SET_VALUE,nullptr,&key,nullptr)!=ERROR_SUCCESS)return;
    auto put=[&](const wchar_t* name,DWORD value){RegSetValueExW(key,name,0,REG_DWORD,(BYTE*)&value,sizeof value);};
    put(L"Pet",prefs.look);put(L"CatCoat",prefs.catTone);put(L"DogCoat",prefs.dogTone);
    put(L"Sound",prefs.sound);put(L"Size",prefs.size);put(L"Welcomed",1);
    RegCloseKey(key);dirty=false;
}
bool load(){
    prefs.look=readPref(L"Pet",6,0,13);prefs.catTone=readPref(L"CatCoat",0,0,3);
    prefs.dogTone=readPref(L"DogCoat",0,0,3);prefs.size=readPref(L"Size",58,36,105);
    prefs.sound=readPref(L"Sound",0,0,1)!=0;
    return !readPref(L"Welcomed",0,0,1);
}

struct Overlay {
    HWND win=nullptr;
    HDC dc=nullptr;
    HBITMAP dib=nullptr;
    HGDIOBJ old=nullptr;
    unsigned char* bits=nullptr;
    bool visible=false;
    int side=0;
    std::vector<unsigned char> super;
    bool open(){
        WNDCLASSW wc{};
        wc.hInstance=instance;wc.lpszClassName=L"PawMate.Actor";
        wc.lpfnWndProc=[](HWND w,UINT m,WPARAM a,LPARAM b)->LRESULT {
            if(m==WM_NCHITTEST)return HTTRANSPARENT;
            if(m==WM_MOUSEACTIVATE)return MA_NOACTIVATE;
            if(m==WM_ERASEBKGND)return TRUE;
            return DefWindowProcW(w,m,a,b);
        };
        RegisterClassW(&wc);
        win=CreateWindowExW(WS_EX_LAYERED|WS_EX_TOPMOST|WS_EX_TRANSPARENT|WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE,
                wc.lpszClassName,L"",WS_POPUP,0,0,1,1,nullptr,nullptr,instance,nullptr);
        dc=CreateCompatibleDC(nullptr);
        return win&&dc;
    }
    bool resize(int n){
        if(side==n&&bits)return true;
        BITMAPINFO bmp{};
        auto& h=bmp.bmiHeader;h.biSize=sizeof h;h.biWidth=n;h.biHeight=-n;
        h.biPlanes=1;h.biBitCount=32;h.biCompression=BI_RGB;
        void *px=nullptr;
        auto next=CreateDIBSection(dc,&bmp,DIB_RGB_COLORS,&px,nullptr,0);
        if(!next||!px)return false;
        auto prev=SelectObject(dc,next);
        if(dib)DeleteObject(dib);else old=prev;
        dib=next;bits=(unsigned char*)px;side=n;
        return true;
    }
    void hide(){if(visible){ShowWindow(win,SW_HIDE);visible=false;}}
    bool show(const MotionFrame& f,int n,bool raise){
        if(f.alpha<=0){hide();return true;}
        if(!resize(n))return false;
        if(n<106){
            // Supersample short desktop edges to preserve the outline on 1x displays.
            int s=n*2;
            super.resize(size_t(s)*s*4);
            if(!renderPet(f.pose,prefs.look,s,super.data()))return false;
            auto *dst=bits;
            for(int y=0;y<n;y++){
                auto* row=super.data()+2*y*s*4;
                for(int x=0;x<n;x++,row+=8)for(int c=0;c<4;c++)
                    *dst++=(row[c]+row[c+4]+row[c+4*s]+row[c+4*s+4]+2)/4;
            }
        }else if(!renderPet(f.pose,prefs.look,n,bits))return false;
        POINT at{f.left,f.top},origin{0,0};SIZE size{n,n};
        BLENDFUNCTION blend{AC_SRC_OVER,0,BYTE(std::clamp(int(f.alpha*255+.5),0,255)),AC_SRC_ALPHA};
        if(!UpdateLayeredWindow(win,nullptr,&at,&size,dc,&origin,0,&blend,ULW_ALPHA))return false;
        if(!testing&&(!visible||raise)){
            SetWindowPos(win,HWND_TOPMOST,0,0,0,0,SWP_SHOWWINDOW|SWP_NOACTIVATE|SWP_NOMOVE|SWP_NOSIZE);
            visible=true;
        }
        return true;
    }
    void close(){
        if(dc&&old)SelectObject(dc,old);
        if(dib)DeleteObject(dib);
        if(dc)DeleteDC(dc);
        if(win)DestroyWindow(win);
        win=nullptr;dc=nullptr;bits=nullptr;dib=nullptr;old=nullptr;
    }
} overlay;

void tray(DWORD command){
    NOTIFYICONDATAW n{};n.cbSize=sizeof n;n.hWnd=host;n.uID=1;
    n.uCallbackMessage=trayMsg;n.uFlags=NIF_MESSAGE|NIF_ICON|NIF_TIP|NIF_SHOWTIP;
    n.hIcon=trayIcon;
    swprintf(n.szTip,128,L"爪印伙伴 · %ls%ls\n单击选择伙伴，右键打开菜单",petNames[prefs.look],prefs.paused?L"（暂停）":L"");
    BOOL ok=Shell_NotifyIconW(command,&n);
    if(command==NIM_ADD){
        trayReady=ok;
        if(ok){n.uVersion=NOTIFYICON_VERSION_4;trayV4=Shell_NotifyIconW(NIM_SETVERSION,&n)!=FALSE;KillTimer(host,T_REGISTER);}
        else if(!testing)SetTimer(host,T_REGISTER,2500,nullptr);
    }else if(command==NIM_DELETE)trayReady=false;
    else if(command==NIM_MODIFY&&!ok&&!closing)tray(NIM_ADD);
}

void menu(){
    if(trackingMenu)return;
    trackingMenu=true;
    HMENU m=CreatePopupMenu();
    AppendMenuW(m,MF_STRING|MF_DISABLED,0,(std::wstring(L"爪印伙伴  ·  ")+petNames[prefs.look]).c_str());
    AppendMenuW(m,MF_SEPARATOR,0,nullptr);
    AppendMenuW(m,MF_STRING,1,L"选择伙伴…");
    AppendMenuW(m,MF_STRING,2,L"桌面设置…");
    SetMenuDefaultItem(m,1,FALSE);
    AppendMenuW(m,MF_SEPARATOR,0,nullptr);
    UINT flags=MF_STRING|(prefs.paused?MF_GRAYED:0);
    AppendMenuW(m,flags,3,L"双爪扑拍");
    AppendMenuW(m,flags,4,L"打个滚");
    AppendMenuW(m,flags,5,L"打个盹");
    AppendMenuW(m,MF_SEPARATOR,0,nullptr);
    AppendMenuW(m,MF_STRING|(prefs.sound?MF_CHECKED:0),6,L"互动音效");
    AppendMenuW(m,MF_STRING,7,prefs.paused?L"继续陪伴":L"暂停陪伴");
    AppendMenuW(m,MF_SEPARATOR,0,nullptr);
    AppendMenuW(m,MF_STRING,8,L"退出爪印伙伴");
    POINT pt{};GetCursorPos(&pt);
    SetForegroundWindow(host);
    int pick=TrackPopupMenu(m,TPM_NONOTIFY|TPM_RETURNCMD|TPM_RIGHTBUTTON|TPM_BOTTOMALIGN,
                            pt.x,pt.y,0,host,nullptr);
    DestroyMenu(m);
    PostMessageW(host,WM_NULL,0,0);
    trackingMenu=false;buttons=0;due=0;
    switch(pick){
        case 1:uiOpen(false);break;
        case 2:uiOpen(true);break;
        case 3:SetTimer(host,T_POUNCE,460,nullptr);break;
        case 4:SetTimer(host,T_ROLL,450,nullptr);break;
        case 5:SetTimer(host,T_NAP,550,nullptr);break;
        case 6:prefs.sound=!prefs.sound;settingsChanged();playEffect(2);break;
        case 7:prefs.paused=!prefs.paused;settingsChanged();break;
        case 8:requestQuit();break;
    }
}


struct Input {
    struct Click {double at=-10; POINT start{};int count=1;bool valid=false;};
    Click click[2];
    bool swap=false;
    double icon=0,lastEdge[2]={-10,-10};
    bool downInFiles=false;
    DWORD lastInputTick=0;
    POINT lastLocation{};
    double lastPointerTime=0;
    void reset(){
        click[0]={};click[1]={};buttons=0;icon=0;swap=GetSystemMetrics(SM_SWAPBUTTON);
    }
    void activate(){
        if(testing)return;
        RAWINPUTDEVICE mouse{1,2,RIDEV_INPUTSINK,host},keyboard{1,6,RIDEV_INPUTSINK,host};
        rawMouse=RegisterRawInputDevices(&mouse,1,sizeof(mouse));
        rawKeys=RegisterRawInputDevices(&keyboard,1,sizeof(keyboard));
        reset();
    }
    void stop(){
        if(rawMouse){RAWINPUTDEVICE m{1,2,RIDEV_REMOVE,nullptr};RegisterRawInputDevices(&m,1,sizeof m);}
        if(rawKeys){RAWINPUTDEVICE k{1,6,RIDEV_REMOVE,nullptr};RegisterRawInputDevices(&k,1,sizeof k);}
        rawMouse=rawKeys=false;
        reset();
    }
    void edge(int b,bool down,POINT pt,double now){
        if(b<0||b>1||down==bool(buttons&(1<<b)))return;
        lastEdge[b]=now;
        auto& c=click[b];
        int rx=std::max(2,GetSystemMetrics(SM_CXDOUBLECLK)/2),ry=std::max(2,GetSystemMetrics(SM_CYDOUBLECLK)/2);
        if(down){
            bool twice=c.valid&&now-c.at<=GetDoubleClickTime()/1000.&&
                std::abs(c.start.x-pt.x)<=rx&&std::abs(c.start.y-pt.y)<=ry;
            c={now,pt,twice?2:1,!twice};
            click[1-b].valid=false;
            buttons|=1<<b;
            if(b==0){
                auto w=GetAncestor(WindowFromPoint(pt),GA_ROOT);
                wchar_t clsName[80]{};
                GetClassNameW(w,clsName,80);
                downInFiles= !wcscmp(clsName,L"CabinetWClass")||!wcscmp(clsName,L"ExploreWClass");
                bool desktop=!wcscmp(clsName,L"Progman")||!wcscmp(clsName,L"WorkerW");
                icon=(desktop?48.:downInFiles?42.:0.)*screen.scale;
            }
            motion.down(now,pt.x,pt.y,b,c.count);
        }else{
            if(std::abs(c.start.x-pt.x)>rx||std::abs(c.start.y-pt.y)>ry)c.valid=false;
            buttons&=~(1<<b);
            motion.up(now,pt.x,pt.y,b,c.count);
        }
        due=0;
    }
    void raw(HRAWINPUT msg){
        if(trackingMenu||prefs.paused||closing||testing)return;
        RAWINPUTHEADER h{};
        UINT n=sizeof h;
        if(GetRawInputData(msg,RID_HEADER,&h,&n,sizeof h)!=sizeof h)return;
        POINT at{};if(!GetCursorPos(&at))return;
        double now=monotime();
        if(h.dwType==RIM_TYPEKEYBOARD){
            // Only the category was requested. Neither scan codes nor characters are read.
            motion.key(now,at.x,at.y);
            click[0].valid=click[1].valid=false;
            if(!buttons)overlay.hide();
            due=0;
            return;
        }
        if(h.dwType!=RIM_TYPEMOUSE)return;
        RAWINPUT ev{};n=sizeof ev;
        if(GetRawInputData(msg,RID_INPUT,&ev,&n,sizeof h)==UINT(-1)||ev.header.dwType!=RIM_TYPEMOUSE)return;
        auto flags=ev.data.mouse.usButtonFlags;
        if(flags&RI_MOUSE_LEFT_BUTTON_DOWN)edge(swap?1:0,true,at,now);
        if(flags&RI_MOUSE_LEFT_BUTTON_UP)edge(swap?1:0,false,at,now);
        if(flags&RI_MOUSE_RIGHT_BUTTON_DOWN)edge(swap?0:1,true,at,now);
        if(flags&RI_MOUSE_RIGHT_BUTTON_UP)edge(swap?0:1,false,at,now);
        if(flags&(RI_MOUSE_WHEEL|RI_MOUSE_HWHEEL))motion.wheel(now,short(ev.data.mouse.usButtonData));
        lastPointerTime=now;
        if(flags||due-now>.018)due=0;
    }
    void poll(POINT at,double now){
        // Repair a release lost to a display transition, and support virtual mice.
        for(int i=0;i<2;i++){
            int vk=(i^int(swap))?VK_RBUTTON:VK_LBUTTON;
            bool down=(GetAsyncKeyState(vk)&0x8000)!=0;
            if(now-lastEdge[i]>.012)edge(i,down,at,now);
        }
        // Remote sessions can decline raw input. Infer activity at a stationary
        // cursor from timing only; never query any keyboard key's value.
        if(!rawKeys){
            LASTINPUTINFO i{sizeof(LASTINPUTINFO),0};
            if(GetLastInputInfo(&i)){
                if(lastInputTick&&i.dwTime!=lastInputTick&&now-lastPointerTime>.05&&
                   at.x==lastLocation.x&&at.y==lastLocation.y&&!buttons&&
                   now-lastEdge[0]>.05&&now-lastEdge[1]>.05)motion.key(now,at.x,at.y);
                lastInputTick=i.dwTime;lastLocation=at;
            }
        }
        if(buttons&1){
            auto& c=click[0];
            if(std::abs(c.start.x-at.x)>GetSystemMetrics(SM_CXDRAG)||std::abs(c.start.y-at.y)>GetSystemMetrics(SM_CYDRAG))
                c.valid=false;
        }
    }
} input;

void resetAt(double now,POINT at){
    screen.update(at);
    input.reset();
    motion.reset(now,at.x,at.y,screen.size(),screen.scale);
    pendingReset=false; due=0;
}
double lastRaise=-1;
void update(double now){
    if(prefs.paused || trackingMenu){overlay.hide();due=now+.25;return;}
    POINT at{};
    if(!GetCursorPos(&at)){overlay.hide();pendingReset=true;due=now+.24;return;}
    screen.update(at);
    if(pendingReset)resetAt(now,at);
    input.poll(at,now);
    int n=screen.size();
    auto r=screen.r;
    auto f=motion.tick(now,at.x,at.y,buttons,r.left,r.top,r.right,r.bottom,n,screen.scale,input.icon);
    if(f.sound)playEffect(f.sound);
    bool raise=now-lastRaise>((f.pose.dragging&&input.icon>0)?.12:2.);
    if(raise)lastRaise=now;
    if(!overlay.show(f,n,raise))overlay.hide();
    int fps=std::clamp(f.fps,12,screen.hz);
    // Raw mouse activity wakes lower cadence sleep without polling the keyboard.
    if(!rawMouse)fps=std::max(fps,std::min(60,screen.hz));
    due=now+1./fps;
}
LRESULT CALLBACK hostProc(HWND w,UINT msg,WPARAM a,LPARAM b){
    if(taskCreated&&msg==taskCreated){trayReady=false;tray(NIM_ADD);return 0;}
    switch(msg){
        case WM_INPUT: input.raw((HRAWINPUT)b);break; // DefWindowProc releases input resources.
        case WM_SETTINGCHANGE:
        case WM_DISPLAYCHANGE:
        case WM_POWERBROADCAST:screen.id=nullptr;pendingReset=true;due=0;break;
        case WM_CLOSE:case shut:if(!closing){closing=true;PostQuitMessage(0);}return 0;
        case WM_ENDSESSION:if(a)save();break;
        case reopen:uiOpen();return 0;
        case trayMsg:
            switch(LOWORD(b)){
                case NIN_SELECT:case NIN_KEYSELECT:uiOpen();break;
                case WM_LBUTTONUP:if(!trayV4)uiOpen();break;
                case WM_CONTEXTMENU:menu();break;
                case WM_RBUTTONUP:if(!trayV4)menu();break;
            }
            return 0;
        case WM_TIMER:{
            KillTimer(w,a);
            if(a==T_REGISTER){tray(NIM_ADD);return 0;}
            if(a==T_SAVE){save();return 0;}
            if(a==T_OPEN){uiOpen();return 0;}
            POINT pt{};
            if(!prefs.paused&&GetCursorPos(&pt)){
                auto now=monotime();
                if(pendingReset)resetAt(now,pt);
                if(a==T_POUNCE)motion.pounce(now,pt.x,pt.y);
                if(a==T_ROLL)motion.roll(now);
                if(a==T_NAP)motion.nap(now);
                due=0;
            }
            return 0;
        }
    }
    return DefWindowProcW(w,msg,a,b);
}
bool startHost(){
    taskCreated=RegisterWindowMessageW(L"TaskbarCreated");
    WNDCLASSW wc{};wc.hInstance=instance;wc.lpfnWndProc=hostProc;wc.lpszClassName=cls;
    if(!RegisterClassW(&wc))return false;
    host=CreateWindowExW(WS_EX_TOOLWINDOW,cls,L"爪印伙伴",WS_POPUP,0,0,0,0,nullptr,nullptr,instance,nullptr);
    if(!host||!overlay.open())return false;
    trayIcon=(HICON)LoadImageW(instance,MAKEINTRESOURCEW(102),IMAGE_ICON,GetSystemMetrics(SM_CXSMICON),GetSystemMetrics(SM_CYSMICON),LR_DEFAULTCOLOR);
    if(!trayIcon)trayIcon=LoadIconW(instance,MAKEINTRESOURCEW(101));
    if(!testing)tray(NIM_ADD);
    return true;
}
void teardown(){
    closing=true;
    input.stop();
    save();
    if(trayReady)tray(NIM_DELETE);
    PlaySoundW(nullptr,nullptr,0);
    uiShutdown();
    overlay.close();
    if(host)DestroyWindow(host);
    finishRendering();
}
int runLoop(){
    HANDLE timer=CreateWaitableTimerExW(nullptr,nullptr,0x2,TIMER_ALL_ACCESS);
    if(!timer)timer=CreateWaitableTimerW(nullptr,FALSE,nullptr);
    auto end=[&](){if(timer)CloseHandle(timer);return 0;};
    while(!closing){
        MSG m;
        for(int n=0;n<96&&PeekMessageW(&m,nullptr,0,0,PM_REMOVE);n++){
            if(m.message==WM_QUIT)return end();
            TranslateMessage(&m);DispatchMessageW(&m);
        }
        if(closing)break;
        double now=monotime();
        if(now>=due)update(now);
        double wait=due-monotime();
        if(wait<=0)continue;
        if(timer){
            LARGE_INTEGER time{};time.QuadPart=-std::max<LONGLONG>(1,LONGLONG(wait*1e7));
            if(SetWaitableTimer(timer,&time,0,nullptr,nullptr,FALSE)){
                MsgWaitForMultipleObjectsEx(1,&timer,INFINITE,QS_ALLINPUT,MWMO_INPUTAVAILABLE);
                continue;
            }
        }
        MsgWaitForMultipleObjectsEx(0,nullptr,DWORD(std::ceil(wait*1000)),QS_ALLINPUT,MWMO_INPUTAVAILABLE);
    }
    return end();
}
} // namespace

void settingsChanged(){
    static bool paused=false;
    if(prefs.paused!=paused){
        paused=prefs.paused;
        if(paused){overlay.hide();input.stop();}
        else {input.activate();pendingReset=true;}
    }
    if(!prefs.sound||paused)PlaySoundW(nullptr,nullptr,0);
    if(!testing){
        dirty=true;SetTimer(host,T_SAVE,240,nullptr);
        if(trayReady)tray(NIM_MODIFY);
    }
    due=0;
    uiRefresh();
}
void requestQuit(){if(host)PostMessageW(host,shut,0,0);}
void playEffect(int id){
    if(!prefs.sound||prefs.paused||testing)return;
    bool cat=prefs.look==0||(prefs.look>=6&&prefs.look<=9);
    auto path=assetPath(id==2&&cat?L"mew.wav":L"paw.wav");
    PlaySoundW(path.c_str(),nullptr,SND_ASYNC|SND_FILENAME|SND_NODEFAULT);
}


// Offline diagnostics run with isolated state and no input registration. Used to
// verify the installed files on a clean host; only writes the application's own frames.
static int checkInstall(const wchar_t* directory){
    testing=true;
    if(!directory || !SetCurrentDirectoryW(directory))return 11;
    if(!startHost())return 12;
    int good=0,accelerated=0;
    std::vector<unsigned char> buf(128*128*4);
    FILE* log=_wfopen(L"check.txt",L"wb");
    if(!log)return 13;
    auto valid=[&](){
        int filled=0;
        for(size_t i=3;i<buf.size();i+=4)filled+=buf[i]>80;
        return filled>650&&filled<14500;
    };
    for(int i=0;i<14;++i){
        Pose p{};p.time=.45;p.phase=.12;
        if(gpuRender(p,i,128,buf.data())&&valid())accelerated++;
        if(atlasRender(p,i,128,buf.data())&&valid())good++;
    }
    fprintf(log,"3D %d/14\nFallback %d/14\n",accelerated,good);fflush(log);
    RECT rect{0,0,1366,768};motion.reset(1.,600,360,72);
    bool hostOK=true;
    for(int j=0;j<84;j++){
        double now=1.+j/60.;
        if(j==3||j==10)motion.down(now,600,360,0,j==10?2:1);
        if(j==5||j==12)motion.up(now,600,360,0);
        if(j==48)motion.wheel(now,120.);
        auto frame=motion.tick(now,600,360,j==3||j==4||j==10||j==11,rect.left,rect.top,rect.right,rect.bottom,72);
        hostOK=overlay.show(frame,72,false)&&hostOK;
    }
    bool ok=uiProof(L".");
    fprintf(log,"Presentation %d, UI %d\n",int(hostOK),int(ok));
    fclose(log);
    teardown();
    return good==14&&ok&&hostOK?0:14;
}
int WINAPI wWinMain(HINSTANCE inst,HINSTANCE,LPWSTR,int){
    instance=inst;
    SetDefaultDllDirectories(LOAD_LIBRARY_SEARCH_SYSTEM32|LOAD_LIBRARY_SEARCH_APPLICATION_DIR);
    // The manifest selects PMv2 where supported. Early Windows 10 versions
    // load the legacy per-monitor option without a mandatory new import.
    using DpiSetter=BOOL (WINAPI*)(DPI_AWARENESS_CONTEXT);
    auto dpiSetter=reinterpret_cast<DpiSetter>(GetProcAddress(GetModuleHandleW(L"user32.dll"),"SetProcessDpiAwarenessContext"));
    if(dpiSetter)dpiSetter(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
    else SetProcessDpiAwareness(PROCESS_PER_MONITOR_DPI_AWARE);
    wchar_t exe[32768]={};
    if(!GetModuleFileNameW(nullptr,exe,32768))return 1;
    base=exe;base.resize(base.find_last_of(L"\\/")+1);
    INITCOMMONCONTROLSEX init{sizeof init,ICC_STANDARD_CLASSES|ICC_WIN95_CLASSES};
    InitCommonControlsEx(&init);
    HRESULT com=CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED);
    int argc=0;auto argv=CommandLineToArgvW(GetCommandLineW(),&argc);
    if(argv && argc==3 && wcscmp(argv[1],L"--proof")==0){
        int ret=checkInstall(argv[2]);LocalFree(argv);
        if(SUCCEEDED(com))CoUninitialize();
        return ret;
    }
    bool fromSetup=argv&&argc==2&&wcscmp(argv[1],L"--welcome")==0;
    if(argv)LocalFree(argv);
    HANDLE h=CreateMutexW(nullptr,FALSE,singleton);
    if(h&&GetLastError()==ERROR_ALREADY_EXISTS){
        HWND other=nullptr;
        for(int tries=0;tries<40&&!other;++tries){other=FindWindowW(cls,nullptr);if(!other)Sleep(35);}
        if(other){
            DWORD pid=0;GetWindowThreadProcessId(other,&pid);if(pid)AllowSetForegroundWindow(pid);
            PostMessageW(other,reopen,0,0);
        }
        CloseHandle(h);if(SUCCEEDED(com))CoUninitialize();
        return 0;
    }
    bool welcome=load();
    if(!startHost()){
        MessageBoxW(nullptr,L"无法创建桌面窗口。请重新启动爪印伙伴。",L"爪印伙伴 · PawMate",MB_ICONERROR);
        return 2;
    }
    gpuWarmup();
    POINT pt{};GetCursorPos(&pt);
    resetAt(monotime(),pt);
    input.activate();
    if(welcome||fromSetup||!trayReady){SetTimer(host,T_OPEN,40,nullptr);dirty=true;SetTimer(host,T_SAVE,1100,nullptr);}
    int rc=runLoop();
    teardown();
    if(SUCCEEDED(com))CoUninitialize();
    if(h)CloseHandle(h);
    return rc;
}


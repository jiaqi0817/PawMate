#include "ui.h"
#include "ui_art.h"
#include "ui_pixels.h"
#include <commctrl.h>
#include <windowsx.h>
#include <vector>
#include <cwchar>

namespace pawui {
using Picture=std::unique_ptr<gd::Bitmap>;
using Icon=Symbol;
static constexpr wchar_t className[]=L"PawMate.Panel.018";
static ULONG_PTR token;
static std::array<Picture,14> heads;

static bool beginGraphics(){
    if(token) return true;
    gd::GdiplusStartupInput input;
    if(gd::GdiplusStartup(&token,&input,nullptr)!=gd::Ok) return false;
    faces.start();
    return true;
}
static gd::Bitmap* head(int id) {
    auto& item=heads[id];
    if(!item){
        auto path=assetPath(L"pets/"+std::to_wstring(id)+L".png");
        auto file=std::make_unique<gd::Bitmap>(path.c_str(),FALSE);
        if(file->GetLastStatus()!=gd::Ok) return nullptr;
        // Close the PNG immediately so in-place installer upgrades aren't
        // blocked by lazy GDI+ decoding. Keep only 224px per thumbnail.
        item=std::make_unique<gd::Bitmap>(224,224,PixelFormat32bppPARGB);
        Painter p(item.get(),1,1);
        p.g.Clear(gd::Color(0));
        p.image(file.get(),{0,0,224,224});
    }
    return item.get();
}

struct Panel {
    const bool settings;
    HWND hwnd=nullptr,tip=nullptr;
    Preview preview;
    int shownLook=-1, hot=Nothing, down=Nothing, focus=Nothing;
    float lastX=0;
    int width=0,height=0;
    unsigned dpi=96;
    bool dirty=true,needFrame=true,failed=false,tracking=false,shownPause=false;
    double previous=0;
    Picture base,front,stageOverlay;
    std::vector<Pixel> pixels,baseBytes,overlayBytes,frontBytes,studio;
    int side=0;
    explicit Panel(bool desk):settings(desk) {}
    int logicalWidth() const {return settings?deskW:galleryW;}
    int logicalHeight() const {return settings?deskH:galleryH;}
    float sx() const {return float(width)/logicalWidth();}
    float sy() const {return float(height)/logicalHeight();}
    bool canApply() const {return preview.selected!=prefs.look&&!failed;}
    bool hovering(int id) const {return focus==id;}
    void hover(int id) {
        if(hot==id)return;
        if(down!=Nothing){hot=id;invalidate();return;}
        for(int i:{id,hot})if(i!=Nothing&&i!=Rotate){
            RECT b=physical(location(i).inset(-3));InvalidateRect(hwnd,&b,FALSE);
        }
        hot=id;
    }
    bool pressing(int id) const {return hot==id&&down==id;}
    RECT physical(Box b) const {
        return {LONG(std::floor(b.x*sx())),LONG(std::floor(b.y*sy())),
                LONG(std::ceil((b.x+b.w)*sx())),LONG(std::ceil((b.y+b.h)*sy()))};
    }
    void freeImages(){
        front.reset();base.reset();stageOverlay.reset();
        for(auto* v:{&pixels,&baseBytes,&overlayBytes,&frontBytes,&studio}) std::vector<Pixel>().swap(*v);
        side=0;
        dirty=true;needFrame=true;
    }
    void resize(int w,int h);
    void invalidate(bool animate=false);
    void animate();
    void turn(double delta) {
        bool wake=preview.action==5;
        preview.rotate(delta);
        if(wake) {invalidate(true);return;}
        previous=monotime();needFrame=true;
        auto r=physical(stage);
        InvalidateRect(hwnd,&r,FALSE);
    }
    void frame(Painter& p,const Settings& live);
    void show();
    void reposition(RECT* preferred=nullptr);
    void tips();
    void key(WPARAM code,LPARAM flags);
    void activate(int id,float x=0);
    LRESULT handle(UINT msg,WPARAM wp,LPARAM lp);
    gd::Bitmap* render(const Settings& live);
    void paint();
    void stageBase(Painter& p);
    void stageLabels(Painter& p,const Settings& live);
    void settingsArt(Painter& p,const Settings& live);
    void header(Painter& p);
    void tile(Painter& p,int i,const Settings& live);
    void controls(Painter& p,const Settings& live);
};
static Panel gallery(false),desktop(true);

void Panel::header(Painter& p) {
    p.symbol(Icon::Paw,41,32,31,accent,-12);
    p.label(L"PawMate",65,32,23,true,ink,true,103,true);
    p.flat({181,24,1,17},.5f,0xeadbcd);
    p.label(tr(L"爪印伙伴",L"Companions"),196,33,15,true,0x766154,true);
    p.label(tr(L"伙伴图鉴",L"Friends"),536,33,18,true,ink,true,86);
    p.symbol(Icon::Keyboard,636,33,17,muted);
    p.label(L"1–8",651,33,12,false,muted,true);
    auto r=location(ToSettings);
    bool h=hovering(ToSettings);
    p.lift(r,13,17,5);
    p.flat(r,13,pressing(ToSettings)?0xfce3cf:h?0xfff5e7:0xfffefc);
    p.edgeOf(r,13,h?0xf5bc95:edge);
    p.symbol(Icon::Sliders,r.x+21,r.cy(),17,0x685041);
    p.label(tr(L"桌面设置",L"Settings"),r.x+37,r.cy(),13.5f,true,ink,true,62);
}

void Panel::tile(Painter& p,int i,const Settings& live) {
    auto r=card(i);
    int id=preview.slots[i];
    bool current=id==live.look,chosen=id==preview.selected,h=hovering(Card+i);
    auto colors=tints[i];
    p.lift(r,18,chosen?39:h?32:14,chosen?9.f:6.f,chosen?accent:0x7e5032);
    p.gradient(r,18,colors[0],colors[1]);
    p.edgeOf(r,18,chosen?accent:h?0xe9ae88:colors[2],chosen?1.8f:1.f,chosen||h?255:33);
    if(chosen) p.edgeOf(r.inset(1.8f),16,0xffffff,1,230);
    // The packaged portraits are already cropped to their visible bodies.
    // Match the original's 72-unit resting silhouette, not its padded square.
    float s=h?86.f:81.f;
    p.image(head(id),{r.cx()-s/2,r.y+48-s/2,s,s});
    if(current) {
        Box b{r.x+8,r.y+8,38,19};
        p.flat(b,9.5f,0xffffff);
        p.disc(b.x+8,b.cy(),2.5f,jade);
        p.label(tr(L"桌面",L"Live"),b.x+13.5f,b.cy(),10,true,jade,true,21);
    }else {
        wchar_t ix[]{L'0',wchar_t(L'1'+i),0};
        p.label(ix,r.x+14,r.y+18,11.5f,true,colors[2],true);
    }
    if(chosen) {
        p.disc(r.x+r.w-19.5f,r.y+19.5f,9.5f,accent);
        p.symbol(Icon::Check,r.x+r.w-19.5f,r.y+19.5f,13,0xffffff);
    }
    p.label(nameOf(id),r.cx(),r.y+101,14.5f,true,chosen?0xb64515:ink,false,145);
    if(i<6) return;
    for(int j=0;j<4;++j){
        int n=(i-6)*4+j;
        Box b=swatch(n).inset(hovering(Tone+n)?3.f:4.f);
        bool picked=id==6+n;
        p.disc(b.cx(),b.cy(),b.w/2,0xffffff);
        p.disc(b.cx(),b.cy(),b.w/2-3,coats[n]);
        p.edgeOf(b,b.w/2,picked?ink:0x77452b,picked?1.5f:.8f,picked?231:45);
    }
}

void Panel::controls(Painter& p,const Settings& live) {
    static constexpr const wchar_t* cn[]={L"待机",L"慢走",L"追跑",L"双爪扑拍",L"打滚",L"打盹"};
    static constexpr const wchar_t* en[]={L"Idle",L"Walk",L"Run",L"Pounce",L"Roll",L"Nap"};
    static constexpr Icon marks[]={Icon::Heart,Icon::Steps,Icon::Wind,Icon::Paw,Icon::Roll,Icon::Moon};
    Box bar{24,485,490,50};
    p.flat(bar,16,0xf6efe6);p.edgeOf(bar,16,0xefe5d8);
    for(int i=0;i<6;++i) {
        Box b=actionBox(i);
        bool chosen=i==preview.action,h=hovering(Action+i);
        if(chosen){
            p.lift(b,12,31,5);p.flat(b,12,0xffffff);p.edgeOf(b,12,0xeddccb,.7f);
        } else if(h) p.flat(b,12,0xfffaf2);
        p.symbol(marks[i],b.cx()-(i==3?29:18),b.cy(),17,chosen||h?accent:0x806653);
        p.label(tr(cn[i],en[i]),b.cx()+11,b.cy(),13.5f,chosen,chosen?0xb64617:0x695243,false,b.w-36);
    }
    p.flat({24,552,490,1},.5f,0xefe5d9);
    Box plate{24,570,53,53};
    p.flat(plate,17,0xfff0db);p.edgeOf(plate,17,0xf9e1c8);p.image(head(live.look),plate.inset(3));
    p.disc(93.5f,585.5f,3.5f,live.paused?muted:jade);
    p.label(live.paused?tr(L"桌面已暂停",L"Desktop paused"):tr(L"当前桌面",L"On your desktop"),103,585,12.5f,false,muted,true);
    p.label(nameOf(live.look),90,608,18,true,ink,true,170);
    bool match=live.look==preview.selected,enabled=!match&&!failed,pressed=enabled&&pressing(Apply);
    Box b=location(Apply).offset(0,pressed?1.f:0.f);
    if(enabled) {
        bool h=hovering(Apply);
        p.lift(b,17,pressed?28:57,pressed?5:10,0xdb541c);
        p.gradient(b,17,pressed?0xed5d27:h?0xff9255:0xff8447,pressed?0xdc4e19:h?accent:0xf05a24);
        p.edgeOf(b,17,0xdf4f18,1,140);p.edgeOf(b.inset(1),16,0xffffff,1,66);
    }else{
        p.flat(b,17,0xffe9d8);p.edgeOf(b,17,0xf9dcc4);
    }
    unsigned c=enabled?0xffffff:0xa9512b;
    p.symbol(match?Icon::Done:Icon::Screen,b.cx()-(faces.chinese?54:73),b.cy(),21,c);
    auto text=match?tr(L"已应用到桌面",L"On desktop"):failed?tr(L"暂时无法应用",L"Unavailable"):tr(L"应用到桌面",L"Apply to desktop");
    p.label(text,b.cx()+15,b.cy(),16.5f,true,c,false,147);
}

void Panel::stageBase(Painter& p) {
    auto saved=p.g.Save();p.g.TranslateTransform(stage.x,stage.y);
    Box b{0,0,stage.w,stage.h};
    p.gradient(b,24,0xfff1d9,0xffe5cc);
    gd::GraphicsPath clip;roundPath(clip,b,24);p.g.SetClip(&clip,gd::CombineModeIntersect);
    p.halo(32,6,318,0xfffdf3,204);
    p.halo(b.w,100,270,0xffb36c,77);
    p.halo(b.cx(),b.cy()+5,215,0xfffef0,212);
    gd::SolidBrush platform(color(0xfffae8,115));
    p.g.FillEllipse(&platform,-150.f,b.h-117,b.w+300,276.f);
    p.halo(200,b.h-84,150,0xfff9e8,166);
    p.star(68,162,13,0xffb451);p.star(85,146,6.5f,0xffb451,220);
    p.star(403,113,15,0xffffff);p.star(424,132,6,0xffffff,243);
    p.star(424,266,11,0xffad54,222);p.star(82,290,9,0xffffff);
    p.edgeOf(b,24,0xf5c998,1,133);p.g.Restore(saved);
}

void Panel::stageLabels(Painter& p,const Settings& live){
    int id=preview.selected;
    float nameWidth=faces.chinese?float(std::wcslen(nameOf(id)))*24:140.f;
    p.label(nameOf(id),stage.x+23,stage.y+35,24,true,ink,true,nameWidth);
    if(live.look!=id){
        Box tag{stage.x+34+nameWidth,stage.y+24,faces.chinese?51.f:62.f,22};
        p.flat(tag,11,0xffe2c2);
        p.label(tr(L"预览中",L"Preview"),tag.cx(),tag.cy(),11.5f,true,0xab491e);
    }
    for(int id:{Reset,Hold}){
        Box b=location(id);
        bool h=hovering(id);
        p.lift(b,17,h?35:18,5);p.flat(b,17,h?0xffffff:0xfffaf1);
        p.edgeOf(b,17,h?0xf0b990:0xffffff);
        p.symbol(id==Reset?Icon::Back:preview.paused?Icon::Play:Icon::Pause,b.cx(),b.cy(),id==Reset?18:15,h?accent:0x604633);
    }
    bool asleep=preview.action==5;
    auto hint=asleep?tr(L"拖动唤醒并旋转",L"Drag to wake and rotate"):tr(L"左右拖动旋转",L"Drag to rotate");
    float y=stage.y+stage.h-23;
    p.symbol(Icon::LeftRight,stage.cx()-(faces.chinese?asleep?51:44:asleep?75:48),y,17,0x956845);
    p.label(hint,stage.cx()+13,y,12.5f,false,0x8a6042);
}

void Panel::settingsArt(Painter& p,const Settings& live) {
    Box badge{24,15,88,88};
    p.gradient(badge,27,0xffe1c1,0xfff3e3);p.edgeOf(badge,27,0xf8cfa9,.8f,129);
    p.image(head(live.look),{26,17,84,84});
    p.label(nameOf(live.look),129,45,23,true,ink,true,144);
    p.disc(135.5f,75.5f,3.5f,live.paused?muted:jade);
    p.label(live.paused?tr(L"休息中",L"Paused"):tr(L"正在陪伴你",L"On your desktop"),144,75,13,false,muted,true,132);
    Box card{22,124,376,189};
    p.lift(card,20,17,9);p.flat(card,20,0xffffff);p.edgeOf(card,20,0xebe2d8);
    p.flat({43,224,334,1},0,0xebe2d8);
    p.symbol(Icon::Expand,53,156,16,copper);
    p.label(tr(L"伙伴大小",L"Companion size"),72,156,15,true,ink,true);
    p.flat({307,142,69,27},10,0xfff0e4);
    p.label((std::to_wstring(live.size)+L" pt").c_str(),341.5f,155.5f,13,true,copper);
    p.symbol(Icon::Paw,49,194,11,muted);p.symbol(Icon::Paw,366,194,18,muted);
    float k=knobPosition(live.size);
    p.flat({65,191,277,6},3,0xefe9e4);
    if(k>65)p.flat({65,191,k-65,6},3,accent);
    Box knob{k-10,185,20,18};
    p.lift(knob,9,28,6);p.flat(knob,9,0xffffff);p.edgeOf(knob,9,hovering(SizeSlider)?accent:0xf1ebe5);
    p.symbol(live.sound?Icon::Sound:Icon::Mute,53,257,17,copper);
    p.label(tr(L"互动音效",L"Sound effects"),72,257,15,true,ink,true);
    bool cat=live.look==0||(live.look>=6&&live.look<10);
    p.label(cat?tr(L"左键轻拍，右键喵一声",L"Left click taps, right click meows"):tr(L"点击时轻轻落爪",L"A soft tap when you click"),72,281,13,false,muted,true,237);
    Box track{322,257,54,24};
    p.flat(track,12,live.sound?accent:hovering(Audio)?0xbbaca5:0xdad7d4);
    Box thumb{live.sound?342.f:324.f,259,32,20};
    p.lift(thumb,10,26,4);p.flat(thumb,10,0xffffff);
    auto button=[&](int id,const wchar_t* title,Icon icon,bool primary,float textWidth) {
        Box b=location(id);bool h=hovering(id),d=pressing(id);
        unsigned fill=primary?(d?0xe95d29:h?0xff7c45:accent):(d?0xffe5d1:h?0xfff0e4:0xffffff);
        p.flat(b,b.h*.35f,fill);
        if(!primary) p.edgeOf(b,b.h*.35f,h?0xf5bc95:edge);
        p.symbol(icon,b.cx()-textWidth/2-3,b.cy()+d,15,ink);
        p.label(title,b.cx()+11,b.cy()+d,primary?15:13,true,ink,false,textWidth);
    };
    button(ToGallery,tr(L"更换伙伴",L"Change"),Icon::Grid,false,55);
    button(ToggleDesktop,live.paused?tr(L"继续陪伴",L"Resume"):tr(L"暂停陪伴",L"Pause"),live.paused?Icon::Play:Icon::Pause,true,65);
    button(ExitApp,tr(L"退出爪印伙伴",L"Quit PawMate"),Icon::Power,false,faces.chinese?80:94);
}


void Panel::frame(Painter& p,const Settings& live){
    p.g.Clear(color(paper));
    if(settings) settingsArt(p,live);
    else {
        header(p);
        for(int i=0;i<8;i++)tile(p,i,live);
        controls(p,live);
        if(studio.empty())stageBase(p);
    }
    if(focus!=Nothing&&focus!=Hold&&focus!=Reset){
        auto b=location(focus).inset(-2);
        p.edgeOf(b,std::min(18.f,b.h*.35f),copper,1.4f);
    }
}

gd::Bitmap* Panel::render(const Settings& live){
    if(width<1||height<1)return nullptr;
    if(!settings&&needFrame) {
        needFrame=false;
        side=std::clamp(int(std::round(386*sx())),160,400);
        pixels.resize(side*side);
        bool failure=!renderPet(preview.pose(),preview.selected,side,reinterpret_cast<unsigned char*>(pixels.data()));
        if(failure!=failed) dirty=true;
        failed=failure;
    }
    auto makeSurface=[&](Picture& bitmap,std::vector<Pixel>& data){
        if(bitmap)return;
        data.resize(width*height);
        bitmap=std::make_unique<gd::Bitmap>(width,height,width*4,PixelFormat32bppPARGB,reinterpret_cast<BYTE*>(data.data()));
    };
    makeSurface(base,baseBytes);
    if(dirty){
        {
            Painter back(base.get(),sx(),sy());
            frame(back,live);
        }
        if(!settings){
            // The studio uses four large radial gradients. Rasterize once per DPI.
            const RECT r=physical(stage);
            const int w=r.right-r.left;
            bool initial=studio.empty();
            if(initial) studio.resize(w*(r.bottom-r.top));
            for(int y=r.top;y<r.bottom;++y) {
                Pixel* dst=baseBytes.data()+width*y+r.left;
                Pixel* cache=studio.data()+w*(y-r.top);
                if(initial)std::copy_n(dst,w,cache);
                else std::copy_n(cache,w,dst);
            }
            makeSurface(stageOverlay,overlayBytes);
            Painter overlay(stageOverlay.get(),sx(),sy());
            overlay.g.Clear(gd::Color(0));
            stageLabels(overlay,live);
            if(focus==Hold||focus==Reset)overlay.edgeOf(location(focus).inset(-2),19,copper,1.4f);
            if(failed){Painter back(base.get(),sx(),sy());back.image(head(preview.selected),hero);}
        }
    }
    if(settings) {dirty=false;return base.get();}
    makeSurface(front,frontBytes);
    if(dirty) {
        std::copy(baseBytes.begin(),baseBytes.end(),frontBytes.begin());
        const RECT r=physical(stage);
        for(int y=r.top;y<r.bottom;++y)for(int x=r.left;x<r.right;++x) {
            int i=y*width+x;
            frontBytes[i]=over(overlayBytes[i],baseBytes[i]);
        }
    }
    if(!failed&&side){
        combine(pixels.data(),side,baseBytes.data(),overlayBytes.data(),frontBytes.data(),width,
                int(std::lround(hero.x*sx())),int(std::lround(hero.y*sy())),
                int(std::lround(hero.w*sx())),int(std::lround(hero.h*sy())));
    }
    dirty=false;
    return front.get();
}

void Panel::paint(){
    PAINTSTRUCT ps{};
    HDC dc=BeginPaint(hwnd,&ps);
    if(dc&&width>0&&height>0&&render(prefs)) {
        BITMAPINFO info{};
        auto& h=info.bmiHeader;
        h.biSize=sizeof(h);h.biWidth=width;h.biHeight=-height;
        h.biPlanes=1;h.biBitCount=32;h.biCompression=BI_RGB;
        auto& data=settings?baseBytes:frontBytes;
        SetDIBitsToDevice(dc,0,0,width,height,0,0,0,height,data.data(),&info,DIB_RGB_COLORS);
        // Hover is a small translucent layer on the paint DC. Merely passing
        // over the gallery must never rerasterize all eight portraits.
        if(hot!=Nothing&&hot!=Rotate&&hot!=focus&&down==Nothing) {
            gd::Graphics tint(dc);
            tint.SetPageUnit(gd::UnitPixel);
            tint.ScaleTransform(sx(),sy());
            tint.SetSmoothingMode(gd::SmoothingModeAntiAlias);
            auto b=location(hot);
            float radius=hot<Tone?18:hot<Action?15:hot<Reset?12:std::min(17.f,b.h*.39f);
            if(hot==Audio){b={321,256,56,26};radius=13;}
            gd::GraphicsPath shape;
            roundPath(shape,b.inset(.8f),radius-.8f);
            gd::SolidBrush wash(color(0xff9d4d,14));tint.FillPath(&wash,&shape);
            gd::Pen border(color(accent,150),1.3f);tint.DrawPath(&border,&shape);
        }
    }
    EndPaint(hwnd,&ps);
}

void Panel::invalidate(bool animate) {
    dirty=true;
    if(animate){
        needFrame=true;
        previous=monotime();
    }
    if(hwnd && IsWindowVisible(hwnd)) InvalidateRect(hwnd,nullptr,FALSE);
}
void Panel::animate(){
    if(settings||preview.paused||!IsWindowVisible(hwnd)||IsIconic(hwnd))return;
    double now=monotime(),dt=now-previous;
    if(dt>=.92/preview.rate()) {
        preview.advance(dt);previous=now;needFrame=true;
        auto area=physical(stage);
        InvalidateRect(hwnd,&area,FALSE);
    }
}
void Panel::tips(){
    if(settings||!hwnd)return;
    if(!tip)tip=CreateWindowExW(WS_EX_TOPMOST,TOOLTIPS_CLASSW,nullptr,WS_POPUP|TTS_NOPREFIX|TTS_ALWAYSTIP,
                                 CW_USEDEFAULT,CW_USEDEFAULT,CW_USEDEFAULT,CW_USEDEFAULT,hwnd,nullptr,GetModuleHandleW(nullptr),nullptr);
    if(!tip)return;
    for(int id=Tone;id<=Hold;++id){
        if(id>=Action&&id<Reset)continue;
        const wchar_t* name=id==Reset?tr(L"重置视角",L"Reset view"):id==Hold?tr(L"播放或暂停预览（空格）",L"Play or pause (Space)"):nameOf(6+id-Tone);
        TOOLINFOW t{};t.cbSize=sizeof(t);t.hwnd=hwnd;t.uId=id;
        t.uFlags=TTF_SUBCLASS|TTF_TRANSPARENT;t.lpszText=const_cast<wchar_t*>(name);
        t.rect=physical(location(id));
        if(!SendMessageW(tip,TTM_ADDTOOLW,0,reinterpret_cast<LPARAM>(&t)))
            SendMessageW(tip,TTM_NEWTOOLRECTW,0,reinterpret_cast<LPARAM>(&t));
    }
}
void Panel::resize(int w,int h){
    if(w<1||h<1||(width==w&&height==h))return;
    width=w;height=h;freeImages();
    if(hwnd){tips();invalidate(true);}
}

void Panel::activate(int id,float x){
    if(id>=Card&&id<=Hold){
        preview.activate(id);
        failed=false;invalidate(true);
        return;
    }
    switch(id){
        case Apply:
            if(canApply()&&preview.apply(prefs)) {settingsChanged();invalidate(true);}
            return;
        case ToSettings:uiOpen(true);return;
        case ToGallery:uiOpen(false);return;
        case ToggleDesktop:prefs.paused=!prefs.paused;settingsChanged();return;
        case Audio:
            prefs.sound=!prefs.sound;settingsChanged();
            if(prefs.sound)playEffect(2);
            return;
        case ExitApp:requestQuit();return;
        case SizeSlider:
            if(int n=sliderValue(x);n!=prefs.size){prefs.size=n;settingsChanged();}
            return;
        default:return;
    }
}
void Panel::key(WPARAM code,LPARAM flags){
    if(code==VK_ESCAPE){SendMessageW(hwnd,WM_CLOSE,0,0);return;}
    if(GetKeyState(VK_CONTROL)<0||GetKeyState(VK_MENU)<0)return;
    if(code==VK_TAB){
        int a=settings?ToGallery:Card,b=settings?ExitApp:canApply()?Apply:ToSettings;
        if(GetKeyState(VK_SHIFT)<0)focus=focus<=a||focus>b?b:focus-1;
        else focus=focus<a||focus>=b?a:focus+1;
        invalidate();return;
    }
    bool repeat=(flags&(1L<<30))!=0;
    if(settings && focus==SizeSlider){
        if(code==VK_LEFT||code==VK_RIGHT||code==VK_HOME||code==VK_END||code==VK_UP||code==VK_DOWN){
            int n=code==VK_HOME?36:code==VK_END?105:prefs.size+((code==VK_LEFT||code==VK_DOWN)?-1:1);
            activate(SizeSlider,knobPosition(std::clamp(n,36,105)));
        }
        return;
    }
    if(code==VK_RETURN && !repeat){
        if(focus!=Nothing)activate(focus);
        else if(!settings)activate(Apply);
        return;
    }
    if(code==VK_SPACE&&!repeat) {
        if(settings)activate(focus);
        else activate(Hold);
        return;
    }
    if(settings)return;
    if(code==VK_LEFT||code==VK_RIGHT){turn(code==VK_LEFT?.13:-.13);return;}
    if(code>=VK_NUMPAD1&&code<=VK_NUMPAD8)code='1'+code-VK_NUMPAD1;
    if(code>='1'&&code<='8'){focus=Nothing;activate(Card+int(code-'1'));}
}

LRESULT Panel::handle(UINT msg,WPARAM wp,LPARAM lp){
    auto point=[&](){return gd::PointF(GET_X_LPARAM(lp)/sx(),GET_Y_LPARAM(lp)/sy());};
    switch(msg){
        case WM_ERASEBKGND:return 1;
        case WM_SIZE:
            if(wp!=SIZE_MINIMIZED)resize(LOWORD(lp),HIWORD(lp));
            return 0;
        case WM_DPICHANGED:
            dpi=LOWORD(wp);reposition(reinterpret_cast<RECT*>(lp));return 0;
        case WM_SETTINGCHANGE:case WM_DISPLAYCHANGE:case WM_EXITSIZEMOVE:
            if(!IsIconic(hwnd)){RECT r{};GetWindowRect(hwnd,&r);reposition(&r);}
            return 0;
        case WM_PAINT:paint();return 0;
        case WM_TIMER:if(wp==1){animate();return 0;}break;
        case WM_SHOWWINDOW:
            if(!settings) {
                if(wp) {previous=monotime();SetTimer(hwnd,1,15,nullptr);}
                else KillTimer(hwnd,1);
            }
            break;
        case WM_KEYDOWN:key(wp,lp);return 0;
        case WM_KILLFOCUS:
            focus=Nothing;invalidate();break;
        case WM_SETCURSOR:
            if(LOWORD(lp)==HTCLIENT){
                POINT pt{};GetCursorPos(&pt);ScreenToClient(hwnd,&pt);
                int id=hit(settings,pt.x/sx(),pt.y/sy(),canApply());
                SetCursor(LoadCursorW(nullptr,down==Rotate?IDC_SIZEWE:id?IDC_HAND:IDC_ARROW));return TRUE;
            }break;
        case WM_LBUTTONDOWN:{
            if(width<=0||height<=0)return 0;
            SetFocus(hwnd);
            auto p=point();bool hadFocus=focus!=Nothing;focus=Nothing;
            int id=hit(settings,p.X,p.Y,canApply());down=hot=id;
            if(id!=Nothing)SetCapture(hwnd);
            if(id==Rotate){lastX=p.X;if(hadFocus)invalidate();return 0;}
            if(id==SizeSlider){focus=id;activate(id,p.X);}
            else if(id>=Card&&id<=Hold)activate(id);
            invalidate();return 0;
        }
        case WM_MOUSEMOVE:{
            if(width<=0||height<=0)return 0;
            if(!tracking){TRACKMOUSEEVENT t{sizeof(t),TME_LEAVE,hwnd,0};tracking=TrackMouseEvent(&t)!=FALSE;}
            auto p=point();int id=hit(settings,p.X,p.Y,canApply());
            if(down==Rotate){
                turn((lastX-p.X)*.014);lastX=p.X;
                return 0;
            }else if(down==SizeSlider)activate(down,p.X);
            hover(id);
            return 0;
        }
        case WM_LBUTTONUP:{
            auto p=point();
            int start=down;
            int end=hit(settings,p.X,p.Y,canApply());
            down=Nothing;hot=end;
            if(GetCapture()==hwnd)ReleaseCapture();
            if(start==Rotate || (start>=Card&&start<=Hold)) {
                if(end!=Rotate&&end!=Nothing){RECT r=physical(location(end));InvalidateRect(hwnd,&r,FALSE);}
            } else invalidate();
            if(start==SizeSlider||(start==end&&start>Hold&&start!=Rotate))activate(start,p.X);
            return 0;
        }
        case WM_CAPTURECHANGED:case WM_CANCELMODE:
            if(down!=Nothing){down=Nothing;invalidate();}
            break;
        case WM_MOUSELEAVE:
            tracking=false;hover(Nothing);return 0;
        case WM_CLOSE:
            if(GetCapture()==hwnd)ReleaseCapture();
            ShowWindow(hwnd,SW_HIDE);focus=hot=down=Nothing;
            freeImages();return 0;
        case WM_DESTROY:
            KillTimer(hwnd,1);freeImages();tip=nullptr;return 0;
    }
    return DefWindowProcW(hwnd,msg,wp,lp);
}

static LRESULT CALLBACK proc(HWND hwnd,UINT msg,WPARAM wp,LPARAM lp){
    auto* panel=reinterpret_cast<Panel*>(GetWindowLongPtrW(hwnd,GWLP_USERDATA));
    if(msg==WM_NCCREATE){
        panel=static_cast<Panel*>(reinterpret_cast<CREATESTRUCTW*>(lp)->lpCreateParams);
        panel->hwnd=hwnd;
        SetWindowLongPtrW(hwnd,GWLP_USERDATA,reinterpret_cast<LONG_PTR>(panel));
    }
    if(!panel)return DefWindowProcW(hwnd,msg,wp,lp);
    LRESULT result=panel->handle(msg,wp,lp);
    if(msg==WM_NCDESTROY)panel->hwnd=nullptr;
    return result;
}

// Fit the complete content into the working area, even on a small notebook
// with 150% display scaling. The fixed aspect ratio keeps hit targets aligned.
void Panel::reposition(RECT* preferred){
    MONITORINFO m{};m.cbSize=sizeof(m);
    auto screen=preferred?MonitorFromRect(preferred,MONITOR_DEFAULTTONEAREST):MonitorFromWindow(hwnd,MONITOR_DEFAULTTONEAREST);
    if(!GetMonitorInfoW(screen,&m))return;
    RECT work=m.rcWork;
    int sw=work.right-work.left,sh=work.bottom-work.top;
    RECT margins{};
    auto style=DWORD(GetWindowLongPtrW(hwnd,GWL_STYLE));
    auto ex=DWORD(GetWindowLongPtrW(hwnd,GWL_EXSTYLE));
    auto u=GetModuleHandleW(L"user32.dll");
    using Adjust=BOOL(WINAPI*)(LPRECT,DWORD,BOOL,DWORD,UINT);
    auto adjust=reinterpret_cast<Adjust>(GetProcAddress(u,"AdjustWindowRectExForDpi"));
    if(!adjust||!adjust(&margins,style,FALSE,ex,dpi))AdjustWindowRectEx(&margins,style,FALSE,ex);
    int fx=margins.right-margins.left,fy=margins.bottom-margins.top;
    float scale=std::max(.25f,std::min({dpi/96.f,(sw-fx-20.f)/logicalWidth(),(sh-fy-20.f)/logicalHeight(),3.f}));
    int w=int(std::round(scale*logicalWidth()))+fx,h=int(std::round(scale*logicalHeight()))+fy;
    int x=preferred?preferred->left:work.left+(sw-w)/2;
    int y=preferred?preferred->top:work.top+(sh-h)/2;
    x=std::clamp(x,int(work.left),int(std::max(work.left,work.right-w)));
    y=std::clamp(y,int(work.top),int(std::max(work.top,work.bottom-h)));
    SetWindowPos(hwnd,nullptr,x,y,w,h,SWP_NOACTIVATE|SWP_NOZORDER);
}
void Panel::show(){
    if(!hwnd) {
        auto module=GetModuleHandleW(nullptr);
        WNDCLASSEXW wc{};wc.cbSize=sizeof(wc);wc.lpfnWndProc=proc;
        wc.hInstance=module;wc.lpszClassName=className;
        wc.hCursor=LoadCursorW(nullptr,IDC_ARROW);
        wc.hIcon=LoadIconW(module,MAKEINTRESOURCEW(101));
        wc.hIconSm=static_cast<HICON>(LoadImageW(module,MAKEINTRESOURCEW(101),IMAGE_ICON,16,16,LR_SHARED));
        if(!RegisterClassExW(&wc)&&GetLastError()!=ERROR_CLASS_ALREADY_EXISTS)return;
        POINT pt{};GetCursorPos(&pt);
        auto style=WS_OVERLAPPED|WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX;
        HWND w=CreateWindowExW(WS_EX_APPWINDOW,className,L"PawMate",style,pt.x,pt.y,logicalWidth(),logicalHeight(),
                               nullptr,nullptr,module,this);
        if(!w)return;
        using GetDpi=UINT(WINAPI*)(HWND);
        auto getDpi=reinterpret_cast<GetDpi>(GetProcAddress(GetModuleHandleW(L"user32.dll"),"GetDpiForWindow"));
        if(getDpi)dpi=getDpi(hwnd);
        if(!dpi)dpi=96;
        reposition();
    }
    if(!settings&&!IsWindowVisible(hwnd)){
        preview.sync(prefs);shownLook=prefs.look;failed=false;
    }
    uiRefresh();
    ShowWindow(hwnd,IsIconic(hwnd)?SW_RESTORE:SW_SHOW);
    SetForegroundWindow(hwnd);SetFocus(hwnd);
    invalidate(true);
}
} // namespace pawui

void uiOpen(bool settings) {
    if(!pawui::beginGraphics())return;
    INITCOMMONCONTROLSEX c{sizeof(c),ICC_WIN95_CLASSES};InitCommonControlsEx(&c);
    (settings?pawui::desktop:pawui::gallery).show();
}
void uiRefresh(){
    using namespace pawui;
    if(gallery.hwnd){
        if(gallery.shownLook!=prefs.look) {
            gallery.shownLook=prefs.look;gallery.preview.sync(prefs);
            gallery.failed=false;gallery.invalidate(true);
        }
        if(gallery.shownPause!=prefs.paused||!IsWindowVisible(gallery.hwnd)) {
            gallery.shownPause=prefs.paused;
            SetWindowTextW(gallery.hwnd,prefs.paused?tr(L"爪印伙伴 · 伙伴中心（桌面已暂停）",L"PawMate · Gallery (paused)"):tr(L"爪印伙伴 · 伙伴中心",L"PawMate · Gallery"));
            gallery.invalidate();
        }
    }
    if(desktop.hwnd) {
        SetWindowTextW(desktop.hwnd,tr(L"爪印伙伴 · 桌面设置",L"PawMate · Settings"));
        desktop.invalidate();
    }
}
void uiShutdown(){
    using namespace pawui;
    for(auto panel:{&gallery,&desktop})if(panel->hwnd)DestroyWindow(panel->hwnd);
    for(auto& item:heads)item.reset();
    if(token)gd::GdiplusShutdown(token);
    token=0;
}
bool uiVisible(){
    for(auto p:{&pawui::gallery,&pawui::desktop})
        if(p->hwnd && IsWindowVisible(p->hwnd)&&!IsIconic(p->hwnd))return true;
    return false;
}
bool uiProof(const std::wstring& outDir){
    using namespace pawui;
    if(!beginGraphics())return false;
    const CLSID png={0x557cf406,0x1a04,0x11d3,{0x9a,0x73,0x00,0x00,0xf8,0x1e,0xf3,0x2e}};
    Settings demo{};demo.look=7;demo.catTone=1;demo.dogTone=3;demo.size=83;demo.sound=true;
    Panel board(false),desk(true);
    board.resize(galleryW*2,galleryH*2);
    desk.resize(deskW*2,deskH*2);
    board.preview.sync(demo);
    board.preview.activate(Card+2);
    auto save=[&](Panel& panel,const wchar_t* filename){
        panel.dirty=true;panel.needFrame=true;
        auto out=panel.render(demo);
        return out&&out->Save((outDir+L"\\"+filename).c_str(),&png,nullptr)==gd::Ok&&!panel.failed;
    };
    bool ok=save(board,L"gallery.png");
    board.preview.apply(demo);
    ok=save(board,L"applied.png")&&ok;
    ok=save(desk,L"settings.png")&&ok;
    demo.paused=true;demo.sound=false;
    ok=save(desk,L"paused.png")&&ok;
    return ok;
}


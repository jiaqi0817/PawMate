#pragma once
#include "ui_state.h"

#include <windows.h>
#include <objidl.h>
#include <gdiplus.h>
#include <string>
#include <memory>
#include <array>
#include <cmath>

namespace pawui {
namespace gd=Gdiplus;
constexpr unsigned ink=0x302623, paper=0xfffbf4, accent=0xf76b34, muted=0x846d5e;
constexpr unsigned edge=0xeadfd4, jade=0x338263, copper=0xac401b;
constexpr unsigned tints[][3]={
    {0xfffaef,0xffedcf,0xa47942},{0xf8f5ff,0xede9f8,0x856ba9},
    {0xfff6e9,0xffe1ca,0xb76437},{0xfff6f6,0xfce2e5,0xab6878},
    {0xf3fbfe,0xdef0fb,0x5786a5},{0xf6faef,0xe6efda,0x678458},
    {0xfff7ed,0xf9eada,0x987045},{0xfffaef,0xf8ead7,0xa96f43}
};
constexpr unsigned coats[]={0x333042,0xf19b47,0x99a5c3,0xcda78d,0xd88b42,0x6c4437,0x505367,0xe1bc87};

// Prefer native Simplified Chinese fonts. A stock English Windows image may
// not have the optional CJK fonts installed. Never draw an unlabeled control.
struct Faces {
    const wchar_t *text=nullptr, *wordmark=nullptr;
    bool chinese=true;
    static const wchar_t* first(std::initializer_list<const wchar_t*> names) {
        for(auto name:names) {
            gd::FontFamily family(name);
            if(family.IsAvailable()) return name;
        }
        return nullptr;
    }
    void start() {
        text=first({L"Microsoft YaHei UI",L"Microsoft YaHei",L"DengXian",L"Noto Sans CJK SC",L"SimHei",L"SimSun",L"PingFang SC"});
        chinese=text!=nullptr;
        if(!text) text=first({L"Segoe UI",L"Arial",L"Tahoma",L"Liberation Sans"});
        wordmark=first({L"Segoe UI Black",L"Arial Rounded MT Bold",L"Segoe UI",L"Arial"});
        if(!wordmark) wordmark=text;
    }
};
inline Faces faces;
inline const wchar_t* tr(const wchar_t* cn,const wchar_t* en){return faces.chinese?cn:en;}
inline const wchar_t* nameOf(int n) {
    static constexpr const wchar_t* en[]={L"Calico",L"Bichon",L"Red Panda",L"Lop Bunny",L"Arctic Fox",L"Giant Panda",L"Midnight",L"Marmalade",L"Misty",L"Milk Tea",L"Caramel",L"Cocoa",L"Sesame",L"Cream"};
    return tr(petNames[n],en[n]);
}

inline gd::Color color(unsigned rgb,int alpha=255) {
    return gd::Color((gd::ARGB(alpha)<<24)|(rgb&0xffffff));
}
inline gd::RectF rect(Box b){return {b.x,b.y,b.w,b.h};}
inline void roundPath(gd::GraphicsPath& p,Box b,float radius) {
    float d=std::min({2*radius,b.w,b.h});
    if(d<=0){p.AddRectangle(rect(b));return;}
    if(d==b.w && d==b.h){p.AddEllipse(rect(b));return;}
    p.AddArc(b.x,b.y,d,d,180.f,90.f);
    p.AddArc(b.x+b.w-d,b.y,d,d,270.f,90.f);
    p.AddArc(b.x+b.w-d,b.y+b.h-d,d,d,0.f,90.f);
    p.AddArc(b.x,b.y+b.h-d,d,d,90.f,90.f);
    p.CloseFigure();
}

// The control icons use paths in a 24-unit grid, independent of icon fonts.
enum class Symbol {Heart,Steps,Wind,Paw,Roll,Moon,Back,Play,Pause,Keyboard,Sliders,
                   Check,Screen,Done,LeftRight,Grid,Expand,Sound,Mute,Power};

struct Painter {
    gd::Graphics g;
    Painter(gd::Bitmap* b,float sx,float sy):g(b) {
        g.SetPageUnit(gd::UnitPixel);
        g.SetSmoothingMode(gd::SmoothingModeAntiAlias);
        g.SetPixelOffsetMode(gd::PixelOffsetModeHalf);
        g.SetTextRenderingHint(gd::TextRenderingHintAntiAliasGridFit);
        g.SetInterpolationMode(gd::InterpolationModeHighQualityBicubic);
        g.ScaleTransform(sx,sy);
    }
    void flat(Box b,float radius,unsigned rgb,int a=255) {
        gd::GraphicsPath path;roundPath(path,b,radius);
        gd::SolidBrush brush(color(rgb,a));g.FillPath(&brush,&path);
    }
    void disc(float x,float y,float r,unsigned rgb,int a=255) {
        gd::SolidBrush brush(color(rgb,a));g.FillEllipse(&brush,x-r,y-r,2*r,2*r);
    }
    void edgeOf(Box b,float r,unsigned rgb,float w=1,int a=255) {
        gd::GraphicsPath path;roundPath(path,b.inset(w/2),r-w/2);
        gd::Pen pen(color(rgb,a),w);g.DrawPath(&pen,&path);
    }
    void line(float x1,float y1,float x2,float y2,float w,unsigned rgb) {
        gd::Pen p(color(rgb),w);
        p.SetLineCap(gd::LineCapRound,gd::LineCapRound,gd::DashCapRound);
        g.DrawLine(&p,x1,y1,x2,y2);
    }
    void lift(Box box,float r,int a=21,float glow=7,unsigned rgb=0x713914) {
        // Small nested strokes give cards a soft contact and a diffuse shadow.
        for(int i=1;i<=7;++i){
            float d=i*glow/8;
            flat(box.inset(-d).offset(0,glow*.31f),r+d,rgb,std::max(1,a*(8-i)/28));
        }
    }
    void gradient(Box b,float r,unsigned top,unsigned bottom) {
        gd::LinearGradientBrush brush(gd::PointF(b.x,b.y-1),gd::PointF(b.x,b.y+b.h+1),color(top),color(bottom));
        gd::GraphicsPath p;roundPath(p,b,r);g.FillPath(&brush,&p);
    }
    void halo(float x,float y,float r,unsigned c,int a) {
        gd::GraphicsPath p;p.AddEllipse(x-r,y-r,r*2,r*2);
        gd::PathGradientBrush brush(&p);
        brush.SetCenterPoint(gd::PointF(x,y));brush.SetCenterColor(color(c,a));
        gd::Color outside=color(c,0);int n=1;brush.SetSurroundColors(&outside,&n);
        g.FillPath(&brush,&p);
    }
    void star(float x,float y,float r,unsigned c,int alpha=255) {
        auto old=g.Save();g.TranslateTransform(x,y);g.RotateTransform(7);g.ScaleTransform(r*.8f,r);
        gd::GraphicsPath p;
        p.AddBezier(0.f,-1.f,.18f,-.26f,.24f,-.21f,1.f,0.f);
        p.AddBezier(1.f,0.f,.24f,.21f,.18f,.26f,0.f,1.f);
        p.AddBezier(0.f,1.f,-.18f,.26f,-.24f,.21f,-1.f,0.f);
        p.AddBezier(-1.f,0.f,-.24f,-.21f,-.18f,-.26f,0.f,-1.f);
        gd::SolidBrush brush(color(c,alpha));g.FillPath(&brush,&p);g.Restore(old);
    }
    void image(gd::Image* bitmap,Box box,bool anim=false) {
        if(!bitmap) return;
        if(anim) g.SetInterpolationMode(gd::InterpolationModeBilinear);
        g.DrawImage(bitmap,rect(box),0.f,0.f,float(bitmap->GetWidth()),float(bitmap->GetHeight()),gd::UnitPixel);
        if(anim) g.SetInterpolationMode(gd::InterpolationModeHighQualityBicubic);
    }
    void label(const wchar_t* text,float x,float y,float pt,bool bold=false,unsigned c=ink,
               bool left=false,float maxW=0,bool brand=false) {
        gd::FontFamily family(brand?faces.wordmark:faces.text);
        const gd::FontFamily* fam=family.IsAvailable()?&family:gd::FontFamily::GenericSansSerif();
        int weight=bold&&fam->IsStyleAvailable(gd::FontStyleBold)?gd::FontStyleBold:gd::FontStyleRegular;
        gd::Font font(fam,pt,weight,gd::UnitPixel);
        gd::StringFormat fmt(gd::StringFormat::GenericTypographic());
        fmt.SetFormatFlags(fmt.GetFormatFlags()|gd::StringFormatFlagsNoWrap|gd::StringFormatFlagsNoClip);
        fmt.SetAlignment(left?gd::StringAlignmentNear:gd::StringAlignmentCenter);
        fmt.SetLineAlignment(gd::StringAlignmentCenter);
        gd::SolidBrush brush(color(c));
        auto prior=g.Save();
        g.TranslateTransform(x,y);
        if(maxW>0){
            gd::RectF m;
            if(g.MeasureString(text,-1,&font,gd::PointF(0.f,0.f),&fmt,&m)==gd::Ok && m.Width>maxW)
                g.ScaleTransform(maxW/m.Width,1.f);
        }
        g.DrawString(text,-1,&font,gd::PointF(0.f,0.f),&fmt,&brush);
        g.Restore(prior);
    }
    void symbol(Symbol s,float x,float y,float side,unsigned rgb,float tilt=0) {
        auto old=g.Save();
        g.TranslateTransform(x,y);
        if(tilt) g.RotateTransform(tilt);
        g.ScaleTransform(side/24,side/24);g.TranslateTransform(-12,-12);
        gd::SolidBrush fill(color(rgb));
        gd::Pen stroke(color(rgb),2.25f);
        stroke.SetLineCap(gd::LineCapRound,gd::LineCapRound,gd::DashCapRound);
        stroke.SetLineJoin(gd::LineJoinRound);
        auto seg=[&](float x,float y,float u,float v){g.DrawLine(&stroke,x,y,u,v);};
        auto ellipse=[&](float x,float y,float w,float h){g.FillEllipse(&fill,x-w*.5f,y-h*.5f,w,h);};
        auto corner=[&](gd::PointF a,gd::PointF b,gd::PointF c){gd::PointF p[]={a,b,c};g.DrawLines(&stroke,p,3);};
        auto triangle=[&](gd::PointF a,gd::PointF b,gd::PointF c){gd::PointF p[]={a,b,c};g.FillPolygon(&fill,p,3);};
        auto check=[&](){corner({4,12},{10,18},{20,5});};
        gd::GraphicsPath p;
        switch(s) {
            case Symbol::Paw:{
                for(int d:{-1,1}) for(int j:{0,1}){
                    auto st=g.Save();g.TranslateTransform(12.f+d*(j?9.f:3.2f),j?8.f:4.2f);
                    g.RotateTransform(d*(j?26.f:8.f));ellipse(0,0,5.15f,6.9f);g.Restore(st);
                }
                p.AddBezier(6,14,9,8,15,8,18,14);
                p.AddBezier(18,14,23,19,21,24,16,22);
                p.AddBezier(16,22,13,21,11,21,8,22);
                p.AddBezier(8,22,3,24,1,19,6,14);g.FillPath(&fill,&p);
                break;
            }
            case Symbol::Heart:
                p.AddBezier(12,22,0,15,-2,7,5,3);
                p.AddBezier(5,3,8,1,11,4,12,6);
                p.AddBezier(12,6,14,3,16,1,19,3);
                p.AddBezier(19,3,26,7,24,15,12,22);
                g.FillPath(&fill,&p);break;
            case Symbol::Steps:
                for(int d:{-1,1}){
                    auto st=g.Save();g.TranslateTransform(12.f+4.8f*d,11.5f+2.8f*d);g.RotateTransform(12.f*d);
                    ellipse(0,-2.6f,7,10.2f);flat({-2.8f,3.6f,5.6f,4.4f},1.7f,rgb);g.Restore(st);
                }break;
            case Symbol::Wind:
                seg(2,7,11,7);g.DrawArc(&stroke,8,1,6,6,90,-235);
                seg(1,13,18,13);g.DrawArc(&stroke,15,7,6,6,90,-225);
                seg(3,18,11,18);g.DrawArc(&stroke,8,18,6,5,-90,205);break;
            case Symbol::Roll:
                g.DrawArc(&stroke,3,3,18,18,-136,130);triangle({17,9},{24,9},{21,14});
                g.DrawArc(&stroke,3,3,18,18,44,130);triangle({0,15},{7,15},{3,10});break;
            case Symbol::Moon:
                p.AddBezier(9,3,-4,7,2,28,16,22);p.AddBezier(16,22,19,21,21,19,21,16);
                p.AddBezier(21,16,11,18,6,11,9,3);g.FillPath(&fill,&p);
                stroke.SetWidth(1.6f);seg(13,3,18,3);seg(18,3,13,8);seg(13,8,18,8);
                seg(19,9,22,9);seg(22,9,19,12);seg(19,12,22,12);break;
            case Symbol::Back:
                g.DrawArc(&stroke,4,5,16,16,178,-270);corner({12,1},{8,5},{12,9});break;
            case Symbol::Play:triangle({5,2},{22,12},{5,22});break;
            case Symbol::Pause:flat({5,3,5,18},1.5f,rgb);flat({14,3,5,18},1.5f,rgb);break;
            case Symbol::Keyboard:
                edgeOf({1,5,22,14},2.2f,rgb,1.9f);
                for(int a=5;a<21;a+=3)for(int b=9;b<=13;b+=3)disc(float(a),float(b),.94f,rgb);
                flat({6,14.3f,12,1.8f},.8f,rgb);break;
            case Symbol::Sliders:
                for(int i=0;i<3;++i){
                    float x=i==1?8:16, y=5.f+7*i;
                    seg(2,y,x-3,y);seg(x+3,y,22,y);edgeOf({x-3.8f,y-2.7f,7.6f,5.4f},2,rgb,1.6f);
                }break;
            case Symbol::Check:stroke.SetWidth(3.f);check();break;
            case Symbol::Done:
                disc(12,12,10,rgb);stroke.SetColor(color(0xffe9d8));
                corner({7,12},{11,16},{17,9});break;
            case Symbol::Screen:
                edgeOf({2,3,20,14},2,rgb,2);seg(12,17,12,20);seg(8,20,16,20);break;
            case Symbol::LeftRight:
                seg(2,12,22,12);corner({7,7},{2,12},{7,17});corner({17,7},{22,12},{17,17});break;
            case Symbol::Grid:
                for(float xx:{2.f,13.f})for(float yy:{2.f,13.f})edgeOf({xx,yy,8,8},2,rgb,1.7f);
                break;
            case Symbol::Expand:
                seg(3,3,10,10);corner({3,9},{3,3},{9,3});seg(14,14,21,21);corner({21,15},{21,21},{15,21});break;
            case Symbol::Sound:case Symbol::Mute:
                p.AddLine(1,9,6,9);p.AddLine(6,9,12,4);p.AddLine(12,4,12,20);
                p.AddLine(12,20,6,15);p.AddLine(6,15,1,15);p.CloseFigure();g.FillPath(&fill,&p);
                if(s==Symbol::Sound){g.DrawArc(&stroke,7,5,11,14,-44,88);g.DrawArc(&stroke,4,1,18,22,-43,86);}
                else {seg(16,9,22,15);seg(16,15,22,9);}break;
            case Symbol::Power:
                seg(12,2,12,11);g.DrawArc(&stroke,3,3,18,18,-55,290);break;
        }
        g.Restore(old);
    }
};
} // namespace pawui


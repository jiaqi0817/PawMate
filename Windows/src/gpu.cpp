#include "gpu.h"
#include "common.h"
#include "gpu_shaders.h"
#include <cstdint>
#include <cstdio>

#ifdef _WIN32
# include <windows.h>
# include <process.h>
# include <GL/gl.h>
# include <GL/glext.h>
# include <GL/wglext.h>
#else
# define GL_SILENCE_DEPRECATION 1
# include <OpenGL/OpenGL.h>
# include <OpenGL/gl3.h>
#endif

namespace {
#ifdef _WIN32
// Load the desktop GL entry points only after selecting the display driver.
// Windows' opengl32 library directly exports just the 1.1 calls.
#define PAW_GL_FUNCTIONS(F) \
 F(CREATESHADER,CreateShader) F(SHADERSOURCE,ShaderSource) \
 F(COMPILESHADER,CompileShader) F(GETSHADERIV,GetShaderiv) \
 F(GETSHADERINFOLOG,GetShaderInfoLog) F(DELETESHADER,DeleteShader) \
 F(CREATEPROGRAM,CreateProgram) F(ATTACHSHADER,AttachShader) \
 F(LINKPROGRAM,LinkProgram) F(GETPROGRAMIV,GetProgramiv) \
 F(GETPROGRAMINFOLOG,GetProgramInfoLog) F(DELETEPROGRAM,DeleteProgram) \
 F(USEPROGRAM,UseProgram) F(GETUNIFORMLOCATION,GetUniformLocation) \
 F(UNIFORM1F,Uniform1f) F(UNIFORM4FV,Uniform4fv) \
 F(GENVERTEXARRAYS,GenVertexArrays) F(BINDVERTEXARRAY,BindVertexArray) \
 F(GENFRAMEBUFFERS,GenFramebuffers) F(BINDFRAMEBUFFER,BindFramebuffer) \
 F(FRAMEBUFFERTEXTURE2D,FramebufferTexture2D) \
 F(CHECKFRAMEBUFFERSTATUS,CheckFramebufferStatus)
#define DECLARE_GL(T, N) PFNGL##T##PROC gl##N=nullptr;
PAW_GL_FUNCTIONS(DECLARE_GL)
#undef DECLARE_GL

template<class Fn> bool entry(Fn& fn, const char* symbol) {
    PROC p=wglGetProcAddress(symbol);
    // Unsupported extensions can also return a reserved sentinel.
    auto n=reinterpret_cast<uintptr_t>(p);
    if(n<=3 || n==UINTPTR_MAX) return false;
    fn=reinterpret_cast<Fn>(p);
    return true;
}
struct Backend {
    HWND window=nullptr;
    HDC dc=nullptr;
    HGLRC context=nullptr;
    ATOM klass=0;
    bool prepareWindow(){
        if(dc)return true;
        WNDCLASSW wc{};
        wc.style=CS_OWNDC;
        wc.hInstance=GetModuleHandleW(nullptr);
        wc.lpfnWndProc=DefWindowProcW;
        wc.lpszClassName=L"PawMate.OffscreenGL.018";
        klass=RegisterClassW(&wc);
        if(!klass)return false;
        window=CreateWindowExW(WS_EX_TOOLWINDOW|WS_EX_NOACTIVATE,wc.lpszClassName,
                L"",WS_POPUP,0,0,8,8,nullptr,nullptr,wc.hInstance,nullptr);
        return window&&(dc=GetDC(window))!=nullptr;
    }
    bool open(){
        if(!prepareWindow())return false;
        // Driver enumeration and pixel-format selection can themselves be
        // slow on first use. Do them in the same worker as shader setup.
        PIXELFORMATDESCRIPTOR fmt{};
        fmt.nSize=sizeof(fmt);
        fmt.nVersion=1;
        fmt.dwFlags=PFD_DRAW_TO_WINDOW|PFD_SUPPORT_OPENGL|PFD_DOUBLEBUFFER;
        fmt.iPixelType=PFD_TYPE_RGBA;
        fmt.cColorBits=32;
        fmt.iLayerType=PFD_MAIN_PLANE;
        int pixel=ChoosePixelFormat(dc,&fmt);
        if(!pixel||!SetPixelFormat(dc,pixel,&fmt))return false;
        // Use a minimal bootstrap context to obtain WGL extensions.
        context=wglCreateContext(dc);
        if(!context||!wglMakeCurrent(dc,context))return false;
        // Some ICDs only expose 2.1 with the legacy context constructor.
        // Ask for the profile used by the GLSL tests. A modern compatibility
        // context is also fine when explicit profiles are unavailable.
        PFNWGLCREATECONTEXTATTRIBSARBPROC createProfile=nullptr;
        if(entry(createProfile,"wglCreateContextAttribsARB")){
            for(int version: {33,41}){
                const int attributes[]={WGL_CONTEXT_MAJOR_VERSION_ARB,version/10,
                    WGL_CONTEXT_MINOR_VERSION_ARB,version%10,WGL_CONTEXT_PROFILE_MASK_ARB,
                    WGL_CONTEXT_CORE_PROFILE_BIT_ARB,WGL_CONTEXT_FLAGS_ARB,
                    WGL_CONTEXT_FORWARD_COMPATIBLE_BIT_ARB,0};
                HGLRC modern=createProfile(dc,nullptr,attributes);
                if(!modern)continue;
                if(wglMakeCurrent(dc,modern)){
                    wglDeleteContext(context);
                    context=modern;
                    break;
                }
                wglDeleteContext(modern);
                if(!wglMakeCurrent(dc,context))return false;
            }
        }
#ifdef PAWMATE_GPU_TRACE
        std::fprintf(stderr,"GL %s (%s)\n",glGetString(GL_VERSION),glGetString(GL_RENDERER));
#endif
        GLint major=0,minor=0;
        glGetIntegerv(GL_MAJOR_VERSION,&major);
        glGetIntegerv(GL_MINOR_VERSION,&minor);
        if(major<3||(major==3&&minor<3))return false;
#define LOAD_GL(T,N) if(!entry(gl##N,"gl" #N))return false;
        PAW_GL_FUNCTIONS(LOAD_GL)
#undef LOAD_GL
        return true;
    }
    bool current()const{return wglGetCurrentContext()==context || wglMakeCurrent(dc,context)!=FALSE;}
    void close(){
        if(context){
            if(wglGetCurrentContext()==context)wglMakeCurrent(nullptr,nullptr);
            wglDeleteContext(context);
        }
        if(dc)ReleaseDC(window,dc);
        if(window)DestroyWindow(window);
        if(klass)UnregisterClassW(MAKEINTATOM(klass),GetModuleHandleW(nullptr));
        *this={};
    }
};
#else
// The regression test exercises the same GLSL, uniforms, framebuffer and
// readback on the original artwork workstation using an offscreen context.
struct Backend {
    CGLContextObj context=nullptr;
    bool open(){
        CGLPixelFormatAttribute a[]={kCGLPFAOpenGLProfile,
            CGLPixelFormatAttribute(kCGLOGLPVersion_GL4_Core),
            kCGLPFAAccelerated,CGLPixelFormatAttribute(0)};
        CGLPixelFormatObj pf=nullptr;
        GLint n=0;
        if(CGLChoosePixelFormat(a,&pf,&n)||!pf)return false;
        CGLError err=CGLCreateContext(pf,nullptr,&context);
        CGLReleasePixelFormat(pf);
        return !err&&context&&current();
    }
    bool current()const{return CGLGetCurrentContext()==context||!CGLSetCurrentContext(context);}
    void close(){
        if(context){
            if(CGLGetCurrentContext()==context)CGLSetCurrentContext(nullptr);
            CGLReleaseContext(context);
        }
        context=nullptr;
    }
};
#endif

void diagnostic(const char* log){
#if defined(_WIN32) && !defined(PAWMATE_GPU_TRACE)
    OutputDebugStringA(log);
#else
    std::fprintf(stderr,"%s\n",log);
#endif
}
GLuint compile(GLenum stage, const char* source){
    GLuint id=glCreateShader(stage);
    if(!id)return 0;
    glShaderSource(id,1,&source,nullptr);
    glCompileShader(id);
    GLint ok=0;
    glGetShaderiv(id,GL_COMPILE_STATUS,&ok);
    if(ok)return id;
    char log[2048]={};
    glGetShaderInfoLog(id,sizeof(log),nullptr,log);
    diagnostic(log);
    glDeleteShader(id);
    return 0;
}
struct Program {
    GLuint id=0;
    GLint canvas=-1,params=-1;
    void build(GLuint vert,const char* fragSource){
        auto frag=compile(GL_FRAGMENT_SHADER,fragSource);
        if(!frag)return;
        id=glCreateProgram();
        if(!id){glDeleteShader(frag);return;}
        glAttachShader(id,vert);
        glAttachShader(id,frag);
        glLinkProgram(id);
        glDeleteShader(frag);
        GLint ok=0;
        glGetProgramiv(id,GL_LINK_STATUS,&ok);
        if(ok){
            canvas=glGetUniformLocation(id,"canvas");
            params=glGetUniformLocation(id,"params[0]");
            if(canvas!=-1&&params!=-1)return;
        }
        char log[2048]={};
        glGetProgramInfoLog(id,sizeof(log),nullptr,log);
        diagnostic(log);
        glDeleteProgram(id);
        id=0;
    }
};
struct Renderer {
    Backend backend;
    bool started=false,ready=false;
    Program programs[2];
    GLuint vao=0,framebuffer=0,texture=0;
    int capacity=0;
    bool initialize(){
        if(!backend.open())return false;
        auto vert=compile(GL_VERTEX_SHADER,shaderVertex);
        if(!vert)return false;
        programs[0].build(vert,shaderPets);
        programs[1].build(vert,shaderCompanions);
        glDeleteShader(vert);
        if(!programs[0].id&&!programs[1].id)return false;
        glGenVertexArrays(1,&vao);
        glBindVertexArray(vao);
        glGenFramebuffers(1,&framebuffer);
        glBindFramebuffer(GL_FRAMEBUFFER,framebuffer);
        glGenTextures(1,&texture);
        glBindTexture(GL_TEXTURE_2D,texture);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MIN_FILTER,GL_NEAREST);
        glTexParameteri(GL_TEXTURE_2D,GL_TEXTURE_MAG_FILTER,GL_NEAREST);
        glDisable(GL_DITHER);
        glDisable(GL_BLEND);
        glPixelStorei(GL_PACK_ALIGNMENT,4);
        return vao&&framebuffer&&texture&&glGetError()==GL_NO_ERROR;
    }
    bool draw(const float* data,bool special,int side,unsigned char* target){
        if(!started){
            started=true;
            ready=initialize();
            // Window destruction is always deferred to the owner thread.
            // In particular, the warm-up worker must never call DestroyWindow.
        }
        if(!ready)return false;
        const auto& program=programs[special?1:0];
        if(!program.id)return false;
        if(!backend.current())return false;
        // One reusable surface for gallery and desktop. A DPI change only
        // grows the backing store once. Viewport coordinates exclude padding.
        if(side>capacity){
            int extent=256;
            while(extent<side)extent*=2;
            glTexImage2D(GL_TEXTURE_2D,0,GL_RGBA8,extent,extent,0,GL_RGBA,GL_UNSIGNED_BYTE,nullptr);
            glFramebufferTexture2D(GL_FRAMEBUFFER,GL_COLOR_ATTACHMENT0,GL_TEXTURE_2D,texture,0);
            glDrawBuffer(GL_COLOR_ATTACHMENT0);
            glReadBuffer(GL_COLOR_ATTACHMENT0);
            if(glGetError()!=GL_NO_ERROR||glCheckFramebufferStatus(GL_FRAMEBUFFER)!=GL_FRAMEBUFFER_COMPLETE)return false;
            capacity=extent;
        }
        glViewport(0,0,side,side);
        glUseProgram(program.id);
        glUniform4fv(program.params,7,data);
        glUniform1f(program.canvas,static_cast<GLfloat>(side));
        glDrawArrays(GL_TRIANGLES,0,3);
        // Both gl_FragCoord.y and glReadPixels begin at GL's bottom row.
        // Using that row as Metal's row zero writes a top-down DIB directly.
        glReadPixels(0,0,side,side,GL_BGRA,GL_UNSIGNED_BYTE,target);
        return glGetError()==GL_NO_ERROR;
    }
};
Renderer renderer;
bool closing=false;
#ifdef _WIN32
HANDLE warming=nullptr;
unsigned __stdcall warmShaders(void*) {
    // Force deferred driver compilation for BOTH programs. Use the same
    // framebuffer and context the UI will take over after the worker exits.
    unsigned char pixels[16*16*4];
    for(int look: {6,0}){
        GLfloat data[28];
        makeUniforms(Pose{},look,data);
        if(!renderer.draw(data,look<6,16,pixels))renderer.programs[look<6?1:0].id=0;
    }
    if(wglGetCurrentContext())wglMakeCurrent(nullptr,nullptr);
    return 0;
}
bool warmupComplete(bool wait){
    if(!warming)return true;
    if(!wait){
        if(WaitForSingleObject(warming,0)!=WAIT_OBJECT_0)return false;
    } else {
        // Some drivers send a synchronous message to their pixel format's
        // HWND on setup. Service only these sent messages while closing.
        // Do not dispatch queued timer, input, tray or quit notifications.
        while(MsgWaitForMultipleObjects(1,&warming,FALSE,INFINITE,QS_SENDMESSAGE)==WAIT_OBJECT_0+1){
            MSG msg{};
            PeekMessageW(&msg,nullptr,0,0,PM_NOREMOVE|PM_QS_SENDMESSAGE);
        }
        WaitForSingleObject(warming,INFINITE);
    }
    CloseHandle(warming);
    warming=nullptr;
    return true;
}
#endif
}

void gpuWarmup(){
#ifdef _WIN32
    // Only the UI thread creates or destroys the hidden CS_OWNDC window.
    // The worker needs merely a valid DC; the owner never touches GL while
    // the worker has exclusive access to this private renderer.
    if(closing||warming||renderer.started)return;
    if(!renderer.backend.prepareWindow()){
        renderer.backend.close();
        renderer.started=true;
        return;
    }
    warming=reinterpret_cast<HANDLE>(_beginthreadex(nullptr,0,warmShaders,nullptr,0,nullptr));
    // In low-memory situations _beginthreadex can fail. Keep the ordinary
    // synchronous initialization path available in that case.
#endif
}

bool gpuRender(const Pose& pose,int look,int side,unsigned char* bgra){
    if(closing||look<0||look>13||side<=0||side>2048||!bgra)return false;
#ifdef _WIN32
    if(!warmupComplete(false))return false;
#endif
    GLfloat params[28];
    makeUniforms(pose,look,params);
    return renderer.draw(params,look<6,side,bgra);
}
void gpuShutdown(){
    if(closing)return;
    closing=true;
#ifdef _WIN32
    warmupComplete(true);
#endif
    renderer.backend.close(); // The private, non-shared context owns all GL resources.
    renderer=Renderer{};
    closing=false;
}

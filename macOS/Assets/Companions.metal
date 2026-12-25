#include <metal_stdlib>
using namespace metal;

// Actor coordinates: +X toward the nose, +Y across the shoulders, +Z up.
// All coordinates are in hundredths of the square companion canvas.
struct Input { float4 motion, action, follow, style; };
struct Limb { float3 shoulder, knee, ankle, toe; float stance, bank; };
struct Pet {
    int kind;
    float dog, h, sprint, t, gait, pace, sleep, shut, smile, phase, sleepTime;
    float3 head, chest, rump, tail[9];
    float nod, pitch, ear, earTilt, paws, play, bank, tilt, sway, rear, chestTurn, look, faceDir;
    Limb foot[4];
};
float2 rot(float2 v,float a) {
    float c=cos(a),s=sin(a); return float2(c*v.x-s*v.y,s*v.x+c*v.y);
}
float soft(float a,float b,float k) {
    float h=max(0.f,k-abs(a-b));return min(a,b)-h*h*(0.25f/k);
}
float egg(float3 p,float3 r) {
    float3 q=p/r;float l=length(q);
    return (l-1.f)*l/max(0.0001f,length(q/r));
}
float tube(float3 p,float3 a,float3 b,float r1,float r2) {
    float3 ab=b-a;
    float u=saturate(dot(p-a,ab)/max(0.001f,dot(ab,ab)));
    return length(p-a-u*ab)-mix(r1,r2,u);
}
void shape(thread float2& hit,float d,float mat) {
    if(d<hit.x) hit=float2(d,mat);
}
void joinShape(thread float2& hit,float d,float mat,float k) {
    if(d<hit.x)hit.y=mat;
    hit.x=soft(hit.x,d,k);
}
// The shoulders lead, the pelvis follows. Use a short dwell on the back,
// with zero angular velocity in the crouch and at the end of recovery.
float bankAt(float k) {
    float f=smoothstep(0.08f,0.91f,k);
    return 6.2831853f*f+0.49f*sin(6.2831853f*f);
}
float3 banked(float3 v,float a) {v.yz=rot(v.yz,a);return v;}
float arc(float x,float c,float width) {
    float d=(x-c)/width;return exp(-d*d);
}
Pet rig(constant Input& ctl, float4 steering, float4 detail, float4 pounce) {
    Pet a;
    float t=ctl.motion.w, g=ctl.motion.z*6.2831853f;
    float k=ctl.action.z;
    float play=ctl.follow.z;
    float nap=ctl.action.w*(1-play);
    // Double click: compress, pivot on planted hind feet, then throw BOTH
    // wrists out ahead of the nose. Shoulders absorb the blow after contact.
    float uP=pounce.x;
    float power=pounce.y*(1-play)*(1-nap)*smoothstep(0.f,0.05f,uP)*(1-smoothstep(0.91f,1.f,uP));
    float driveP=power*smoothstep(0.f,0.081f,uP)*(1-smoothstep(0.67f,0.97f,uP));
    float coil=power*smoothstep(0.f,0.054f,uP)*(1-smoothstep(0.054f,0.141f,uP));
    float stand=power*smoothstep(0.052f,0.201f,uP)*(1-smoothstep(0.225f,0.342f,uP));
    float fling=power*smoothstep(0.219f,0.32f,uP)*(1-smoothstep(0.523f,0.888f,uP));
    float down=power*smoothstep(0.244f,0.362f,uP)*(1-smoothstep(0.50f,0.867f,uP));
    float rebound=power*arc(uP,0.442f,0.055f);
    float recover=power*arc(uP,0.816f,0.063f);
    float adjustment=(1.f-nap)*(1.f-play)*(1.f-ctl.action.x)*(1-driveP);
    float settle=detail.z*adjustment, lagLoad=detail.w*adjustment;
    float lead=steering.x*adjustment;
    float bankTurn=steering.y*adjustment;
    float pivot=steering.z*adjustment;
    float turn=ctl.motion.x;
    float dir=cos(ctl.style.z)>=0?1.f:-1.f;
    float dog=ctl.style.x;
    float wristReach=ctl.action.x*(1-play);
    float v=ctl.motion.y*(1-play)*(1-driveP), h=wristReach*(1-driveP);
    float back=smoothstep(0.21f,0.46f,k)*(1-smoothstep(0.55f,0.79f,k));
    a.play=play;
    a.chestTurn=dir*bankAt(k+0.018f);
    a.rear=dir*bankAt(k-0.030f);
    a.bank=dir*bankAt(k+0.045f);
    a.sway=dir*play*(6.4f*sin(6.2831853f*k)-1.6f*sin(12.56637f*k));
    a.look=sin(t*1.33f+0.23f)*0.18f*(1-v)+0.47f*v+0.36f*h;
    a.faceDir=dir;
    // Walking and galloping have distinct contact patterns. A walk has four
    // successive footfalls, while a gallop has a gathered and an extended pose.
    float b=smoothstep(0.36f,0.96f,v), run=b*(1-h);
    float enabled=smoothstep(0.004f,0.129f,v);
    float walking=max(enabled,pivot)*(1.f-b)*(1.f-nap)*(1.f-play);
    // On a hard stop, don't re-lift all four feet as the run blends into a walk.
    walking*=1.f-0.68f*smoothstep(0.08f,0.51f,settle);
    float load=walking*(1.f-h);
    float lengthStep=100.f*ctl.style.w;
    float shoulderWave=cos(g-1.02f);
    float hipWave=cos(g+0.60f);
    float walkBob=cos(g*2.f-1.83f);
    float walkWeight=load*(0.75f+0.25f*smoothstep(0.15f,0.34f,v))*(1.f-0.53f*pivot);

    float u=1-nap;
    float air=pow(0.5f+0.5f*cos(g+0.22f),2.f)*run*(5.4f-dog*1.5f);
    float hop=sin(2*g-0.4f)*run*(0.8f+dog*0.55f);
    float breath=cos(2.55f*t)*0.42f;
    a.t=t;a.h=h;a.gait=g;a.dog=dog;a.pace=v;a.sprint=run;a.sleep=nap;
    // The pelvis settles first, then paws and chin. Use elapsed sleep time
    // for the breath and ear twitch so the wake can reverse from any pose.
    a.sleepTime=steering.w;
    float lower=smoothstep(0.02f,0.66f,nap);
    float fold=smoothstep(0.14f,0.76f,nap);
    float rest=smoothstep(0.30f,0.94f,nap);
    float theta=steering.w*(2.12f+dog*0.28f);
    float inhale=sin(theta+0.14f*sin(theta));
    float exhale=sin(theta-0.34f+0.14f*sin(theta-0.34f));
    a.shut=max(smoothstep(0.15f,0.79f,nap),(1.f-nap)*(1-smoothstep(0.013f,0.102f,abs(fmod(t,3.7f)-1.53f))));
    a.smile=dog*(0.015f+0.985f*smoothstep(0.17f,0.66f,v))*u;
    a.smile=mix(a.smile,dog*(0.4f+0.45f*back),play);
    a.shut=mix(a.shut,saturate(1.16f*arc(k,0.24f,0.068f)+1.14f*arc(k,0.74f,0.073f)),play);
    a.phase=ctl.action.z;
    float bounce=air+hop;
    a.rump=mix(float3(-14.4f-1.4f*cos(g)*run,0,21.9f+air+hop*0.48f+breath*0.6f),
               float3(-11,-dir*2.2f,14.1f+0.91f*inhale),lower);
    a.chest=mix(float3(10.9f+1.6f*cos(g)*run,0,23.1f+bounce+breath-4.5f*h),
                float3(5,-dir,13.3f+1.24f*inhale),fold);
    a.head=mix(float3(16.4f+3.1f*run+1.15f*h,0,37.1f-1.2f*dog+bounce+breath-4.4f*run-5.f*h),
               float3(12.8f,dir*6.55f,21.1f+0.85f*exhale),rest);
    a.head.z+=1.36f*(lower-rest);
    // Transfer load towards the shoulders under braking, then recover
    // as the head, ears and tip of the tail catch up a fraction later.
    a.rump.z+=1.84f*min(0.f,settle);
    a.chest.z-=2.78f*max(0.f,settle);
    a.head.x+=1.8f*settle;
    a.head.z+=1.24f*lagLoad-3.34f*max(0.f,settle);
    // Weight passes diagonally across the spine. The shoulders rise with the
    // supporting forefoot, the hips lead the next step and the head follows.
    a.chest+=walkWeight*float3(0.52f*sin(g*2.f-1.f),1.38f*shoulderWave,1.38f*walkBob+0.5f);
    a.rump+=walkWeight*float3(-0.43f*sin(2.f*g),1.48f*hipWave,-1.04f*walkBob+0.52f);
    a.head+=walkWeight*float3(1.65f+0.81f*sin(2*g-1.f),1.26f*cos(g-1.45f),
                          (1.17f+0.54f*dog)*cos(2*g-2.46f)-0.76f);
    a.nod=dir*(1.05f*nap+0.014f*rest*exhale)+(0.041f*cos(t*1.6f)*(1-v)+cos(ctl.motion.x)*(0.28f-0.09f*run))*u;
    a.pitch=mix(-0.06f+0.043f*sin(g-0.35f)*v+0.03f*sin(1.6f*t)-0.17f*h+0.09f*sin(ctl.motion.x),0.02f,nap);
    a.pitch+=0.06f*lagLoad-0.11f*settle+0.021f*rest*exhale;
    a.ear=0.8f*sin(g-0.47f)*v+0.62f*lagLoad-0.42f*settle;
    a.earTilt=0.29f*run+0.11f*sin(g-1.2f)*v+0.22f*nap;
    a.paws=ctl.follow.w;
    float curiosity=(0.38f+0.62f*arc(fmod(t,5.7f),1.63f,0.6f))*(1-v)*(1-h)*u;
    a.tilt=(0.18f*sin(1.43f*t)+0.046f)*curiosity*(1-play);
    a.nod+=0.095f*curiosity*cos(1.56f*t)*(1-walking);
    a.nod+=walkWeight*(0.044f*sin(g-1.12f)-0.055f*cos(turn));
    a.tilt=mix(a.tilt,0.062f*cos(g-0.67f),walkWeight);
    a.pitch+=walkWeight*(0.052f*sin(2*g-1.49f)-0.021f);
    a.ear+=walkWeight*(0.44f+dog*0.22f)*cos(2*g-3.42f);
    a.earTilt+=0.056f*walkWeight*sin(g-1.13f);
    a.pitch+=0.063f*curiosity*sin(t*1.94f);
    // Lead with the gaze, bend through the shoulders, and leave the hips
    // behind for a beat. The body centre stays over the supporting feet.
    a.nod+=lead*0.78f;
    a.tilt-=bankTurn*0.112f;
    a.tilt+=dir*rest*(0.112f+0.016f*exhale);
    a.head.y+=lead*7.2f;
    a.head.z-=1.85f*abs(bankTurn);
    a.head.x-=1.2f*abs(lead);
    a.chest.y+=1.95f*bankTurn;
    a.chest.z-=1.15f*abs(bankTurn);
    a.rump.y+=1.72f*bankTurn;
    a.pitch-=0.041f*abs(bankTurn);
    float landing=arc(k,0.88f,0.052f);
    float recoil=arc(k,0.938f,0.036f);
    a.chest.z+=play*(-2.1f*landing+2.7f*recoil);
    float headH=19.6f+1.35f*abs(sin(a.bank))+back*(dog>0.5f?0.65f:2.95f);
    a.chest=mix(a.chest,float3(6.4f-2.2f*back,a.sway,13.25f+1.1f*back),play);
    a.rump=mix(a.rump,float3(-12.5f+2.45f*back,a.sway+2.f*dir*sin(6.2831853f*k),13.5f+0.55f*back),play);
    a.head=mix(a.head,float3(20.7f-1.45f*back,a.sway-2.3f*sin(a.bank),headH+2.3f*recoil),play);
    a.nod=mix(a.nod,dir*0.46f*cos(a.bank)+0.30f*sin(a.bank),play);
    a.pitch=mix(a.pitch,-0.16f+0.22f*cos(a.bank)-0.28f*dir*sin(a.bank),play);
    a.ear+=play*(1.43f*sin(a.bank+0.68f)+1.4f*recoil);
    a.earTilt+=play*(0.2f+0.68f*back);
    // First contact: the hind feet stay planted, both wrists flex in unison.
    // Pass this pose into either strike without playing a preliminary swat.
    float ready=(1.f-play)*(1.f-nap)*(1.f-h)*(1.f-power*smoothstep(0.045f,0.14f,uP));
    // The first press already compressed the shoulders. Blend directly into
    // lift instead of dipping a second time on a slower pair of clicks.
    coil*=1.f-0.88f*max(wristReach,max(pounce.z,pounce.w));
    float dip=pounce.z*ready, gather=pounce.w*ready;
    a.rump.xz+=float2(-0.7f*dip-1.5f*gather,-1.05f*dip-0.85f*gather);
    a.chest.xz+=float2(1.6f*dip-1.8f*gather,-3.45f*dip+4.6f*gather);
    a.head.xz+=float2(2.4f*dip-2.3f*gather,-4.45f*dip+2.6f*gather);
    a.pitch+=-0.15f*dip+0.054f*gather;
    a.look+=0.42f*dip+0.23f*gather;
    a.ear+=0.74f*dip+0.38f*gather;
    a.earTilt+=0.14f*dip-0.065f*gather;
    if (power>0.f) {
        a.rump+=float3(-2.1f*coil-2.5f*stand+2.5f*down,0,-2.65f*coil+1.8f*stand+1.6f*down);
        a.chest+=float3(-3.8f*coil-10.2f*stand+4.8f*down,0,-4.0f*coil+12.25f*stand-9.3f*down+1.85f*rebound);
        a.head+=float3(-4.3f*coil-15.8f*stand+4.65f*down,0,-3.9f*coil+4.25f*stand-12.95f*down+2.0f*rebound+1.04f*recover);
        // The far ear projects higher on a rear three-quarter view.
        a.head.z-=1.95f*stand*smoothstep(0.f,0.57f,-sin(turn));
        a.nod+=dir*(0.27f*stand-0.10f*down);
        a.pitch+=0.065f*stand-0.28f*down+0.045f*rebound;
        a.earTilt+=0.40f*stand+0.34f*down;
        a.ear+=0.70f*stand-1.02f*power*arc(uP,0.39f,0.05f)+0.60f*power*arc(uP,0.49f,0.059f);
        a.look+=0.40f*stand;
        a.shut=mix(a.shut,0.59f*arc(uP,0.352f,0.048f),driveP);
    }
    for(int i=0;i<4;i++) {
        const bool fore=i<2;
        float side=(i%2==0 ? 1.f:-1.f);
        float phi=g+(fore ? 0.f:3.141593f)+side*(0.60f+0.12f*dog);
        // The same-side hind paw precedes its forepaw by about a quarter cycle.
        // Contact is linear in distance. During recovery the paw folds, arcs
        // over the ground and reaches ahead, with C1 continuity at both ends.
        float footPhase=fract(ctl.motion.z+(fore ? 0.12f:0.36f)+(side>0?0.f:0.5f));
        const float supportTime=0.568f;
        float swing=saturate((footPhase-supportTime)/(1.f-supportTime));
        float curve=swing*swing*(3.f-2.f*swing);
        float arcHeight=16.f*swing*swing*(1.f-swing)*(1.f-swing);
        float walkX=lengthStep*(0.5f*supportTime-footPhase+curve);
        float liftRun=max(0.f,-sin(phi));
        liftRun*=smoothstep(0.f,0.32f,liftRun);
        float reachRun=(17.05f-1.3f*dog)*cos(phi);
        float lift=arcHeight*walking+b*liftRun;
        // Pivot in short steps: the outside paw traces a longer arc.
        // Offset the planted paw against the body rotation until toe-off.
        float driveArc=(0.5f*supportTime-footPhase+curve)*bankTurn*(1.15f+0.63f*pivot);
        float reach=walkX*walking*(1.f-0.84f*pivot)+reachRun*b;
        float press=fore ? (ctl.follow.w==2 || i==int(ctl.follow.w) ? wristReach:ctl.action.y):0.f;
        float lateral=side*(fore ? 7.15f:7.75f);
        float drive=walking*cos(6.2831853f*(footPhase+0.006f));
        float3 top=(fore ? a.chest:a.rump)+float3(2.65f*drive,lateral,-0.65f+walkWeight*(fore ? 0.85f:-0.66f)*side*shoulderWave);
        float x=(fore ? 13.25f:-15.6f)+reach+walking*(fore ? 1.45f:-1.10f);
        // Root rises through the leap. The paw stays on the floor during support.
        float support=smoothstep(0.56f,0.86f,sin(phi));
        float walkZ=arcHeight*(fore ? 7.12f+dog*0.74f:5.9f)*(1.15f-0.28f*swing);
        float height=4.03f+walking*walkZ+liftRun*b*7.25f+air*0.92f*(1-support);
        float3 toe=float3(x,lateral+0.7f*side*lift,height);
        toe.xy+=float2(-lateral,(fore ? 12.f:-12.f))*driveArc*(1.f-0.82f*b);
        toe.z+=arcHeight*pivot*(1.f-walking)*4.1f;
        float3 wrist=float3(3.7f*dip+8.1f*gather,side*(0.62f*dip+1.85f*gather),7.25f*gather);
        if(fore) toe+=wrist;
        toe=mix(toe,float3(39.4f-2.4f*max(0.f,-side),side*5.1f,4.0f+4.0f*sin(press*3.14f)),press);
        float stage=side*dir;
        float bend=fore ? smoothstep(0.13f+0.09f*stage,0.65f+0.09f*stage,nap):lower;
        float3 paws=float3(19.3f+stage*5.45f+dog*2.8f,dir*(23.f-stage*1.8f-dog*0.8f),4.18f);
        toe=mix(toe,fore ? paws:float3(-6,side*5,4),bend);
        toe.z+=(fore?10.2f:5.8f)*bend*(1.f-bend);
        // Hands gather under the chin, turn outwards, then unfurl along
        // curved paths. Contact stays fixed while the chest springs back.
        float raised=0.f, landed=0.f;
        if(fore && power>0.f) {
            raised=smoothstep(0.048f,0.207f+side*0.009f,uP);
            landed=smoothstep(0.219f,0.32f,uP);
            float travel=smoothstep(0.206f,0.32f,uP);
            float pull=smoothstep(0.524f+0.026f*side,0.894f+0.025f*side,uP);
            // For a double click lift directly from the extended paw. Going
            // via the neutral foot here would create a second, separate tap.
            float3 base=press>0.f ? toe : float3(13.25f,side*7.15f,4.03f)+wrist;
            float3 hand=mix(base,float3(27.3f,side*11.9f,33.88f),raised);
            hand.x=mix(hand.x,38.9f+side*dir*0.56f,travel);
            hand.y=mix(hand.y,side*6.95f,landed);
            hand.z=mix(hand.z,4.06f,landed)+side*1.21f*raised*(1-landed);
            hand.z+=4.f*sin(3.14159265f*landed);
            toe=mix(toe,hand,power*(1-pull));
            toe.z+=power*5.25f*sin(3.14159265f*pull);
        }
        float3 elbow, ankle;
        if(fore) {
            elbow=mix(top,toe,0.47f)+float3(-3.5f-1.6f*lift,0,-0.12f-1.8f*press);
            ankle=mix(elbow,toe,0.67f)+float3(-1.0f,0,-1.45f);
            elbow.x-=1.35f*dip+1.8f*gather;
            ankle.z+=0.60f*dip+1.25f*gather;
            if(power>0.f) {
                float scoop=power*raised*(1-landed);
                elbow.x+=3.82f*scoop+2.75f*fling;
                elbow.y+=side*(4.85f*scoop+1.05f*fling);
                elbow.z-=9.1f*scoop+1.8f*fling;
                ankle.x+=scoop*0.86f+1.70f*fling;
                ankle.y+=side*3.15f*scoop;
                ankle.z+=0.6f*fling-1.18f*scoop;
            }
        } else {
            elbow=mix(top,toe,0.38f)+float3(4.1f+2.0f*lift,0,-0.1f);
            ankle=mix(top,toe,0.75f)+float3(-3.4f-1.8f*lift,0,0.5f);
        }
        float curl=walking*arcHeight*(1.f-press);
        if(fore) {
            elbow.x-=1.4f*curl;
            elbow.z+=1.35f*curl;
            ankle.x+=curl*(4.9f*swing-1.3f);
            ankle.z+=curl*1.88f;
        } else {
            elbow.x+=1.22f*curl;
            ankle.x-=1.46f*curl;
            ankle.z+=0.92f*curl;
        }
        float bank=fore ? a.chestTurn:a.rear;
        if(play>0.f) {
            float3 pivot=fore ? a.chest:a.rump;
            float accent=sin((k*2.f+0.12f)*6.2831853f+side*1.4f+(fore?0.f:1.57f));
            float kick=back*accent;
            float into=smoothstep(0.14f,0.34f,k)*(1-smoothstep(0.69f,0.87f,k));
            float forward=fore ? 12.1f-10.f*into+2.0f*kick:5.f-4.f*into-2.2f*kick;
            float lengthDown=10.1f+into*(8.9f+3.1f*kick);
            float3 joint=float3(0.f,lateral,-0.45f);
            float3 distal=float3(forward,lateral+side*(into*1.7f+1.2f*kick),-lengthDown);
            float3 mid=mix(joint,distal,0.52f)+float3(fore?-4.1f:3.45f,side*1.2f,-1.5f);
            float3 wrist=mix(mid,distal,0.61f)+float3(fore?0.4f:-2.8f,0,-1.3f);
            // A paw tucked against the ground folds at the wrist instead of
            // passing through the floor. Each paw has a different kick phase.
            float3 ball=pivot+banked(distal,bank);
            ball.z=-soft(-ball.z,-4.06f,1.3f);
            top=mix(top,pivot+banked(joint,bank),play);
            elbow=mix(elbow,pivot+banked(mid,bank),play);
            ankle=mix(ankle,pivot+banked(wrist,bank),play);
            toe=mix(toe,ball,play);
            elbow.z=-soft(-elbow.z,fore?-4.45f:-5.9f,1.f);
            ankle.z=-soft(-ankle.z,-3.6f,1.f);
        }
        a.foot[i]={top,elbow,ankle,toe,press,bank};
    }
    // Tail motion travels down the spine with a phase lag. Distance drives
    // the walk wave. At speed the tail streams back and flicks up on push-off.
    float r=ctl.follow.x*(1-h*0.65f)*(1-play)*(1-driveP);
    float lag=sin(t)*1.13f+3.6f*lagLoad+bankTurn*6.0f+clamp(sin(turn)*(cos(turn)-ctl.follow.y)*6.f,-6.f,6.f);
    float meander=mix((2.4f+dog)*sin(t*1.46f), (4.55f+1.44f*dog)*sin(g-1.52f),walking);
    float wag=lag+mix(meander,(8.45f+2.16f*dog)*sin(g-1.86f),r);
    float walkLift=walking*sin(g-1.22f)*2.34f;
    float flick=sin(g-1.92f);
    float rise=air*0.63f;
    a.tail[0]=a.rump+float3(-6,0,3.4f);
    a.tail[1]=mix(float3(-29,0.17f*wag,30+0.2f*walkLift+air+r*(1.9f*sin(g-0.26f)-1.5f)),float3(-35,0,14+0.6f*inhale),smoothstep(0.10f,0.72f,nap));
    a.tail[2]=mix(float3(-36,0.41f*wag+r*3.55f*sin(g-0.74f),
                    39.f+walkLift*0.54f+rise-3.6f*dog+r*(4.3f*sin(g-0.72f)-9.f)),float3(-32.2f,dir*18.6f,7.2f),smoothstep(0.15f,0.84f,nap));
    a.tail[3]=mix(float3(-37.1f-1.5f*r+3.7f*dog,0.78f*wag+r*2.74f*sin(g-1.26f),
                    53.f+walkLift*0.85f+rise-4.1f*dog+r*(7.f*sin(g-1.32f)-19.6f+5.f*dog)),float3(-9,dir*22.8f,5.9f),smoothstep(0.23f,0.92f,nap));
    float tailX=mix(-23.9f+dog*5.15f+walking*2.12f*sin(g-1.6f),-40.6f+4.6f*dog+1.08f*flick,r);
    float tailZ=54.5f+4.25f*lagLoad+walkLift+rise-9.61f*dog+r*(9.3f*flick-22.7f+9.3f*dog);
    float twitch=arc(fmod(steering.w,5.31f),3.82f,0.19f);
    float3 curled=float3(3.3f-6.1f*dog+1.4f*exhale,dir*(22.6f+1.1f*inhale),4.7f+1.6f*dog+2.9f*twitch);
    a.tail[4]=mix(float3(tailX,1.13f*wag,tailZ),curled,smoothstep(0.33f,0.996f,nap));
    float trail=bankAt(k-0.082f);
    float sweep=dir*(9.f*sin(trail-0.4f)+4.5f*sin(2*trail+0.2f));
    a.tail[3].x-=1.55f*dip;
    a.tail[4].xz+=float2(-3.65f*dip+1.9f*gather,-1.8f*dip+1.1f*gather);
    a.tail[0]=mix(a.tail[0],a.rump+banked(float3(-6.8f,0,3.2f),a.rear),play);
    a.tail[1]=mix(a.tail[1],float3(-24,a.sway+0.3f*sweep,12.f+2.1f*cos(trail)),play);
    a.tail[2]=mix(a.tail[2],float3(-34,a.sway+sweep*0.65f,7.7f+2.2f*cos(trail)),play);
    a.tail[3]=mix(a.tail[3],float3(-40+4*dog,a.sway+sweep,7.1f+1.2f*cos(trail)),play);
    a.tail[4]=mix(a.tail[4],float3(-35+3*dog,a.sway+sweep+dir*3.3f,11.f+4.4f*cos(trail)),play);
    if(power>0.f) {
        float sweepBack=power*smoothstep(0.09f,0.262f,uP)*(1-smoothstep(0.26f,0.44f,uP));
        float plume=power*smoothstep(0.286f,0.468f,uP)*(1-smoothstep(0.50f,0.985f,uP));
        a.tail[1].xz+=float2(-3.1f*stand,2.2f*down);
        a.tail[2].xz+=float2(-2.9f*sweepBack,3.8f*plume);
        a.tail[3].xz+=float2(-2.65f*sweepBack+1.75f*plume,-5.4f*sweepBack+5.6f*plume);
        a.tail[4].xz+=float2(-9.8f*sweepBack+7.6f*plume,-9.0f*sweepBack+5.4f*plume);
    }
    // Subdivide a continuous quartic tail, leaving the base attached to the hips.
    float3 t0=a.tail[0],t1=a.tail[1],t2=a.tail[2],t3=a.tail[3],t4=a.tail[4];
    for(int i=1;i<=8;i++){
        float f=i*0.125f,e=1.f-f;
        a.tail[i]=e*e*e*e*t0+4*e*e*e*f*t1+6*e*e*f*f*t2+4*e*f*f*f*t3+f*f*f*f*t4;
    }
    return a;
}
float3 headSpace(float3 p,thread const Pet &a) {
    float3 q=p-a.head;
    q.yz=rot(q.yz,-a.bank-a.tilt);
    q.xy=rot(q.xy,-a.nod);
    q.xz=rot(q.xz,-a.pitch);
    q.yz=rot(q.yz,-0.18f*a.sleep);
    return q;
}
float3 earSpace(float3 q,thread const Pet &a) {
    float nearSide=q.y>0?1.f:-1.f;
    q.y=abs(q.y);
    float flick=arc(fmod(a.t+0.28f*nearSide,4.18f),1.42f,0.12f);
    float flop=nearSide*(0.65f*a.play*sin(a.bank-0.75f)+a.tilt);
    float active=1-a.sleep;
    float dream=fmod(a.sleepTime+nearSide*0.21f,5.22f);
    float twitch=a.sleep*(arc(dream,2.36f,0.135f)-0.52f*arc(dream,2.59f,0.12f));
    q.z-=active*(0.88f*flick+nearSide*0.48f+flop)+1.8f*twitch;
    flick=flick*active+1.33f*twitch;
    
    if(a.dog>0.5f && nearSide>0.f) {
        // Soft folded ear, anchored at the temple with its tip over the cheek.
        q-=float3(2.15f-a.sprint*2.3f,20.55f,5.68f+a.ear*2.12f);
        q.xz=rot(q.xz,0.46f+0.43f*a.sprint+a.ear*0.18f+0.12f*flick);
        q.yz=rot(q.yz,-0.32f+flop*0.41f-0.17f*flick);
    } else {
        q-=float3(-1.62f,14.36f,14.82f+1.21f*a.dog);
        q.xz=rot(q.xz,-a.earTilt-0.11f*a.sprint);
        q.yz=rot(q.yz,0.43f+0.08f*a.dog+0.05f*sin(a.t*2.4f)+0.19f*flick+0.12f*flop);
    }
    return q;
}
// These are visual profiles in the study only. All use the same Pet pose.
enum Profile { Calico=0, Bichon=1, Rust=2, Lop=3, Polar=4, Bamboo=5 };
float2 eyePlane(float3 w,int c) {
    float2 center=float2(10.14f,-0.38f);
    switch(c) {
        case Bichon: center=float2(9.59f,0.91f);break;
        case Rust: center=float2(10.37f,-0.07f);break;
        case Lop: center=float2(10.73f,-0.88f);break;
        case Polar: center=float2(9.32f,0.24f);break;
        case Bamboo: center=float2(10.01f,0.29f);break;
    }
    return float2((w.y-center.x)*0.936f-(w.x-15.55f)*0.351f, w.z-center.y);
}
float2 eyeSize(int c) {
    switch(c){
        case Bichon: return float2(4.35f,4.46f);
        case Rust: return float2(4.41f,4.62f);
        case Lop: return float2(4.15f,4.66f);
        case Polar: return float2(4.65f,4.89f);
        case Bamboo: return float2(3.79f,4.23f);
    }
    return float2(5.09f,5.4f);
}
// The new ears are built around the head-local plane. Do not feed their
// silhouettes back into the skeleton, gait, gaze or gesture transitions.
float3 earLocal(float3 q, thread const Pet &a) {
    int c=a.kind;
    if(c==Calico || c==Polar)return earSpace(q,a);
    float side=q.y>0.f?1.f:-1.f;
    q.y=abs(q.y);
    float flick=arc(fmod(a.t+0.28f*side,4.18f),1.42f,0.12f);
    float sway=side*(0.65f*a.play*sin(a.bank-0.75f)+a.tilt);
    float dream=fmod(a.sleepTime+side*0.21f,5.22f);
    float hinge=(1.f-a.sleep)*(0.88f*flick+0.55f*sway)+a.sleep*(arc(dream,2.36f,0.135f)-0.52f*arc(dream,2.59f,0.12f));
    if(c==Rust || c==Bamboo) {
        q-=float3(-1.19f,c==Rust?16.92f:16.43f,(c==Rust?13.26f:14.1f)+0.69f*hinge);
        q.xz=rot(q.xz,-a.earTilt);
        q.yz=rot(q.yz,0.51f+0.125f*hinge);
    } else if(c==Lop) {
        q-=float3(0.18f,17.47f,12.65f+hinge);
        // A soft ear lying along the neck takes up less space when tucked.
        q.xz=rot(q.xz,0.54f*a.sprint+0.16f*a.ear-0.17f+0.53f*a.play);
        q.y*=1.f+0.16f*a.play;
        q.x+=1.84f*a.play;
        q.yz=rot(q.yz,-0.12f-0.11f*hinge);
    } else {
        q-=float3(0.79f-1.1f*a.sprint,20.69f,1.31f+1.6f*a.ear+0.58f*hinge);
        q.xz=rot(q.xz,0.48f+0.36f*a.sprint+0.29f*a.ear);
        q.yz=rot(q.yz,-0.17f+0.34f*sway);
    }
    return q;
}
float3 tailNode(int i,thread const Pet &a) {
    if(a.kind==Calico)return a.tail[i];
    float u=float(i)*0.125f;
    float3 start=a.tail[0],v=a.tail[i]-start;
    if(a.kind==Bichon) return start+v*float3(0.807f,0.82f,0.791f)+float3(-3.f*u,0,0);
    float zScale=mix(0.78f,0.95f,a.sleep+a.play);
    if(a.kind==Polar)return start+v*float3(0.837f,0.88f,zScale+0.065f)+float3(-3.01f*u*u*(1-a.play)*(1-a.sleep)*(1.f-a.sprint),0.f,1.4f*u);
    return start+v*float3(0.813f,0.86f,zScale+0.037f);
}
float brushRadius(int i,int c) {
    float j=float(i);
    if(c==Rust) return 5.18f+2.22f*sin(0.366f*j)+0.13f*j;
    if(c==Polar) return 4.16f+4.95f*sin(0.325f*j);
    if(c==Bichon) return 4.56f+4.14f*smoothstep(2.05f,7.8f,j);
    return 4.35f+0.64f*sin(0.39f*j)-0.025f*j;
}
float2 field(float3 p,thread const Pet &a) {
    int c=a.kind;
    float stout=c==Bamboo?2.42f:c==Rust?1.21f:c==Bichon?0.89f:c==Lop?1.08f:c==Polar?-0.64f:0.f;
    float belly=egg(p-a.rump,float3(14.25f,14.13f,13.48f)+stout*float3(0.54f,1.f,0.94f));
    belly=soft(belly,egg(p-a.chest,float3(14.64f,13.86f,13.87f)+stout*float3(0.31f,0.81f,0.74f)),8.6f);
    float3 center=(a.rump+a.chest)*0.5f;
    belly=soft(belly,egg(p-center,float3(18.5f,13.35f,12.32f)+stout*float3(0.f,0.91f,1.f)),4.4f);
    float2 d=float2(belly,0);
    if(p.z<44.0f || d.x>3.f) {
        for(int i=0;i<4;i++) {
            Limb k=a.foot[i];
            float leg=tube(p,k.shoulder,k.knee,i<2?6.15f:7.77f,i<2?4.94f:6.17f);
            leg=soft(leg,tube(p,k.knee,k.ankle,4.65f,3.96f),1.75f);
            leg=soft(leg,tube(p,k.ankle,k.toe,4.05f,3.78f),1.22f);
            float3 toeSpace=banked(p-k.toe,-k.bank);
            float paw=egg(toeSpace,float3(5.45f,5.02f,4.22f));
            float3 pads=float3(toeSpace.x,abs(toeSpace.y),toeSpace.z);
            // Three pillowy toe lobes sharing the original toe and sole plane.
            float pad=egg(pads-float3(3.06f,2.78f,-0.54f),float3(2.64f,2.24f,3.00f));
            float middle=egg(toeSpace-float3(3.68f,0,-0.46f),float3(2.54f,2.18f,3.21f));
            paw=soft(paw,soft(pad,middle,0.72f),1.12f);
            float limb=soft(leg-0.48f*stout,paw,2.12f);
            // Reserve separate materials for the limbs so saddle markings
            // stay on the torso when a lifted foot crosses it.
            float id=11.f+float(i);
            if(a.play>0.f && toeSpace.z < -2.f) {
                float bean=length((toeSpace.xy-float2(-1.24f,0))/float2(1.69f,2.13f));
                float toes=min(length(pads.xy-float2(1.56f,1.91f)),length(pads.xy-float2(2.37f,0.f)));
                if(min(bean,toes)<0.98f) id=9.f;
            }
            joinShape(d,limb,id,4.05f);
        }
    }
    if(p.x<3.f || d.x>3.f || a.sleep>0) {
        float f=1000.f;
        if(c==Lop || c==Bamboo){
            float3 bob=a.rump+banked(float3(-14.39f,0,3.37f),a.rear);
            bob.y+=0.10f*(a.tail[8].y-a.tail[0].y);
            f=length(p-bob)-(c==Lop?6.76f:5.55f);
        }else{
            float3 from=tailNode(0,a);
            float ra=brushRadius(0,c);
            for(int i=1;i<=8;i++){
                float3 to=tailNode(i,a);
                float rb=brushRadius(i,c);
                f=soft(f,tube(p,from,to,ra,rb),c==Polar ? 1.61f : 0.48f);
                from=to; ra=rb;
            }
            if(c==Bichon){
                float3 cloud=p-from;
                cloud.y=abs(cloud.y);
                f=soft(f,length(cloud-float3(0,5.f,0.f))-4.68f,2.75f);
            }
        }
        joinShape(d,f,10.f,1.7f);
    }
    float3 q=headSpace(p,a);
    if(length(q)>37.86f && d.x<4.f)return d;
    float3 w=q;w.y=abs(w.y);
    float3 dome=float3(18.47f,22.28f,17.25f);
    float3 jaw=float3(16.74f,24.65f,11.9f);
    if(c==Bamboo){dome=float3(18.69f,24.06f,19.71f);jaw=float3(16.29f,24.69f,12.68f);}
    if(c==Bichon){dome=float3(18.87f,23.28f,18.77f);jaw=float3(16.21f,23.87f,12.04f);}
    if(c==Rust){dome=float3(18.35f,21.83f,16.91f);jaw=float3(16.69f,25.06f,11.7f);}
    if(c==Lop){dome=float3(18.34f,20.76f,18.11f);jaw=float3(16.51f,22.77f,12.08f);}
    if(c==Polar){dome=float3(17.9f,19.49f,15.91f);jaw=float3(16.17f,21.37f,10.96f);}
    float skull=egg(q-float3(-0.54f,0,1.31f),dome);
    float cheeks=egg(q-float3(1.92f,0,-4.46f),jaw);
    skull=soft(skull,cheeks,5.36f);
    if(c==Bichon){
        // A scalloped crown and two tiers of curls along the cheek.
        float tuft=length(q-float3(5.35f,0,15.64f))-7.68f;
        tuft=soft(tuft,length(w-float3(6.86f,11.17f,13.73f))-8.22f,2.05f);
        tuft=soft(tuft,length(w-float3(8.11f,17.43f,7.94f))-7.91f,2.f);
        tuft=soft(tuft,length(w-float3(7.39f,17.98f,-5.94f))-7.63f,2.33f);
        tuft=soft(tuft,length(w-float3(8.14f,10.22f,-10.15f))-7.51f,1.8f);
        skull=soft(skull,tuft,2.8f);
    }
    if(c==Polar || c==Rust){
        float3 lock=w-float3(2.9f,20.15f,-4.72f);
        lock.yz=rot(lock.yz,-0.38f);
        float3 upper=lock-float3(-0.38f,-2.13f,0.61f);
        float3 lower=lock-float3(-1.02f,-2.55f,-4.09f);
        upper.x+=0.17f*upper.y;
        lower.x+=0.23f*lower.y;
        upper.xz*=1.f+0.46f*smoothstep(-4.f,7.f,upper.y);
        lower.xz*=1.f+0.39f*smoothstep(-4.f,7.f,lower.y);
        float t=egg(upper,float3(7.67f,9.71f,4.19f));
        float t2=egg(lower,float3(6.83f,7.58f,3.38f));
        skull=soft(skull,soft(t,t2,1.59f)*0.88f,3.71f);
    }
    float2 patch=eyePlane(w,c)/eyeSize(c);
    skull-=0.34f*saturate(1-dot(patch,patch))*smoothstep(8.f,12.f,w.x)*(1-a.shut);
    joinShape(d,skull,1,5.15f);
    float3 ear=earLocal(q,a);
    if(c==Bichon){
        float curl=egg(ear,float3(9.92f,6.68f,11.51f));
        curl=soft(curl,length(ear-float3(1.89f,0.42f,-5.26f))-7.25f,2.93f);
        curl=soft(curl,length(ear-float3(-4.13f,0.59f,0.65f))-6.73f,3.31f);
        joinShape(d,curl,3,1.59f);
    }else if(c==Lop){
        float root=tube(ear,float3(-1.96f,-1.02f,-1.13f),float3(0.96f,6.25f,-2.1f),5.81f,5.34f);
        float3 flap=ear-float3(2.37f,7.65f,-14.82f);
        flap.x-=0.14f*flap.z;
        flap.y+=0.014f*flap.z*flap.z;
        float tip=egg(flap,float3(7.5f,5.77f,15.91f));
        joinShape(d,soft(root,tip,3.9f)*0.89f,3,0.92f);
    }else if(c==Bamboo || c==Rust) {
        float flap=egg(ear,c==Rust ? float3(5.89f,8.56f,10.23f):float3(6.47f,8.37f,8.81f));
        if(c==Rust)flap=-soft(-flap,egg(ear-float3(6.89f,0.07f,1.91f),float3(3.2f,6.22f,7.69f)),1.21f);
        joinShape(d,flap,3,1.36f);
    }else{
        float radius=clamp(8.85f-0.524f*ear.z,2.48f,11.2f);
        if(c==Polar)radius=clamp(8.91f-0.607f*ear.z,1.47f,10.11f);
        float edge=length(ear.xy*float2(1.44f,1.f))-radius;
        float top=ear.z-10.4f;
        float tri=max(-8.f-ear.z,-soft(-edge,-top,c==Polar?3.71f:5.01f));
        float cup=egg(ear-float3(6.1f,0,3.51f),float3(2.36f,5.78f,6.32f));
        tri=-soft(-tri,cup,1.55f);
        joinShape(d,tri*0.71f,4,2.76f);
    }
    float snout=c==Polar?1.88f:c==Bichon?1.47f:c==Rust?1.23f:c==Bamboo?0.81f:0.f;
    float muzzle=egg(w-float3(14.57f+0.58f*snout,2.51f,-5.97f),float3(4.73f+0.69f*snout,6.7f-0.38f*snout,4.85f+0.21f*snout));
    joinShape(d,muzzle,1,2.64f);
    float3 noseP=q-float3(19.29f+1.13f*snout,0,-3.47f);
    noseP.y*=clamp(1-0.145f*noseP.z,0.65f,1.44f);
    float button=c==Bichon?1.f:c==Bamboo?0.63f:c==Rust?0.74f:c==Polar?0.42f:c==Lop?-0.41f:0.f;
    shape(d,egg(noseP,float3(1.17f+button*0.79f,2.06f+button*1.25f,1.31f+button*0.95f)),5);
    if(a.smile>0.05f)shape(d,egg(q-float3(20.32f+a.dog*0.74f,0.22f,-7.67f),float3(1.82f,2.31f,3.88f*a.smile)),8);
    return d;
}
float grain(float3 p) {
    p=fract(p*float3(0.1031f,0.1030f,0.0973f));p+=dot(p,p.yzx+33.33f);
    return fract((p.x+p.y)*p.z);
}
float3 shadePet(float3 p, float3 n, float id, float3 view, float3 key, float3 fill,
                thread const Pet &a, float variant) {
    float3 q=headSpace(p,a);
    float3 w=q; w.y=abs(w.y);
    int c=a.kind;
    bool dog=c==Bichon;
    float3 ivory=float3(1.f,0.966f,0.89f);
    float3 cloud=float3(0.955f,0.949f,0.938f);
    float3 ice=float3(0.691f,0.804f,0.95f);
    float3 rust=float3(0.872f,0.341f,0.129f);
    float3 apricot=float3(0.99f,0.591f,0.221f);
    float3 charcoal=float3(0.187f,0.168f,0.224f);
    float3 cocoa=float3(0.275f,0.153f,0.159f);
    float3 furPink=float3(1.f,0.771f,0.761f);
    float3 inkBlue=float3(0.153f,0.21f,0.348f);
    float3 coat=c==Rust?rust:c==Polar?ice:c==Lop?float3(1.f,0.857f,0.867f):c==Calico?ivory:cloud;
    float3 paint=coat;
    if(id==0) {
        float3 axis=(a.rump+a.chest)*0.5f;
        float3 tum=banked(p-axis,-(a.rear+a.chestTurn)*0.5f);
        float spine=tum.x*25.3f/max(a.chest.x-a.rump.x,10.f);
        float3 local=float3(spine,tum.yz);
        if(c==Calico) {
            float dark=length((local-float3(-12.72f,-4.41f,11.92f))/float3(13.13f,13.48f,13.58f));
            float marmalade=length((local-float3(-5.19f,10.91f,9.65f))/float3(10.11f,11.88f,10.85f));
            float saddle=length((local-float3(9.03f,-8.47f,9.16f))/float3(7.79f,10.05f,10.21f));
            paint=mix(paint,apricot,1-smoothstep(0.961f,1.041f,min(marmalade,saddle)));
            paint=mix(paint,charcoal,1-smoothstep(0.959f,1.045f,dark));
        }else if(c==Rust) {
            float bib=tum.z+0.0156f*spine*spine-1.08f;
            paint=mix(cocoa,rust,smoothstep(-1.47f,0.92f,bib));
        }else if(c==Bamboo) {
            float band=abs(spine-12.38f+0.13f*tum.z)-8.86f;
            float hip=length((tum.xz-float2(-15.31f,-13.f))/float2(10.2f,6.7f));
            float saddle=max(1-smoothstep(-0.6f,0.74f,band),1-smoothstep(0.83f,1.14f,hip));
            paint=mix(cloud,charcoal,saddle);
        }else if(c==Polar) {
            float bib=min(tum.z+10.22f,16.07f-spine);
            paint=mix(cloud,ice,smoothstep(-3.27f,3.87f,bib));
        }else if(c==Lop) {
            paint=mix(cloud,coat,smoothstep(-0.97f,6.42f,tum.z));
        }else{
            paint=mix(ivory,cloud,smoothstep(-13.f,6.f,tum.z));
        }
    }
    if(id==10) {
        if(c==Rust) {
            // Accumulate length along the nearest tail segment so the ginger
            // rings follow the bend, including when the tail curls in front.
            float nearest=1e4f,coord=0.f;
            float3 from=tailNode(0,a);
            for(int i=1;i<=8;i++) {
                float3 to=tailNode(i,a);
                float3 v=to-from;
                float u=saturate(dot(p-from,v)/max(0.0001f,dot(v,v)));
                float r=length(p-from-u*v);
                if(r<nearest){nearest=r;coord=float(i-1)+u;}
                from=to;
            }
            float t=cos(coord*2.95f-1.26f);
            float cap=length(p-tailNode(8,a));
            float band=smoothstep(-0.36f,0.36f,t);
            paint=mix(float3(0.609f,0.211f,0.103f),float3(1.f,0.614f,0.273f),band);
            paint=mix(float3(0.555f,0.205f,0.139f),paint,smoothstep(8.13f,9.14f,cap));
        }else if(c==Calico) {
            float tip=distance(p,a.tail[8]);
            paint=mix(charcoal,apricot,smoothstep(13.7f,15.f,tip));
            paint=mix(ivory,paint,smoothstep(7.16f,8.37f,tip));
        }else if(c==Polar) {
            float tip=distance(p,tailNode(8,a));
            paint=mix(cloud,ice,smoothstep(9.5f,11.27f,tip));
        }else paint=cloud;
    }
    if(id>=11.f) {
        Limb leg=a.foot[int(id)-11];
        float3 toe=banked(p-leg.toe,-leg.bank);
        float sock=length(toe/float3(1.21f,1.01f,1.f));
        if(c==Rust || (c==Bamboo && id>=13.f)) {
            // Match the upper leg with the saddle at the hip. The two
            // materials share a boundary even when the knee is lifted.
            float3 halfWay=(a.rump+a.chest)*0.5f;
            float3 hip=banked(p-halfWay,-(a.rear+a.chestTurn)*0.5f);
            float x=hip.x*25.3f/max(a.chest.x-a.rump.x,10.f);
            float above=hip.z+0.0156f*x*x-1.08f;
            float rearSock=length((hip.xz-float2(-15.31f,-13.f))/float2(10.2f,6.7f));
            float coatAtHip=c==Rust ? smoothstep(-1.47f,0.92f,above) : smoothstep(0.83f,1.14f,rearSock);
            paint=mix(c==Rust?cocoa:charcoal,coat,coatAtHip*smoothstep(7.81f,12.04f,sock));
        }
        if(c==Bamboo && id<13.f)paint=charcoal;
        if(c==Polar)paint=mix(inkBlue,ice,smoothstep(7.1f,9.19f,sock));
        if(c==Lop)paint=cloud;
        if(c==Calico && id==14.f)paint=mix(cloud,apricot,smoothstep(6.61f,7.9f,sock)*(1-smoothstep(10.61f,13.78f,sock)));
        float groove=abs(abs(toe.y)-1.51f-0.16f*toe.z);
        float toes=(1-smoothstep(0.04f,0.31f,groove))*smoothstep(3.54f,5.4f,toe.x);
        paint*=1.f-0.095f*toes;
    }
    if(id==1) {
        float front=smoothstep(2.4f,7.34f,w.x);
        float z=w.z;
        float2 e=eyePlane(w,c);
        if(c==Calico){
            float side=q.y>0.f?1.f:-1.f;
            float orange=length((q-float3(3.05f,14.74f,11.54f))/float3(18.97f,14.11f,17.46f));
            float brown=length((q-float3(-0.59f,-17.01f,8.85f))/float3(20.7f,14.84f,15.71f));
            float cut=smoothstep(-0.55f,0.68f,w.y-6.37f+0.31f*z+0.1f*side);
            paint=mix(ivory,apricot,(1-smoothstep(0.967f,1.034f,orange))*cut);
            paint=mix(paint,charcoal,(1-smoothstep(0.964f,1.04f,brown))*cut);
            float dot1=length((q-float3(-12.04f,8.62f,-1.16f))/float3(8.04f,8.23f,7.93f));
            paint=mix(paint,charcoal,1-smoothstep(0.93f,1.072f,dot1));
        }else if(c==Bichon){
            paint=mix(ivory,cloud,smoothstep(-14.f,5.f,z));
        }else if(c==Lop) {
            float heart=length((w.yz-float2(5.39f,-8.4f))/float2(13.93f,7.83f));
            paint=mix(paint,cloud,(1-smoothstep(0.88f,1.15f,heart))*front);
        }else if(c==Rust) {
            float cheek=length(rot(w.yz-float2(19.17f,-3.83f),-0.59f)/float2(11.86f,5.28f));
            float stripe=length(rot(w.yz-float2(18.5f,3.72f),-1.04f)/float2(8.91f,2.61f));
            float mask=length(rot(e,0.62f)/float2(9.95f,5.66f));
            paint=mix(rust,float3(0.589f,0.159f,0.07f),front*(1-smoothstep(0.61f,1.3f,mask)));
            float brows=length(rot(w.yz-float2(10.91f,7.67f),0.38f)/float2(3.6f,2.22f));
            float muzzle=length((w.yz-float2(1.9f,-7.66f))/float2(9.17f,7.72f));
            float cream=min(soft(stripe,cheek,0.29f),min(brows,muzzle));
            paint=mix(paint,ivory,(1-smoothstep(0.897f,1.09f,cream))*smoothstep(-4.01f,5.f,w.x));
        } else if(c==Bamboo) {
            float mask=length(rot(e+float2(-0.54f,0.51f),0.86f)/float2(8.85f,6.87f));
            paint=mix(cloud,charcoal,(1-smoothstep(0.929f,1.045f,mask))*front);
        } else if(c==Polar) {
            float curve=-1.05f-0.31f*w.y+0.025f*w.y*w.y;
            float cheek=1-smoothstep(-0.76f,0.86f,z-curve+1.46f);
            paint=mix(paint,cloud,cheek*smoothstep(-8.82f,7.11f,w.x));
            float mark=length((w.yz-float2(0,9.01f))/float2(2.11f,5.12f));
            paint=mix(paint,cloud,front*(1-smoothstep(0.81f,1.19f,mark)));
        }
        float blush=length((w.yz-float2(14.58f,-5.43f+0.46f*a.dog))/float2(4.06f,1.92f));
        if(c==Bamboo)blush=length((w.yz-float2(15.84f,-8.04f))/float2(3.65f,1.67f));
        paint=mix(paint,float3(1,0.492f,0.461f),0.54f*(1-smoothstep(0.32f,1.31f,blush))*front);
        // Preserve the rig's blink and gaze. The upper rim is shaded by the
        // lid while the lower iris catches light, like tinted glass.

        if(w.x>7.4f && abs(e.x)<6.8f && abs(e.y)<7.1f) {
            float closed=smoothstep(0.15f,0.94f,a.shut);
            float2 size=eyeSize(c);
            float2 eyeUV=float2(e.x,(e.y+0.48f*closed)/max(0.055f,1-closed));
            float2 uv=eyeUV/size;
            float edge=length(uv);
            float socket=1-smoothstep(0.85f,1.32f,edge);
            paint=mix(paint,paint*float3(0.641f,0.516f,0.547f),socket*0.58f);
            if(edge<1.115f && closed<0.94f) {
                float2 gaze=float2(0.22f+0.69f*a.look,-0.12f+0.32f*a.h-0.16f*sin(1.68f*a.t));
                float2 pupil=(eyeUV+gaze)/size;
                float r=length(pupil);
                float3 ink=dog ? float3(0.152f,0.071f,0.076f):float3(0.09f,0.053f,0.115f);
                float3 gold=float3(0.93f,0.516f,0.241f);
                if(c==Calico)gold=float3(0.517f,0.826f,0.625f);
                if(c==Lop)gold=float3(0.887f,0.526f,0.511f);
                if(c==Polar)gold=float3(0.304f,0.712f,0.971f);
                if(c==Bamboo)gold=float3(0.805f,0.641f,0.442f);
                float glow=smoothstep(-0.51f,0.88f,-pupil.y);
                float3 iris=mix(ink,gold,0.19f+0.81f*glow);
                float3 eye=ink+float3(0.193f,0.093f,0.063f)*smoothstep(0.04f,0.87f,r)*glow;
                eye=mix(eye,iris,smoothstep(0.618f,0.802f,r));
                eye=mix(eye,ink,smoothstep(0.89f,1.f,edge));
                eye+=float3(0.18f,0.153f,0.196f)*smoothstep(0.19f,0.75f,pupil.y)*(1-smoothstep(0.56f,0.99f,r));
                // A paired reflection on the same side of both corneas.
                float2 glint=uv*float2(q.y>0.f ? 1.f:-1.f,1.f);
                float spark=length(glint-float2(0.255f,0.337f));
                eye=mix(eye,float3(1.f,0.992f,0.936f),1-smoothstep(0.179f,0.272f,spark));
                float second=length(glint+float2(0.338f,0.258f));
                eye=mix(eye,float3(1.f,0.966f,0.895f),0.96f*(1-smoothstep(0.057f,0.136f,second)));
                return mix(saturate(eye),paint,smoothstep(0.954f,1.105f,edge));
            }
            float lid=abs(e.y+0.93f-0.068f*e.x*e.x);
            float mask=(1-smoothstep(0.45f,0.99f,lid))*(1-smoothstep(3.31f,4.53f,abs(e.x)))*smoothstep(0.67f,0.98f,closed);
            paint=mix(paint,c==Bamboo?ivory:float3(0.208f,0.107f,0.143f),mask);
        }
    }
    if(id==3){
        float3 ear=earLocal(q,a);
        if(c==Bichon) paint=mix(float3(0.839f,0.666f,0.559f),ivory,smoothstep(-11.f,10.f,ear.z));
        if(c==Bamboo) paint=charcoal;
        if(c==Rust){
            float inside=length((ear.yz-float2(0.f,1.28f))/float2(6.19f,7.33f));
            paint=mix(ivory,cocoa,(1-smoothstep(0.87f,1.11f,inside))*smoothstep(1.15f,2.61f,ear.x));
        }
        if(c==Lop){
            float3 flap=ear-float3(2.37f,7.65f,-14.82f);
            flap.y+=0.014f*flap.z*flap.z;
            float center=length((flap.yz-float2(1.03f,-0.39f))/float2(3.51f,11.85f));
            paint=mix(coat,furPink,0.49f);
            float inset=smoothstep(2.79f,4.31f,flap.x)*(1-smoothstep(0.87f,1.09f,center));
            paint=mix(paint,float3(0.974f,0.581f,0.644f),inset);
        }
    }
    if(id==4) {
        float3 ear=earLocal(q,a);
        float inset=abs(ear.y)+0.37f*ear.z;
        float inner=(1-smoothstep(5.f,5.77f,inset))*smoothstep(-0.48f,1.22f,ear.z-0.071f*ear.y*ear.y)
                    *smoothstep(1.45f,2.39f,ear.x)*(1-smoothstep(8.37f,9.59f,ear.z+0.23f*ear.y*ear.y));
        float3 rose=mix(float3(0.973f,0.471f,0.529f),float3(1,0.734f,0.691f),smoothstep(0.f,9.f,ear.z));
        if(c==Calico)paint=q.y>0.f?apricot:charcoal;
        if(c==Polar)paint=mix(ice,inkBlue,smoothstep(3.32f,5.75f,ear.z));
        paint=mix(paint,c==Polar?mix(ice,cloud,0.78f):rose,inner);
    }
    if(id==5)paint=(c==Lop||c==Calico)?float3(0.934f,0.389f,0.477f):c==Polar?inkBlue:c==Rust?cocoa:float3(0.175f,0.131f,0.163f);
    if(id==9)paint=float3(0.995f,0.545f,0.554f);
    if(id==8)paint=float3(1,0.415f,0.466f);
    float3 lightH=normalize(key+view);
    float facing=saturate(dot(n,view));

    float ao=1.f;
    ao-=0.19f*saturate(1-field(p+2.0f*n,a).x/2.0f);
    ao-=0.18f*saturate(1-field(p+6.2f*n,a).x/6.2f);
    ao-=0.12f*saturate(1-field(p+11.f*n,a).x/11.f);
    float occ=field(p+key*7.0f+n*0.6f,a).x;
    float direct=smoothstep(-0.8f,3.7f,occ);
    float diff=0.5f+0.5f*dot(n,key);
    float sky=0.5f+0.5f*n.z;
    float3 lighting=float3(0.679f,0.639f,0.693f)+0.154f*sky+
         float3(0.347f,0.342f,0.314f)*diff*(0.55f+0.45f*direct);
    float3 reflected=float3(0.081f,0.089f,0.129f)*pow(saturate(dot(n,fill)),2.0f);
    float velvet=pow(1.f-facing,2.48f)*0.215f;
    float3 fuzz=float3(1,0.923f,0.868f)*velvet*(0.2f+0.8f*sky);
    // Matte microfibre, fixed to the fur. Eye catchlights and nose stay glossy.
    float3 fur=(id==1 || id==4 || id==3) ? q : p;
    float f=grain(floor(fur*float3(3.4f,3.6f,2.28f)));
    float edgeGloss=pow(saturate(dot(n,key)*0.78f+0.32f),4.f);
    fuzz+=float3(0.063f,0.048f,0.035f)*edgeGloss*(1-facing);
    float spec=pow(saturate(dot(n,lightH)),id==5?26.f:8.f)*(id==5?0.27f:0.021f);
    float3 lit=(paint*lighting+reflected+spec+fuzz)*ao;
    if(id==1 && c==Calico && w.x>4.f) {
        // Short flecks remain legible on a tiny desktop without crossing the eye.
        float2 whisker=float2(w.y-16.74f,w.z+7.41f);
        float marks=min(length(rot(whisker-float2(0.f,1.47f),-0.26f)/float2(2.25f,0.46f)),
                        length(rot(whisker+float2(0.11f,0.63f),0.1f)/float2(1.97f,0.46f)));
        lit=mix(lit,length(paint)<0.75f?ivory:float3(0.524f,0.313f,0.247f),0.78f*(1-smoothstep(0.55f,1.2f,marks)));
    }
    lit*=1+0.039f*(f-0.5f);
    // Quiet highlights on light fur, leaving soft folds in the curls.
    if(c==Bichon || c==Bamboo || c==Lop || c==Polar) {
        float3 lift=max(lit-0.82f,0.f);
        lit-=(c==Bichon?0.68f:0.54f)*lift*lift/(0.17f+lift);
    }
    if(id==5 || id==8)lit+=float3(0.083f,0.053f,0.047f)*pow(saturate(dot(n,lightH)),5.f);
    if(id==5) {
        float2 gleam=(q.yz-float2(0.74f+0.26f*a.dog,-2.96f+0.47f*a.dog))/float2(0.69f+0.26f*a.dog,0.32f+0.14f*a.dog);
        lit=mix(lit,ivory,0.43f*(1-smoothstep(0.18f,1.06f,length(gleam))));
    }
    if(id==1 && w.x>15.f && w.z>-9.9f && w.z<0.f && w.y<6) {
        float mu=abs(w.z+6.52f+a.dog*0.79f-0.217f*(w.y-1.98f)*(w.y-1.98f));
        float lip=(1-smoothstep(0.29f,0.73f,mu))*(1-smoothstep(3.76f,4.68f,w.y));
        float bridge=(1-smoothstep(0.26f,0.66f,w.y))*smoothstep(-6.17f-a.dog*0.79f,-5.62f-a.dog*0.79f,w.z)*(1-smoothstep(-3.8f,-3.4f,w.z));
        lit=mix(lit,float3(0.284f,0.146f,0.166f),max(bridge,lip));
    }
    return saturate(lit);
}
float segmentDistance(float2 q,float2 a,float2 b) {
    float2 v=b-a;
    return length(q-a-v*saturate(dot(q-a,v)/dot(v,v)));
}
// A pair of small, rounded Zs. The bright rim keeps the marks legible
// above both pale windows and dark desktops without a background panel.
float4 drawDream(float4 base, float2 uv, thread const Pet &a, float pixel) {
    float fade=smoothstep(0.73f,1.f,a.sleep);
    for(int i=0;i<2;i++){
        float stamp=a.sleepTime/3.42f-0.45f*i;
        if(stamp<0.f)continue;
        float f=fract(stamp);
        float alpha=fade*smoothstep(0.f,0.21f,f)*(1.f-smoothstep(0.63f,0.97f,f));
        float2 position=float2(a.faceDir*(-9.7f-13.7f*f+0.95f*sin(f*6.28f)),43.4f+18.6f*f);
        float2 q=rot(uv-position,a.faceDir*(0.17f-0.28f*f));
        float h=2.0f+1.33f*f;
        float d=min(segmentDistance(q,float2(-h,h),float2(h,h)),
                    min(segmentDistance(q,float2(h,h),float2(-h,-h)),
                        segmentDistance(q,float2(-h,-h),float2(h,-h))));
        float edge=max(0.22f,pixel*0.58f);
        float inside=1.f-smoothstep(0.86f-edge,0.86f+edge,d);
        float outline=1.f-smoothstep(1.71f-edge,1.71f+edge,d);
        float3 ink=mix(float3(1.f,0.986f,0.964f),float3(0.35f,0.32f,0.55f),inside);
        base=mix(base,float4(ink,1.f),alpha*outline);
    }
    return base;
}
kernel void petMain(texture2d<float, access::write> tex [[texture(0)]],
                    constant Input& ctl [[buffer(0)]],
                    constant float4& steering [[buffer(1)]],
                    constant float4& detail [[buffer(2)]],
                    constant float4& pounce [[buffer(3)]],
                    uint2 gid [[thread_position_in_grid]]) {
    if(gid.x>=tex.get_width()||gid.y>=tex.get_height())return;
    Pet a=rig(ctl,steering,detail,pounce);
    a.kind=int(ctl.style.y);
    float turn=ctl.motion.x;
    // Curl towards the nearer flank. Hold the sleep side through wake.
    float sleepYaw = a.faceDir>0.f ? 0.23f : 2.91159265f;
    float angle=turn+atan2(sin(sleepYaw-turn),cos(sleepYaw-turn))*ctl.action.w;
    float flank=a.faceDir>0.f ? 0.89f:2.25159265f;
    float delta=flank-ctl.style.z;
    float yawWeight=smoothstep(0.f,0.28f,min(a.phase,1.f-a.phase));
    angle+=clamp(atan2(sin(delta),cos(delta)),-0.91f,0.91f)*yawWeight*0.81f;
    // A slight three-quarter turn separates the two wrists at desktop scale.
    float pounceView=pounce.y*smoothstep(0.025f,0.19f,pounce.x)*(1-smoothstep(0.50f,0.955f,pounce.x));
    angle+=0.294f*cos(angle)*pounceView*(1-smoothstep(0.f,0.38f,abs(sin(angle))));
    float el=0.294f+0.131f*a.sleep+0.19f*a.play;
    float3 side=float3(cos(angle),-sin(angle),0);
    float3 depth=float3(sin(angle),cos(angle),0);
    float3 view=depth*cos(el)+float3(0,0,sin(el));
    float3 up=cross(side,view);
    float2 keyXY=float2(-0.56f,0.81f);
    float2 fillXY=float2(0.87f,0.45f);
    float3 key=normalize(side*keyXY.x+up*keyXY.y+view*0.49f);
    float3 fill=normalize(side*fillXY.x+up*fillXY.y-view*0.45f);
    float pixel=100.f/float(tex.get_width());
    float2 xy=(float2(gid)+0.5f)*pixel-detail.xy;
    float2 uv=float2(xy.x-50.f,72.f-xy.y);
    float2 ground=uv;
    float3 origin=side*uv.x+up*uv.y;
    float t=72.f;
    float2 hit;
    float3 p;
    float nearest=100.f;
    const float eps=0.095f;
    bool found=false;
    for(int i=0;i<86;i++) {
        p=origin+view*t;
        hit=field(p,a);
        nearest=min(nearest,hit.x);
        if(hit.x<eps){found=true;break;}
        t-=max(0.245f,hit.x*0.77f);
        if(t < -58.f)break;
    }
    if(found) {
        float3 n=0;
        for(int j=0;j<4;j++) {
            float3 v=float3((j==0||j==2)?1:-1,(j<2)?-1:1,(j==0||j==3)?-1:1);
            n+=v*field(p+v*0.105f,a).x;
        }
        n=normalize(n+float3(0,0,0.00001f));
        float3 col=shadePet(p,n,hit.y,view,key,fill,a,ctl.style.y);
        tex.write(float4(col,1),gid);
    } else {
        float2 sh=ground/float2(22+7*abs(cos(angle)),6+5*abs(sin(angle))+4.f*a.sleep);
        float opacity=0.21f*exp(-dot(sh,sh)*1.88f)*(1.f+0.38f*a.play);
        if(a.play>0) {
            float3 basePoint=float3(a.head.xy,0);
            float2 delta=(ground-float2(dot(side,basePoint),dot(up,basePoint)))/float2(15.3f,6.1f);
            opacity+=0.19f*a.play*exp(-1.78f*dot(delta,delta));
        }
        for(int i=0;i<4;i++){
            float3 toe=a.foot[i].toe;
            float2 dr=(ground-float2(dot(side,toe),dot(up,float3(toe.xy,0))))/float2(6,2.6f);
            opacity+=0.195f*exp(-1.72f*dot(dr,dr))*saturate(1-(toe.z-4.f)/6.f)*(1-a.sleep*(i<2 ? 0.20f:1.f));
        }
        float outline=(1.f-smoothstep(0.83f,1.35f+0.35f*pixel,nearest))*0.91f;
        float4 base=float4(0.205f,0.109f,0.136f,1.f)*min(0.43f,opacity);
        float4 result=mix(base,float4(1.f,0.985f,0.965f,1.f),outline);
        if(pounce.x>=0.32f && pounce.x<0.57f && pounce.y>0.f) {
            // The short ink marks originate at the landing toe, in screen
            // space. Draw only outside the silhouette, with a pale keyline.
            float k=(pounce.x-0.32f)*4.f;
            float opacityP=pounce.y*(1-smoothstep(0.34f,1.f,k));
            float2 at=float2(dot(side,a.foot[0].toe),dot(up,a.foot[0].toe));
            float2 other=float2(dot(side,a.foot[1].toe),dot(up,a.foot[1].toe));
            float2 tip=abs(at.x)>abs(other.x)?at:other;
            float2 q=float2((uv.x-tip.x)*sign(cos(angle)),uv.y-tip.y);
            float m=100.f;
            for(int j=-1;j<=1;j++) {
                float2 rel=rot(q,-0.87f*float(j));
                float start=5.98f+1.5f*k;
                float2 d=float2(rel.x-clamp(rel.x,start,start+2.55f-1.7f*k),rel.y);
                m=min(m,length(d));
            }
            float w=max(0.19f,pixel*0.58f);
            float3 tint=mix(float3(0.23f,0.14f,0.14f),float3(1,0.975f,0.88f),smoothstep(0.66f-w,0.66f+w,m));
            float coverage=opacityP*(1-smoothstep(1.18f-w,1.18f+w,m));
            result=mix(result,float4(tint,1),coverage);
        }
        if(a.sleep>0.73f && uv.y>37.f)result=drawDream(result,uv,a,pixel);
        tex.write(result,gid);
    }
}

#pragma once
struct Pose;
// Called on the owning (UI) thread. Optional; otherwise the first draw
// initializes synchronously. While the shaders warm up, use the atlas.
void gpuWarmup();
// Call all 3D entry points on that same thread. Output is a tightly packed
// square premultiplied BGRA DIB, top row first. False requests the fallback.
bool gpuRender(const Pose& pose, int look, int side, unsigned char* bgra);
void gpuShutdown();

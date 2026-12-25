#pragma once
#include "common.h"
#include <memory>

// Same logic as the Mac companion. All inputs are in physical screen pixels,
// +Y down, with monotonic time in seconds. Use the same clock for all events.
struct MotionFrame {
    Pose pose{};
    double x = 0, y = 0;  // exact physical centre, including subpixel position
    double alpha = 0;     // 0 hides the window, 1 is opaque
    int fps = 120;        // cap at actual display refresh rate
    int sound = 0;        // consumed here, once: 0 none, 1 paw, 2 right click
    int left = 0, top = 0; // draw at these coordinates to match pose.offsetX/Y
};

class Motion {
public:
    Motion();
    ~Motion();
    Motion(const Motion&) = delete;
    Motion& operator=(const Motion&) = delete;
    // Reset on resume or display reconfiguration. No ticks required while paused.
    void reset(double now, double x, double y, double size, double scale = 1.0);
    // Button 0 left, 1 right, 2 middle. clicks is the system click count (1,2...).
    void down(double now, double x, double y, int button, int clicks = 1);
    void up(double now, double x, double y, int button, int clicks = 0);
    void key(double now, double x, double y);  // keyboard activity only
    void wheel(double now, double delta);     // raw signed units, 120 per notch
    void pounce(double now, double x, double y);
    void roll(double now);
    void nap(double now);
    // buttons: bit 0 left, 1 right, 2 middle. right/bottom are exclusive.
    // size is the actual integer window side; scale is monitor DPI / 96.
    // icon is the estimated dragged file width, zero for other kinds of drags.
    MotionFrame tick(double now, double x, double y, int buttons,
                     double left, double top, double right, double bottom,
                     double size, double scale = 1.0, double icon = 0);
private:
    struct Impl;
    std::unique_ptr<Impl> p;
};

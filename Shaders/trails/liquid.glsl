// Liquid's flow: a kept velocity picture (RG, screen heights per 1/60 s, half the memory's size).
// Joined after common.glsl and edge.glsl (so fetch() follows the trails' edge). Uniforms, set by
// engine_trails.cpp stageSideFor: the stage pass's uKnob (-2..2, 0 plain), uStrength (the amount
// eased), uFrames (1/60 s units this pass stands for), uTime (seconds, wraps every 1024), uCentre
// (the loop's centre, screen heights), uPixel (one pixel at 1080p in screen heights), uTexel (one
// texel of the picture being drawn), uMemTexel (one texel of the memory), uStart (1 on the first pass
// after the picture was made or the loop cleared: write the seed state, ignore uSide).
//
// The memory is paint on a slow-stirred liquid, and this is the liquid. Each pass, at every point:
//   1. The flow carries itself: the new flow is read a little upstream along the old one (Stam
//      1999, "Stable Fluids": back-advection, which cannot blow up and blurs a little, which here
//      stands for viscosity). A few percent of it is lost each 1/60 s (damping).
//   2. Eddies are kept alive against the damping by vorticity confinement (Fedkiw, Stam and
//      Jensen 2001, "Visual Simulation of Smoke"): the rotation of the flow here (its curl, from
//      four taps a step apart) and the slope of the rotation's size (the same curl estimate a step
//      each way, so five curl estimates, twenty reads) give a push along the slope turned a
//      quarter, toward the eddy's centre, of size eps times the step times the rotation. The push
//      eases off as the flow nears a churning speed (6 pixels per 1/60 s, times the amount and the
//      stir), so eddies settle at a steady churn that scales with the knobs and never run away to
//      the cap. The step is 10 pixels at 1080p (at least one texel), so the same look comes out at
//      any picture size.
//   3. The stirrer: a whirlpool (solid turning inside its core, falling off as 1/r beyond, the
//      Lamb-Oseen vortex; 3 pixels per 1/60 s at its rim plain, the core one and a half eddy
//      sizes across) whose centre goes slowly round the loop centre, as a spoon goes round a pot
//      (a quarter turn a second, 256 orbits in the clock's 1024 s loop, so the wrap is seamless).
//      Inside its core it drags the liquid to its own speed within a few passes; everywhere else
//      it pulls very weakly, so the whole pot turns slowly as a stirred pot does.
//   4. The memory's bright edges drag the liquid along their contours (the brightness slope
//      turned a quarter, so bright shapes spin the liquid they sit in), which makes the picture
//      feed the flow: a shape stirs, the flow stretches it into filaments, the filaments stir.
//   5. A speed cap (8 pixels at 1080p per 1/60 s) and finiteOr keep it tame whatever is planted.
// Knob A "stir" scales the stirrer's and the edges' speed (a quarter to four times); knob B "eddy
// size" the stirrer's core and orbit (a tenth of the screen height plain). The first pass seeds
// the pair with the stirrer's field, so the liquid is turning the moment the stage comes on.
// Reads: one upstream, five curl estimates of four taps (20), four of the memory: 25 at half
// size. Liquid is the costliest stage (this half-size pass plus the stage pass).
//
// Knobs D and E (15 Nov 2026, docs/design/stage-rework/liquid.md), each off its middle only:
// D "thickness": up, thick like honey: more of the flow is lost each pass (up to 8 times), the eddies
// are fed less (a quarter at the far end) and grow wider, and the flow is smoothed toward its neighbours (four more reads), so
// it moves slow and broad and eddies die fast. Down, thin: less is lost (to an eighth), eddies are
// fed more (up to 4 times) and come smaller, so they live long and the pot churns finely. Speed stays under the cap.
// E "stirred by motion": compares the new picture (uNew) with the memory here (four more reads):
// where they differ, something moved. Up, the liquid there is dragged along the way the shape moved
// (the difference over the brightness slope, the motion across an edge), like a hand in water. Down,
// the memory's edges stop stirring it (only the stirrer moves it) and moving parts calm the liquid.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uMemory;   // the carried memory, full size (colour)
uniform sampler2D uSide;     // this picture's previous version
uniform sampler2D uNew;      // the loop's new picture, full size (knob E only; the memory when there is none)
uniform float uStrength;
uniform vec2 uKnob;
uniform float uFrames;
uniform float uTime;
uniform vec2 uCentre;
uniform float uPixel;
uniform vec2 uTexel;
uniform vec2 uMemTexel;
uniform int uStart;

float grow(float k, float range) { return exp2(k * range); }

const float kDamping = 0.03;     // share of the flow lost per 1/60 s
const float kConfine = 1.5;      // vorticity confinement strength (eps), per 1/60 s
const float kConfinePixels = 10.0;  // the confinement stencil's step, 1080p pixels (at least one texel)
const float kChurnPixels = 6.0;  // the confinement push eases off as the flow nears this speed (times amount and stir)
const float kCapPixels = 8.0;    // speed cap, 1080p pixels per 1/60 s
const float kStirPixels = 3.0;   // the stirrer's rim speed at the plain setting, pixels per 1/60 s
const float kEdgePixels = 2.0;   // the contour flow's speed at a full brightness step
const float kCoreDrag = 0.12;    // how fast the liquid in the stirrer's core takes its speed, per 1/60 s
const float kTailDrag = 0.01;    // the weak pull toward the whirlpool everywhere else
const float kEdgeDrag = 0.15;    // how fast an edge drags the liquid, per 1/60 s per unit step
const float kOrbitRate = 0.25;   // the spoon's orbits a second (256 in the clock's 1024 s loop)
const float kHandPixels = 5.0;   // knob E: the most a moving shape drags the liquid, pixels per 1/60 s (amount 1)
const float kHandDrag = 0.2;     // knob E up: how fast moving parts drag the liquid, per 1/60 s
const float kCalm = 0.15;        // knob E down: how fast moving parts calm the liquid, per 1/60 s

vec2 flowAt(vec2 p) { return fetch(uSide, toUV(p)).xy; }

// The rotation of the flow about q (its curl), from four taps rho away.
float rotationAt(vec2 q, float rho) {
    float dvy = flowAt(q + vec2(rho, 0.0)).y - flowAt(q - vec2(rho, 0.0)).y;
    float dvx = flowAt(q + vec2(0.0, rho)).x - flowAt(q - vec2(0.0, rho)).x;
    return (dvy - dvx) / (2.0 * rho);
}

// Vorticity confinement: the push that feeds the eddy round p, eps * h * curl, a quarter turn from
// the slope of the curl's size (so it points along the eddy's turning).
vec2 confine(vec2 p, float h) {
    float w = rotationAt(p, h);
    vec2 slope = vec2(abs(rotationAt(p + vec2(h, 0.0), h)) - abs(rotationAt(p - vec2(h, 0.0), h)),
                      abs(rotationAt(p + vec2(0.0, h), h)) - abs(rotationAt(p - vec2(0.0, h), h)));
    vec2 n = slope / (length(slope) + 1e-9);
    return kConfine * h * w * vec2(n.y, -n.x);
}

// The stirrer's field at p and (out) how strongly it drags the liquid there.
vec2 stirrer(vec2 p, float stir, float R, out float core) {
    float th = kTurn * kOrbitRate * uTime;
    vec2 spoon = uCentre + 0.8 * R * vec2(cos(th), sin(th));
    vec2 q = p - spoon;
    float dist = length(q) + 1e-6;
    float x = dist / (1.5 * R);
    float prof = 1.57 * (1.0 - exp(-x * x)) / x;  // solid turning inside, 1/r outside
    core = exp(-0.5 * x * x);
    return kStirPixels * uPixel * stir * uStrength * prof * vec2(-q.y, q.x) / dist;
}

void main() {
    vec2 p = toPlane(vUV);
    float f = uFrames;
    float stir = grow(uKnob.x, 1.0);
    float R = 0.1 * grow(uKnob.y, 1.0);
    float core;
    vec2 whirl = stirrer(p, stir, R, core);
    if (uStart == 1) {
        fragColor = finiteOr(vec4(whirl, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
        return;
    }
    // Knob D, thickness: the share lost each 1/60 s, the eddies' feed and their step (rest: as before).
    float damping = kDamping;
    float feed = 1.0;
    float h = max(uTexel.y, kConfinePixels * uPixel);
    if (uKnobDE.x != 0.0) {
        float th = clamp(uKnobDE.x, -2.0, 2.0);
        damping = kDamping * exp2(1.5 * th);
        feed = exp2(-th);
        h = max(uTexel.y, kConfinePixels * uPixel * exp2(0.5 * th));
    }
    vec2 v = flowAt(p);
    // 1. The flow carries itself, and a little is lost.
    float keep = 1.0 - damping * f;
    if (uKnobDE.x != 0.0) keep = max(0.0, keep);  // thick: a long pass never flips the flow
    vec2 flow = flowAt(p - v * f) * keep;
    // 2. Vorticity confinement feeds the eddies the damping would kill.
    vec2 induced = confine(p, h);
    float churn = max(kChurnPixels * uPixel * uStrength * stir, 1e-7);
    if (uKnobDE.x != 0.0) induced *= feed;
    flow += f * induced * max(0.0, 1.0 - length(v) / churn);
    // Knob D up: thick liquid smooths its flow toward its neighbours' (viscosity).
    if (uKnobDE.x > 0.0) {
        vec2 around = 0.25 * (flowAt(p + vec2(h, 0.0)) + flowAt(p - vec2(h, 0.0)) + flowAt(p + vec2(0.0, h)) + flowAt(p - vec2(0.0, h)));
        flow = mix(flow, around, min(1.0, 0.2 * min(uKnobDE.x, 2.0) * f));
    }
    // 3. The stirrer drags the liquid in its core to its own turning, the rest very weakly.
    float drag = min(1.0, max(kCoreDrag * core, kTailDrag) * f);
    flow = mix(flow, whirl, drag);
    // 4. The memory's bright edges drag the liquid along their contours.
    float reach = 4.0 * uPixel;
    vec3 mx0 = fetch(uMemory, toUV(p + vec2(reach, 0.0))).rgb, mx1 = fetch(uMemory, toUV(p - vec2(reach, 0.0))).rgb;
    vec3 my0 = fetch(uMemory, toUV(p + vec2(0.0, reach))).rgb, my1 = fetch(uMemory, toUV(p - vec2(0.0, reach))).rgb;
    float gx = lum(mx0) - lum(mx1);
    float gy = lum(my0) - lum(my1);
    vec2 along = kEdgePixels * uPixel * stir * uStrength * vec2(gy, -gx);
    float edgeDrag = min(1.0, kEdgeDrag * f * length(vec2(gx, gy)));
    if (uKnobDE.y < 0.0) edgeDrag *= max(0.0, 1.0 + uKnobDE.y);  // knob E down: the picture stops stirring
    flow = mix(flow, along, edgeDrag);
    // Knob E, stirred by motion: where the new picture differs from the memory, something moved. The
    // new picture is read at the same four points as the memory (four more reads); their averages
    // stand for the two here.
    if (uKnobDE.y != 0.0) {
        float ke = clamp(uKnobDE.y, -2.0, 2.0);
        float nx0 = lum(fetch(uNew, toUV(p + vec2(reach, 0.0))).rgb), nx1 = lum(fetch(uNew, toUV(p - vec2(reach, 0.0))).rgb);
        float ny0 = lum(fetch(uNew, toUV(p + vec2(0.0, reach))).rgb), ny1 = lum(fetch(uNew, toUV(p - vec2(0.0, reach))).rgb);
        float change = 0.25 * (nx0 + nx1 + ny0 + ny1 - lum(mx0) - lum(mx1) - lum(my0) - lum(my1));
        float moved = smoothstep(0.02, 0.2, abs(change));
        if (ke > 0.0) {
            // The motion across the edge here: the change over the brightness slope (of the new picture
            // and the memory together, so a shape's front and its back both push; 2 reach a unit).
            vec2 g = vec2(nx0 - nx1 + gx, ny0 - ny1 + gy);
            vec2 hand = -2.0 * change * g / (dot(g, g) + 0.01) * (2.0 * reach);
            float most = kHandPixels * uPixel * uStrength;
            float hs = length(hand);
            if (hs > most) hand *= most / hs;
            flow = mix(flow, hand, min(1.0, kHandDrag * ke * f * moved));
        } else {
            flow *= 1.0 - min(1.0, kCalm * -ke * f * moved);
        }
    }
    // 5. The speed cap, and only real numbers are kept.
    float cap = kCapPixels * uPixel;
    float speed = length(flow);
    if (speed > cap) flow *= cap / speed;
    fragColor = finiteOr(vec4(flow, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
}

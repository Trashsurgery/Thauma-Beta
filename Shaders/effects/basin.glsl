// Basin (drains): a few hidden points sit on a ring round the middle of the screen, and every
// part of the picture runs toward one of them, as water runs to a plughole. The flow is Newton's
// method for the roots of a polynomial, taken in small relaxed steps: every starting point ends
// at one root, and the set of points that reach a root is that root's basin.
// (1) The drains: two always, up to eight (three to six before 15 Nov 2026), on a ring that turns once a turn of the clock, each
//     wobbling in and out and to and fro on its own whole-number rhythm. A new drain grows from a
//     weight of nothing, so it opens out of a point in a gap of the ring.
// (2) The flow: eight steps for every pixel, never fewer (a count that changed would draw bands).
//     The point is kept as its offset from the drain it is nearest, so the offset can shrink a
//     long way and keep its digits. Where the pulls cancel (the saddles between drains) the step
//     eases to nothing instead of flying off.
// (3) Where to read. With a little pull the read is the flowed point itself: one unbroken map,
//     a swell round each drain and a soft pinch between two. With a lot of pull every point has
//     fallen onto its drain, so the shrink is undone (near a drain each step shrinks the offset
//     by one fixed factor; dividing by its power gives back a full-size place). Each basin is then
//     a magnified, turned copy of what lies under its drain, and each bead of the border, being a
//     whole copy of the plane, holds its own small copy.
// (4) Two starting points in each pixel where the read point changes fast from pixel to pixel
//     (the lace), one elsewhere. Where the two land far apart, or the read point leaps from this
//     pixel to the next, the lace is finer than a pixel, and the colour settles to the picture
//     under the drain each reached, so the finest lace is calm and never sparkles.
// Knob A pull, B roots (two to eight drains), C spread (the ring's size), D drift (the clock).
// The fifth control is the tint: each drain's region stained its own hue. The amount scales the
// tint, and its square scales the warp (the warp is already strong when the amount is small), so
// there is never a ghost of the plain picture over the bent one.
// Up to five reads a pixel. Thauma's own maths.

const float kBasinSlot[8] = float[8](0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0 / 6.0, 0.5, 5.0 / 6.0, 1.0 / 12.0, 7.0 / 12.0);  // places round the ring, turns
const float kBasinInOut[8] = float[8](2.0, 3.0, 1.0, 2.0, 3.0, 1.0, 3.0, 2.0);    // each drain's in-and-out wobbles a turn
const float kBasinToFro[8] = float[8](1.0, 2.0, 3.0, 1.0, 2.0, 3.0, 2.0, 1.0);    // and its to-and-fro wobbles a turn
const float kBasinInOutAt[8] = float[8](0.13, 0.47, 0.83, 0.21, 0.67, 0.39, 0.57, 0.93);
const float kBasinToFroAt[8] = float[8](0.61, 0.29, 0.71, 0.05, 0.43, 0.88, 0.17, 0.53);
const float kBasinTurned[8] = float[8](0.5, -0.375, 0.25, -0.5, 0.375, -0.25, 0.125, -0.125);  // each basin's copy, turned this far (turns)
// Each drain's hue at lightness 1: 0.5 + 0.5 cos of a turn times (its slot + 0.04 + (0, 2/3, 1/3)),
// over its own lightness, no channel past 3. Worked out once and written here.
const vec3 kBasinHue[8] = vec3[8](vec3(2.0441, 0.7591, 0.3119), vec3(0.1970, 1.2912, 0.4795), vec3(1.4269, 0.5862, 3.0000),
                                  vec3(0.8530, 1.1425, 0.0211), vec3(0.0303, 1.2237, 1.6391), vec3(3.0000, 0.0661, 2.6690),
                                  vec3(1.3605, 0.9909, 0.0292), vec3(0.3860, 1.0156, 2.6537));
const int kBasinSteps = 8;
const float kBasinLeast = 0.35;  // the least a basin's copy is shrunk: about three times magnified

// What this frame's knobs give the drains (the same for every pixel): where each is, its weight,
// how far a drain counts as off (a lighter one counts as further), and how far the steps shrink
// the offset near it. Only ever indexed by plain numbers, so they stay in registers.
vec2 gR[8];
float gW[8], gNear[8], gShrink[8];

// One drain's pull on the point `at` (its offset from drain `k` being `e`): added into `sum`, and
// noted if it is the nearest drain so far.
void basinPull(int j, vec2 at, vec2 e, int k, inout vec2 sum, inout float best, inout int next, inout vec2 eNext,
               inout vec2 rNext) {
    vec2 d = j == k ? e : at - gR[j];
    float dd = dot(d, d);
    sum += (gW[j] / max(dd, 1e-30)) * vec2(d.x, -d.y);  // the weight over the way to it
    float away = dd * gNear[j];
    if (away < best) { best = away; next = j; eNext = d; rNext = gR[j]; }
}

// The flow from one starting point: the point is kept as its offset `e` from the drain `k` it is
// nearest (that drain at `rk`), so the offset can shrink a long way and keep its digits.
void basinFlow(vec2 z0, int n, float h, float soften, out vec2 e, out int k, out vec2 rk) {
    k = 0;
    rk = gR[0];
    e = z0 - rk;
    for (int s = 0; s < kBasinSteps; ++s) {
        vec2 at = e + rk;
        vec2 sum = vec2(0.0);
        float best = 1e30;
        int next = k;
        vec2 eNext = e, rNext = rk;
        basinPull(0, at, e, k, sum, best, next, eNext, rNext);
        basinPull(1, at, e, k, sum, best, next, eNext, rNext);
        if (n > 2) basinPull(2, at, e, k, sum, best, next, eNext, rNext);
        if (n > 3) basinPull(3, at, e, k, sum, best, next, eNext, rNext);
        if (n > 4) basinPull(4, at, e, k, sum, best, next, eNext, rNext);
        if (n > 5) basinPull(5, at, e, k, sum, best, next, eNext, rNext);
        if (n > 6) basinPull(6, at, e, k, sum, best, next, eNext, rNext);
        if (n > 7) basinPull(7, at, e, k, sum, best, next, eNext, rNext);
        k = next;
        rk = rNext;
        e = eNext - h * vec2(sum.x, -sum.y) / (dot(sum, sum) + soften);
    }
}

float basinShrinkOf(int k) {
    float c = gShrink[0];
    if (k == 1) c = gShrink[1];
    if (k == 2) c = gShrink[2];
    if (k == 3) c = gShrink[3];
    if (k == 4) c = gShrink[4];
    if (k == 5) c = gShrink[5];
    if (k == 6) c = gShrink[6];
    if (k == 7) c = gShrink[7];
    return c;
}

// One starting point's flow and where it reads: `readAt` (the warp, at amount `m`), `calmAt` (the
// picture under its drain) and the drain's stain.
void basinSample(vec2 z0, int n, float h, float soften, float m, float rho, float tint, vec2 p,
                 out vec2 readAt, out vec2 calmAt, out vec3 stain) {
    vec2 e, rk;
    int k;
    basinFlow(z0, n, h, soften, e, k, rk);
    vec2 landed = rk + e;

    // (3) Where to read.
    float c = basinShrinkOf(k);
    float g = 0.5 * (c + kBasinLeast + sqrt((c - kBasinLeast) * (c - kBasinLeast) + 0.0025));
    float fallen = 1.0 - smoothstep(0.03, kBasinLeast, c);
    vec2 wide = g * turn(e / c, fallen * kBasinTurned[k] * kTurn);
    float far2 = dot(wide, wide);
    wide *= 1.5 / sqrt(sqrt(far2 * far2 + 5.0625));  // never further than a screen and a half
    float adrift = smoothstep(0.06 * rho, 0.25 * rho, length(e));  // not yet at any drain
    vec2 q = rk + mix(wide, e, adrift);
    readAt = p + m * (q - p);
    calmAt = p + m * (rk - p);

    // The tint: its own drain's hue for a point that has arrived, a soft blend between drains.
    stain = vec3(1.0);
    if (tint > 0.0) {
        float nearest = 1e30;
        float gone0 = dot(landed - gR[0], landed - gR[0]);
        float gone1 = dot(landed - gR[1], landed - gR[1]);
        float gone2 = n > 2 ? dot(landed - gR[2], landed - gR[2]) : 1e30;
        float gone3 = n > 3 ? dot(landed - gR[3], landed - gR[3]) : 1e30;
        float gone4 = n > 4 ? dot(landed - gR[4], landed - gR[4]) : 1e30;
        float gone5 = n > 5 ? dot(landed - gR[5], landed - gR[5]) : 1e30;
        float gone6 = n > 6 ? dot(landed - gR[6], landed - gR[6]) : 1e30;
        float gone7 = n > 7 ? dot(landed - gR[7], landed - gR[7]) : 1e30;
        nearest = min(min(min(gone0, gone1), min(gone2, gone3)), min(min(gone4, gone5), min(gone6, gone7)));
        float soft = 1.0 / (0.09 * rho * rho);
        float o0 = gW[0] * exp(-(gone0 - nearest) * soft);
        float o1 = gW[1] * exp(-(gone1 - nearest) * soft);
        float o2 = gW[2] * exp(-(gone2 - nearest) * soft);
        float o3 = gW[3] * exp(-(gone3 - nearest) * soft);
        float o4 = gW[4] * exp(-(gone4 - nearest) * soft);
        float o5 = gW[5] * exp(-(gone5 - nearest) * soft);
        float o6 = gW[6] * exp(-(gone6 - nearest) * soft);
        float o7 = gW[7] * exp(-(gone7 - nearest) * soft);
        vec3 mixed = o0 * kBasinHue[0] + o1 * kBasinHue[1] + o2 * kBasinHue[2] + o3 * kBasinHue[3] +
                     o4 * kBasinHue[4] + o5 * kBasinHue[5] + o6 * kBasinHue[6] + o7 * kBasinHue[7];
        stain = mixed / max(o0 + o1 + o2 + o3 + o4 + o5 + o6 + o7, 1e-6);
    }
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float px = 1.0 / (1080.0 * max(uPixelScale, 1e-3));  // one pixel, in screen heights
    float t = uPhase;
    float m = a * a;  // how much of the bend is laid on: it is strong already at a little amount

    // (1) The drains, their weights, and how far the steps shrink the offset near each. The step
    // and the reach were worked out for ten steps; eight take the same total (1 - h to the eighth
    // is what 1 - h to the tenth was, the reach a quarter longer).
    // Since Athron's test notes (15 Nov 2026, look format 19 moves old looks): pull a quarter stronger at
    // the top (the old top at 0.8 of the knob), two to eight drains (old three to six at 1/6 to 2/3),
    // and the ring from 0.02 to a whole screen height (old 0.08 to 0.52).
    float pull = 1.25 * uKnob.x;
    float hTen = 0.03 + 0.42 * pow(pull, 1.5);
    float h = 1.0 - pow(1.0 - hTen, 1.25);
    float reach = 1.25 * (0.01 + 0.59 * pull * pull);  // twice the longest a step may be
    float soften = (h / reach) * (h / reach);
    float count = 2.0 + 6.0 * uKnob.y;
    float rho = mix(0.02, 1.0, uKnob.z);
    float shrinkWhole = pow(1.0 - h, float(kBasinSteps));
    int n = 2;
    for (int k = 0; k < 8; ++k) {
        gW[k] = k < 2 ? 1.0 : clamp(count - float(k), 0.0, 1.0);
        gR[k] = vec2(0.0); gNear[k] = 0.0; gShrink[k] = shrinkWhole;
        if (gW[k] <= 0.0) continue;
        n = k + 1;
        float th = kTurn * (kBasinSlot[k] + t) + 0.15 * sin(kTurn * (kBasinToFro[k] * t + kBasinToFroAt[k]));
        gR[k] = rho * (1.0 + 0.15 * sin(kTurn * (kBasinInOut[k] * t + kBasinInOutAt[k]))) * vec2(cos(th), sin(th));
        gNear[k] = 1.0 / (gW[k] * gW[k]);  // a lighter drain counts as further off
        if (gW[k] < 1.0) gShrink[k] = min(pow(max(abs(1.0 - h / max(gW[k], 1e-4)), 1.0 - h), float(kBasinSteps)), 1e6);
    }

    // The tint: as before up to the middle, then deeper, full at the top (0.85 before 15 Nov 2026).
    float tint = uDetail * uDetail * (0.85 + 0.15 * smoothstep(0.5, 1.0, uDetail)) * a;
    // (4) The first starting point; its read point's change from pixel to pixel tells how fine the lace is here.
    vec2 read0, calm0;
    vec3 stain0;
    basinSample(p - 0.25 * px, n, h, soften, m, rho, tint, p, read0, calm0, stain0);
    vec2 dx = dFdx(read0), dy = dFdy(read0);
    float leap = 0.4 * sqrt(max(dot(dx, dx), dot(dy, dy)));  // 0.4 of the read point's step to the next pixel
    float rough = leap / px;

    vec3 c0 = mirrored(toUV(read0));
    if (rough < 0.8) {
        // The read point moves under two pixels a pixel here (the picture's own smooth parts): one
        // starting point does, and the calm never applies.
        return mix(c0, min(lum(c0) * stain0, vec3(7.5)), tint);
    }
    vec2 read1, calm1;
    vec3 stain1;
    basinSample(p + 0.25 * px, n, h, soften, m, rho, tint, p, read1, calm1, stain1);
    float apart = max(0.56 * length(read0 - read1), leap);
    float calm = smoothstep(2.0, 8.0, apart / px);

    vec3 c1 = mirrored(toUV(read1));
    vec3 lace = 0.5 * mix(c0, min(lum(c0) * stain0, vec3(7.5)), tint) + 0.5 * mix(c1, min(lum(c1) * stain1, vec3(7.5)), tint);
    if (calm <= 0.0) return lace;
    vec3 s0 = mirrored(toUV(calm0)), s1 = mirrored(toUV(calm1));
    vec3 still = 0.5 * mix(s0, min(lum(s0) * stain0, vec3(7.5)), tint) + 0.5 * mix(s1, min(lum(s1) * stain1, vec3(7.5)), tint);
    return mix(lace, still, calm);
}

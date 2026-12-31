// Slip (saved as Suture, effect 146; reworked 15 Nov 2026 from Athron's 1.1 test notes). A few
// long snaking cuts roam the picture, turning as they go, and along each cut the two sides slide
// past each other, back and forth, like two belts running opposite ways. The pieces can tilt
// against each other, run late and take their own colours. On the bar one cut splits open: a
// zip runs along it, the two sides push apart over a gap that shows a moment ago, the sides jolt
// along the cut and settle, and the gap closes behind the zip. No stitches, nothing drawn on top.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A cuts (saved "scars"): uKnob.x, one cut to five; a new cut slides in from nothing.
// Knob B slide (saved "mismatch"): uKnob.y, sides held together to sliding far past each other.
// Knob C speed (saved "pucker", the pace knob): uPhase, the cuts' snaking, roaming and sliding.
// Knob D zip (saved "tug"): uKnob.w, no split to a wide one on the bar.
// The fifth control, Curl: uDetail, straight cuts to deep snaking curves.
// Knob 6 late (saved "drift"): uKnob2.x, live to pieces up to about three seconds behind.
// Knob 7 wander: uKnob2.y, cuts in place to cuts roaming and turning across the whole picture.
// Knob 8 turn: uKnob2.z, pieces level to tilting and swaying against each other.
// Knob 9 tint: uKnob2.w, true colours to each piece turned round the colour wheel by its own amount.
// Every motion on the clock uses whole turns of uPhase, so the clock's wrap never jumps. Every
// piece's slide, tilt, lateness and colour is the sum of what each cut gives its side, so a cut
// fading in (knob A between whole numbers) changes nothing until it grows. Reads the picture once
// or twice a pixel, and the history where late is up or the zip is open.
// Thauma's own maths.

float slipH(int i, int k) { return cellRandom(ivec2(i, k), 0x534C50u); }
float slipSign(int i, int k) { return slipH(i, k) < 0.5 ? -1.0 : 1.0; }

// Cut i at clock place ph: a line through c across n, snaking along t by two travelling waves.
struct SlipCut { vec2 n, t, c; float a1, f1, w1, a2, f2, w2; };

SlipCut slipCut(int i, float ph, float wander, float curl) {
    SlipCut s;
    float th = kTurn * slipH(i, 1) + wander * 0.9 * sin(kTurn * (float(4 + int(5.0 * slipH(i, 2))) * ph + slipH(i, 3)));
    s.n = vec2(cos(th), sin(th));
    s.t = vec2(-s.n.y, s.n.x);
    vec2 home = (vec2(slipH(i, 4), slipH(i, 5)) - 0.5) * vec2(0.5 * uAspect, 0.5);
    vec2 roam = vec2(0.42 * uAspect * sin(kTurn * (float(8 + int(7.0 * slipH(i, 6))) * ph + slipH(i, 8))),
                     0.42 * sin(kTurn * (float(8 + int(7.0 * slipH(i, 7))) * ph + slipH(i, 9))));
    s.c = mix(home, roam, wander);
    float bend = 0.13 * curl * curl * mix(0.7, 1.3, slipH(i, 10));
    s.a1 = bend;
    s.f1 = mix(3.0, 6.5, slipH(i, 11));
    s.w1 = kTurn * (slipSign(i, 12) * float(48 + int(32.0 * slipH(i, 13))) * ph + slipH(i, 14));
    s.a2 = 0.35 * bend;
    s.f2 = s.f1 * mix(2.1, 2.9, slipH(i, 15));
    s.w2 = kTurn * (slipSign(i, 16) * float(80 + int(40.0 * slipH(i, 17))) * ph + slipH(i, 18));
    return s;
}

// Signed distance-like value across the cut (positive on one side) and its gradient.
float slipS(SlipCut s, vec2 p, out vec2 g) {
    float u = dot(p - s.c, s.t);
    float x1 = s.f1 * u + s.w1, x2 = s.f2 * u + s.w2;
    g = s.n + (s.a1 * s.f1 * cos(x1) + s.a2 * s.f2 * cos(x2)) * s.t;
    return dot(p - s.c, s.n) + s.a1 * sin(x1) + s.a2 * sin(x2);
}

// A piece's picture at p: slid by off, turned by the small-turn field rot (rotDelta(p) below,
// already summed), late by lateS seconds, colours turned by hue.
vec3 slipDonor(vec2 p, vec2 off, vec2 rot, float lateS, float hue) {
    vec2 src = p - off - rot;
    vec2 ruv = toUV(src);
    ruv = 1.0 - abs(1.0 - mod(ruv, 2.0));
    vec3 c = texture(uPicture, ruv).rgb;
    // The history's pictures are smaller and softer: ease into them over the first moments of
    // lateness, so turning late up from zero never blurs every piece at once.
    if (lateS > 0.0) c = mix(c, pastAny(ruv, lateS), smoothstep(0.0, 0.08, lateS));
    if (abs(hue) > 0.0005) {
        vec3 lab = linearToLab(max(c, vec3(0.0)));
        lab.yz = turn(lab.yz, hue);
        c = max(labToLinear(lab), vec3(0.0));
    }
    return c;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float ph = uPhase;
    float slide = uKnob.y, zipK = uKnob.w, curl = uDetail;
    float lateK = uKnob2.x, wander = uKnob2.y, turnK = uKnob2.z, tintK = uKnob2.w;
    float px = 1.5 / (1080.0 * max(uPixelScale, 0.25));

    // (1) How many cuts: whole ones, and one growing in.
    float ns = 1.0 + 4.0 * uKnob.x;
    int nFull = int(min(floor(ns), 5.0));
    float xf = nFull < 5 ? fract(ns) : 0.0;
    int nCuts = xf > 0.0 ? nFull + 1 : nFull;

    // (2) The zip: which cut splits on this bar (every other bar when bars are short), and where
    // its head has got to.
    float bs = max(uBarSeconds, 0.05);
    float P = bs < 1.5 ? 2.0 : 1.0;
    float zBar = floor(uBarCount / P);
    int zi = int(floor(float(nFull) * cellRandom(ivec2(int(zBar), 1), 0x534C51u)));
    float zDir = cellRandom(ivec2(int(zBar), 2), 0x534C51u) < 0.5 ? -1.0 : 1.0;
    float tz = (mod(uBarCount, P) + uBarPhase) * bs;
    float dz = clamp(0.8 * P * bs, 0.6, 2.0);
    float zx = clamp(tz / dz, 0.0, 1.0);
    float zLen = 0.22, zReach = 0.55 * sqrt(uAspect * uAspect + 1.0);
    float zHead = mix(-zReach, zReach + 6.0 * zLen, zx);
    float zFade = 1.0 - smoothstep(0.85, 1.0, zx);
    float zWide = zipK * 0.055 * zFade;
    // The jolt: the zipped cut's sides kick along it and wobble back as the zip runs.
    // It ends with the zip (zFade), so nothing jumps when the next bar picks another cut.
    float jolt = zipK * 0.07 * zFade * (1.0 - exp(-tz / 0.06)) * exp(-tz / (0.45 * dz)) * cos(kTurn * 1.5 * zx);

    // (3) Each cut: which side p is on, and what it gives that side.
    vec2 off = vec2(0.0), rot = vec2(0.0);
    float late = 0.0, hue = 0.0;
    float dNear = 1e9, pickNear = 1e9, sideNear = 1.0, wNear = 0.0;
    vec2 nNear = vec2(0.0, 1.0), offNear = vec2(0.0), rotNear = vec2(0.0);
    float lateNear = 0.0, hueNear = 0.0;
    float gap = 0.0, dZip = 1e9, sideZip = 1.0;
    vec2 nZip = vec2(0.0, 1.0);
    for (int i = 0; i < 5; ++i) {
        if (i >= nCuts) break;
        float w = i < nFull ? 1.0 : xf;
        SlipCut s = slipCut(i, ph, wander, curl);
        vec2 g;
        float sv = slipS(s, p, g);
        float gl = max(length(g), 1e-4);
        float d = abs(sv) / gl;
        float side = sv >= 0.0 ? 1.0 : -1.0;
        // Slide back and forth along the cut, never quite home, plus the zip's jolt.
        float sl = slide * (0.05 * slipSign(i, 20) + 0.13 * sin(kTurn * (float(16 + int(12.0 * slipH(i, 21))) * ph + slipH(i, 22))));
        if (i == zi) sl += jolt;
        vec2 dOff = w * side * 0.5 * sl * s.t;
        // Tilt: a small turn about the cut's centre, swaying slowly.
        float ang = turnK * radians(14.0) * slipSign(i, 23) * mix(0.5, 1.0, slipH(i, 24)) *
                    (0.7 + 0.3 * sin(kTurn * (float(10 + int(8.0 * slipH(i, 25))) * ph + slipH(i, 26))));
        vec2 rp = p - s.c;
        vec2 dRot = w * side * 0.5 * ang * vec2(-rp.y, rp.x);
        float dLate = w * side * slipSign(i, 27) * mix(0.15, 0.5, slipH(i, 28));
        float dHue = w * side * slipSign(i, 29) * kHalfTurn * mix(0.35, 0.5, slipH(i, 30));
        off += dOff; rot += dRot; late += dLate; hue += dHue;
        // The nearest cut, a cut still growing in counted as further off, so it never takes the
        // edge and the relief from a whole cut it crosses.
        float pick = d / max(w, 1e-3);
        if (pick < pickNear) {
            pickNear = pick; dNear = d; sideNear = side; wNear = w; nNear = g / gl;
            offNear = dOff; rotNear = dRot; lateNear = dLate; hueNear = dHue;
        }
        if (i == zi && zWide > 0.0) {
            // Measured from the screen's middle, so at the bar's start the head is off the screen.
            float x = (zHead - zDir * dot(p, s.t)) / zLen;
            gap = x > 0.0 ? zWide * x * exp(1.0 - x) : 0.0;
            dZip = d; sideZip = side; nZip = g / gl;
        }
    }
    float lateS = lateK > 0.0 ? clamp(lateK * 1.5 * (1.0 + late), 0.0, 3.0) : 0.0;
    float lateOther = lateK > 0.0 ? clamp(lateK * 1.5 * (1.0 + late - 2.0 * lateNear), 0.0, 3.0) : 0.0;
    hue *= tintK;

    // (4) The zip pushes the two sides of its cut apart, most at the gap and less further off, so
    // the far picture stays put; inside the gap, a moment ago, darker at its edges where the sides
    // overhang it.
    float push = gap * exp(-max(dZip - gap, 0.0) / 0.18);
    vec2 q = p - sideZip * nZip * push;
    vec3 full = slipDonor(q, off, rot, lateS, hue);
    // (5) Smooth edge: right at the nearest cut, blend toward the other side's piece.
    if (dNear < px) {
        vec3 other = slipDonor(q, off - 2.0 * offNear, rot - 2.0 * rotNear, lateOther, hue - 2.0 * tintK * hueNear);
        full = mix(other, full, 0.5 + 0.5 * dNear / px);
    }
    // (6) Relief: the piece on one side sits a hair above the other, so the cut reads as a cut
    // only while the sides have slid apart.
    float relief = wNear * clamp(3.0 * slide + 4.0 * gap / 0.055, 0.0, 1.0);
    float shadeLow = 0.28 * exp(-dNear / 0.01), shadeHigh = -0.10 * exp(-dNear / (1.2 * px));
    float shade = sideNear < 0.0 ? shadeLow : shadeHigh;
    // Smoothed across the cut over the same band as the picture, so the edge never steps.
    if (dNear < px) shade = mix(sideNear < 0.0 ? shadeHigh : shadeLow, shade, 0.5 + 0.5 * dNear / px);
    full *= 1.0 - relief * shade;
    if (gap > 0.0) {
        float inside = dZip < gap ? 1.0 - smoothstep(gap - px, gap, dZip) : 0.0;
        if (inside > 0.0) {
            float edge = clamp(dZip / max(gap, 1e-4), 0.0, 1.0);
            vec3 past = pastAny(uv, 0.75) * mix(0.25, 0.6, 1.0 - edge * edge);
            full = mix(full, past, inside);
        }
    }
    return fadeIn(base, full, a);
}

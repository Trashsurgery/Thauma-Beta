// Blaze: low, blocky flames climb off the top edges of the bright parts of the picture,
// flickering upward from white-hot at the source through yellow and orange to red, as if the
// picture were burning from its own lights. The picture behind each flame darkens.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A fuel: uKnob.x, only parts near white catch, to almost everything with a darker edge above.
// Knob B height: uKnob.y, low licks of a block or two to the full 12 blocks.
// Knob C chunk: uKnob.z, 6 px blocks to 32 px blocks.
// Knob D rise (shown as Speed): uKnob.w, runs the clock uPhase: frozen to roaring, 40 blocks a second.
// The fifth control, Flame: uDetail, red embers, fire, then green and blue gas.
// Knob 6 lean: uKnob2.x, flames bend left, straight up in the middle, bend right.
// Knobs 7 to 9 (15 Nov 2026) each draw today's Blaze at their middle, so a look made before them
// plays as it did:
// Knob 7 real: uKnob2.y, to the right real fire: smooth colour, tongues that curl, split and
// break into wisps as they climb, a warm glow and heat shimmer above; to the left flat cartoon
// flames, three hard bands of colour with a dark rim.
// Knob 8 pixels: uKnob2.z, to the right blocks down to an eighth of Chunk's size (single
// pixels at the bottom of Chunk), to the left up to twice its size; the flames keep their height.
// Knob 9 hue: uKnob2.w, turns the fire's colour round the whole colour wheel, half a turn each
// way; white-hot cores stay white.
// The fuel is the average of the two newest slow slices (a quarter second), so a quick wobble in
// the picture cannot switch fire on and off; any one block flickers at most 2.5 times a second.
// With bigger, taller, fuller or brighter fire than at the start, the flicker grows shallower as
// its clock runs faster than at Rise's start (to a quarter at the top), so big blocks roaring stay
// under the flicker limit, by hand, with Yin-Yang or synced to the tempo. Real fire's tongues and
// bigger blocks from Pixels count as bigger fire.
// Off the middles of Real or Pixels (16 Nov 2026) the fuel glides on a smooth curve through the
// three newest slices instead of stepping from one pair to the next, so a block cannot jump when
// a new slice lands.
// 29 reads a pixel; off the middles of Real and Pixels up to 56 (the heat shimmer, the finer
// grid's four more fuel reads, and three slices for every fuel read).
// Thauma's own maths.

float blazeHash(vec2 c) { return cellRandom(ivec2(int(c.x), int(mod(c.y, 8.0))), 0x424C5Au); }

// Value noise, period 8 in y, so the scroll closes in whole repeats.
float blazeNoise(vec2 q) {
    vec2 i = floor(q), f = q - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(blazeHash(i), blazeHash(i + vec2(1.0, 0.0)), f.x),
               mix(blazeHash(i + vec2(0.0, 1.0)), blazeHash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Real fire's value noise: rows repeat every `period` steps, so its climb closes in whole repeats.
float blazeHashP(vec2 c, float period, uint salt) { return cellRandom(ivec2(int(c.x), int(mod(c.y, period))), salt); }

float blazeNoiseP(vec2 q, float period, uint salt) {
    vec2 i = floor(q), f = q - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(blazeHashP(i, period, salt), blazeHashP(i + vec2(1.0, 0.0), period, salt), f.x),
               mix(blazeHashP(i + vec2(0.0, 1.0), period, salt), blazeHashP(i + vec2(1.0, 1.0), period, salt), f.x), f.y);
}

// Real fire's turbulence at a place counted in blocks: three layers, each half the size of the one
// before, tall and narrow like flame tongues, all climbing 32 blocks a turn of the clock, so every
// layer closes in whole repeats each turn. A layer whose cells would pass a block faster than about
// a fifth of a cell a frame fades out as the clock runs faster (uClockRate), so no block ever
// jumps from one frame to the next.
float blazeTurb(vec2 Q, float ph) {
    float n = 0.0, w = 0.5, total = 0.0;
    for (int o = 0; o < 3; ++o) {
        float s = exp2(float(o));
        float wo = w * (1.0 - smoothstep(10.0, 24.0, 8.0 * s * uClockRate));  // cells a second
        vec2 q = vec2(Q.x * 0.35 * s, (Q.y - 32.0 * ph) * 0.25 * s);
        n += wo * blazeNoiseP(q, 8.0 * s, 0x465452u + uint(o));
        total += wo;
        w *= 0.5;
    }
    return total > 0.0 ? n / total : 0.5;
}

// Knobs 7 to 9 are two-way: -1 at the left, 0 in the middle, 1 at the right, with a hair of still
// middle so a controller's middle step (64 of 127) draws today's Blaze.
float blazeWay(float k) {
    float d = k - 0.5;
    return sign(d) * max(abs(d) - 0.01, 0.0) / 0.49;
}

// Off the middles of Real and Pixels the fuel glides from one slow slice to the next instead of
// stepping when a new one arrives (a third read), so big blocks and bright tongues never jump.
// (At the middles, as before: the two newest slices' average.)
bool blazeGlide = false;

float blazeFuel(vec2 blockCentre) {
    vec2 uvb = clamp(toUV(blockCentre), 0.0, 1.0);
    if (blazeGlide && uSlowFilled > 2) {
        // A smooth curve through the three newest slices: the old two-slice average at the moment a
        // slice arrives, the next one's as the following slice is due, with no corner between.
        float t = clamp(uSlowSince * uSlowRate, 0.0, 1.0);
        vec3 c = 0.5 * (1.0 - t) * (1.0 - t) * historySlice(uSlow, uSlowSlices, uSlowHead, uvb, 2)
               + (0.5 + t - t * t) * historySlice(uSlow, uSlowSlices, uSlowHead, uvb, 1)
               + 0.5 * t * t * historySlice(uSlow, uSlowSlices, uSlowHead, uvb, 0);
        return sqrt(lum(c));
    }
    vec3 c = uSlowFilled > 1 ? 0.5 * (historySlice(uSlow, uSlowSlices, uSlowHead, uvb, 0) + historySlice(uSlow, uSlowSlices, uSlowHead, uvb, 1))
                             : texture(uPicture, uvb).rgb;
    return sqrt(lum(c));  // lightness as the eye sees it, so "the bright half" is half the knob
}

vec3 blazeStop(int pal, int i) {
    if (pal == 0) {
        const vec3 e[5] = vec3[5](vec3(0.0), vec3(0.18, 0.01, 0.0), vec3(0.6, 0.04, 0.0), vec3(0.9, 0.25, 0.02), vec3(1.0, 0.55, 0.15));
        return e[i];
    }
    if (pal == 1) {
        const vec3 f[5] = vec3[5](vec3(0.0), vec3(0.6, 0.03, 0.0), vec3(1.0, 0.25, 0.0), vec3(1.0, 0.7, 0.05), vec3(1.0, 1.0, 0.85));
        return f[i];
    }
    if (pal == 2) {
        const vec3 g[5] = vec3[5](vec3(0.0), vec3(0.02, 0.25, 0.02), vec3(0.15, 0.7, 0.05), vec3(0.6, 1.0, 0.2), vec3(0.95, 1.0, 0.85));
        return g[i];
    }
    const vec3 b[5] = vec3[5](vec3(0.0), vec3(0.01, 0.02, 0.25), vec3(0.05, 0.2, 0.9), vec3(0.2, 0.75, 1.0), vec3(0.9, 1.0, 1.0));
    return b[i];
}

// The fire's colour at heat x, 0 (black) to 4 (white-hot), on the Flame control's palettes.
vec3 blazeRampAt(float x) {
    int i = int(min(floor(x), 3.0));
    float fr = x - float(i);
    float fl = uDetail;
    int p0 = fl < 0.5 ? 0 : fl < 0.75 ? 1 : 2;
    float pm = fl < 0.5 ? fl / 0.5 : fl < 0.75 ? (fl - 0.5) / 0.25 : (fl - 0.75) / 0.25;
    vec3 c0 = mix(blazeStop(p0, i), blazeStop(p0, i + 1), fr);
    vec3 c1 = mix(blazeStop(p0 + 1, i), blazeStop(p0 + 1, i + 1), fr);
    return mix(c0, c1, pm);
}

vec3 blazeRamp(float F) {
    return blazeRampAt(floor(clamp(F, 0.0, 1.0) * 8.0 + 0.5) / 8.0 * 4.0);  // stepped, to keep the blocks
}

// Turns a colour round the colour wheel by `turn` half turns (OkLab, so its lightness stays).
vec3 blazeHue(vec3 c, float turn) {
    if (turn == 0.0) return c;
    vec3 L = linearToLab(c);
    float an = turn * 3.14159265, cs = cos(an), sn = sin(an);
    L.yz = vec2(cs * L.y - sn * L.z, sn * L.y + cs * L.z);
    return labToLinear(L);
}

// A tongue of real or cartoon fire at height h above its burning edge (in flame heights), cut by
// the turbulence N: whole at its root, eaten from the sides and the top as it climbs, so it splits
// and breaks into wisps; cooler towards its edges and its tip.
float blazeTongue(float h, float N, float soft) {
    float v = N * (1.0 + 0.6 * h) + 0.25 - 1.25 * h;
    return smoothstep(0.0, soft, v) * mix(0.45, 1.0, exp(-1.5 * h)) * (1.0 - smoothstep(0.8, 1.4, h));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // Knobs 7 to 9: real fire to the right, cartoon to the left; finer or bigger blocks; the hue.
    float way = blazeWay(uKnob2.y);
    float R = max(way, 0.0), T = max(-way, 0.0);
    float px = blazeWay(uKnob2.z);
    float hue = blazeWay(uKnob2.w);
    blazeGlide = way != 0.0 || px != 0.0;
    // (1) The block grid. The flames are found on Chunk's grid (bigger to Pixels' left) and drawn
    // on a grid up to eight times finer to its right, so they keep their height. At Pixels' middle
    // the two are one and the same, the grid as it always was.
    float bsz = mix(0.006, 0.03, uKnob.z) * (px < 0.0 ? 1.0 - px : 1.0);
    float fine = px > 0.0 ? exp2(-3.0 * px) : 1.0;
    vec2 B = (floor(p / (bsz * fine)) + 0.5) * fine - 0.5;
    // (2) Fuel, (3) the flame column, (4) flicker, (5) lean.
    float fT = mix(0.9, 0.2, uKnob.x);
    float Hk = mix(1.0, 12.0, uKnob.y);
    float lean = mix(-0.6, 0.6, uKnob2.x);
    // With bigger, taller, fuller or brighter fire than it starts with, the flicker grows shallower
    // as its clock runs faster than at Rise's start (uClockRate: by the knob, Yin-Yang or tempo
    // sync), so big blocks roaring never flicker the picture from frame to frame (14 Nov 2026). At
    // its starting knobs, or at two thirds of its starting speed and below, as before. Real fire's
    // tongues and Pixels' bigger blocks count as bigger fire (15 Nov 2026).
    float more = max(max(smoothstep(0.4, 1.0, uKnob.z), smoothstep(0.5, 1.0, uKnob.y)),
                     max(smoothstep(0.8, 1.0, uKnob.x), smoothstep(0.75, 1.0, uDetail)));
    more = max(more, max(R, -px));
    // From a little under Rise's start (0.625 turns a second, src/fx/blaze.inc: 1.25 x 0.5), so even
    // big fire at its starting speed keeps a margin under the limit.
    const float kCalmRate = 0.4;
    // Pixels' bigger blocks calm from a lower speed still: each flicker of a block twice Chunk's
    // size is four times the picture (15 Nov 2026, the desktop's first run of the blocky line).
    float calmRate = kCalmRate * (1.0 - 0.6 * max(-px, 0.0));
    float depth = 0.8 * mix(1.0, min(1.0, calmRate / max(uClockRate, 1e-3)), more);
    // Real and cartoon fire share one flame of tongues: the turbulence once a pixel, a slow wave
    // that curls the tongues and bends them as they climb, and how hard the turbulence cuts the
    // flame (shallower when roaring, as above).
    bool tongues = R > 0.0 || T > 0.0;
    float N = 0.5, sway = 0.0, soft = 0.35, roar = 0.0;
    if (tongues) {
        float wv = blazeNoiseP(vec2(B.x * 0.2, (B.y - 32.0 * uPhase) * 0.125), 4.0, 0x535759u) - 0.5;
        // Big blocks (Pixels to the left, or Chunk near its top) make each tongue's edge a big block
        // switching on and off as the picture or the clock moves, so there the cut grows shallower still (to a
        // little over half), the tongues sway less and their edges grow softer, so a block fades
        // rather than switches.
        roar = max(max(-px, 0.0), 0.6 * smoothstep(0.6, 1.0, uKnob.z)) * mix(0.85, 1.0, clamp(4.0 * (uClockRate - 0.15), 0.0, 1.0));
        // And any size when roaring: past Rise's start the tongues run fast enough that a hard
        // edge would switch from frame to frame.
        roar = max(roar, 0.8 * clamp((uClockRate - kCalmRate) / 1.2, 0.0, 1.0));
        float calmer = 1.0 - 0.45 * roar;
        soft = 0.35 + 0.9 * roar;
        N = 0.5 + 2.2 * depth * calmer * (blazeTurb(B + vec2(3.0 * wv, 0.0), uPhase) - 0.5);
        sway = 0.7 * max(R, T) * calmer * calmer * wv;
    }
    // Pixels' bigger blocks catch on softer edges as well, so a big block's flame grows and shrinks
    // with the picture instead of switching (16 Nov 2026).
    float above = blazeFuel((B + vec2(0.5, 1.5)) * bsz);
    float F = 0.0, Ft = 0.0, glow = 0.0;
    float kE = -1.0, sE = 0.0, fLo = 0.0, fHi = 1.0;  // the nearest burning edge below, for the finer grid's exact height
    for (int k = 0; k <= 12; ++k) {
        float fk = float(k);
        float side = px > 0.0 || tongues ? (lean + sway) * fk : round(lean * fk);
        vec2 src = B - vec2(side, fk);
        float Lb = blazeFuel((src + 0.5) * bsz);
        float S = px < 0.0 ? smoothstep(fT - 0.15 + 0.1 * px, fT + 0.15 - 0.1 * px, Lb) * clamp((Lb - above) / (0.05 - 0.25 * px), 0.0, 1.0)
                           : smoothstep(fT - 0.15, fT + 0.15, Lb) * clamp((Lb - above) / 0.05, 0.0, 1.0);  // soft edges catch too
        float was = above;
        above = Lb;
        if (S <= 0.0) continue;
        float n = 0.6 + depth * (blazeNoise(vec2(B.x + lean * fk, B.y - 16.0 * uPhase) * vec2(0.5, 1.0)) - 0.5);
        F = max(F, S * exp(-fk / Hk) * n);
        if (tongues) {
            // The tongues catch on a softer edge than the blocky fire's: their roots are whole and
            // bright, so a root that switched on and off with a small change in the picture would
            // flicker it (the desktop's first run, 16 Nov 2026).
            S = smoothstep(fT - 0.25, fT + 0.25, Lb) * clamp((Lb - was) / 0.4, 0.0, 1.0);
            // How far above its burning edge this pixel is, between the two reads.
            float h = max(fk - 1.0 + clamp((fT - was) / max(Lb - was, 1e-3), 0.0, 1.0), 0.0) / Hk;
            if (px > 0.0 && kE < 0.0) { kE = fk; sE = S; fLo = was; fHi = Lb; }
            else {
                Ft = max(Ft, S * blazeTongue(h, N, soft));
                glow = max(glow, S * exp(-4.0 * h));
            }
        }
    }
    if (kE >= 0.0) {
        // On the finer grid the nearest edge's height is found to a sixteenth of a block (four
        // more reads, halving the step each time), so the tongues show no block steps.
        float lo = kE - 1.0, hi = kE;
        for (int i = 0; i < 4; ++i) {
            float mid = 0.5 * (lo + hi);
            float fm = blazeFuel((B - vec2((lean + sway) * mid, mid) + 0.5) * bsz);
            if (fm >= fT) { hi = mid; fHi = fm; }
            else { lo = mid; fLo = fm; }
        }
        // Then between the last two reads by their fuel, so the root moves smoothly as the picture
        // changes instead of in sixteenths.
        float at = lo + (hi - lo) * clamp((fT - fLo) / max(fHi - fLo, 1e-3), 0.0, 1.0);
        float h = max(at, 0.0) / Hk;
        Ft = max(Ft, sE * blazeTongue(h, N, soft));
        glow = max(glow, sE * exp(-4.0 * h));
    }
    if (F <= 0.0 && Ft <= 0.0) return base;
    // (6, 7) Fire colour, painted on with the picture darkened behind. Hue turns the fire's own
    // colours before they meet the picture.
    vec3 r = blazeHue(blazeRamp(F), hue);
    vec3 col = min(base * (1.0 - 0.6 * F) + r * F * 0.9, max(base, r));
    if (R > 0.0) {
        // Real fire: smooth colour, red at a tongue's edge to white-hot only deep in its root, light
        // added to the picture rather than painted over it, a warm glow round the flames, and the
        // picture above them bent by the heat.
        vec2 shimmer = vec2(N - 0.5, sway) * 0.012 * R * glow / vec2(uAspect, 1.0);
        vec3 hot = texture(uPicture, clamp(uv + shimmer, 0.0, 1.0)).rgb;
        vec3 rr = blazeHue(blazeRampAt(clamp(Ft, 0.0, 1.0) * 3.7), hue);
        vec3 warm = blazeHue(blazeRampAt(1.6), hue) * glow * 0.2;
        vec3 real = min(hot * (1.0 - 0.35 * Ft) + rr * min(1.0, 1.6 * Ft) + warm, max(hot, rr) + warm);
        col = mix(col, real, R);
    }
    if (T > 0.0) {
        // Cartoon: the same tongues in three flat bands of the palette with a dark rim, painted over.
        // With big blocks roaring, the bands run into each other and a block at a tongue's edge
        // fades in and out, instead of switching.
        float band = Ft < 0.06 ? 0.0 : Ft < 0.13 ? 0.6 : Ft < 0.5 ? 1.8 : Ft < 0.8 ? 2.4 : 3.0;
        vec3 cel = band == 0.6 ? blazeRampAt(0.6) * 0.2 : blazeRampAt(mix(band, 3.2 * Ft, 0.7 * roar));
        float edge = roar > 0.0 ? smoothstep(0.0, 0.06 + 0.6 * roar, Ft) : 1.0;
        col = mix(col, band == 0.0 ? base : mix(base, blazeHue(cel, hue), edge), T);
    }
    return fadeIn(base, col, a);
}

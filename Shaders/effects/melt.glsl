// Melt: pixel sorting that flows. Along lines at any angle, neighbouring pixels swap places
// whenever they are out of order, up to six rounds a frame, so the brightest pixels (or the last hues,
// or the most colourful) slide one way through their neighbours and the picture runs like wet
// paint, without the hard run ends of Rake. Only pixels between the low and high brightness limits
// move; the rest stay exactly where they were and dam the flow. One frame is only a few rounds of
// sorting, so in a feedback loop placed after it the melt carries on frame after frame and pours
// all the way.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A reach: uKnob.x, how far apart the swapped pixels are, from neighbours (a fine melt, at
// most 6 pixels) to 16 pixels apart at 1080p (a melt reaching about 100 pixels, smoothed).
// Knob B angle: uKnob.y, the lines' direction, across (0), up the picture (0.5), across the other
// way (1); the order runs along the direction, so the two ends are mirror images.
// Knob C low: uKnob.z, the darkest brightness that moves.
// Knob D high: uKnob.w, the brightest brightness that moves (below low, nothing does).
// The fifth control, Drips: uDetail, from every line reaching alike (0) to bands about 3 pixels
// wide reaching from a fifth to nearly twice as far (1), so the melt hangs in drips.
// Knob 6 sort by: uChoice2.x, brightness, hue (round the colour wheel) or colourfulness.
// Knob 7 order: uChoice2.y, brightest (or last hue, or most colourful) flowing along the direction,
// or against it.
// Knob 8 settle: uKnob2.z, two rounds of swaps a frame (a shiver) up to six (a run).
// Sorting: odd-even transposition sort (a published method), started on even places of the whole
// line so every pixel agrees on the pairs. After r rounds a place depends only on the r places each
// side, so each pixel reads the 16 places round it and sorts them by itself, rounds written out
// below. Each value carries its run number, its key and its place in one exact float, so pixels
// that do not move keep the runs apart. 19 plain reads a pixel. Thauma's own maths.

const int kMeltW = 16;  // places read: six rounds each side and the pixel's own pair, plus one each side

float meltLight(vec3 c) { return sqrt(clamp(lum(c), 0.0, 1.0)); }

float meltKey(vec3 c, float light, int by) {
    if (by == 0) return light;
    vec3 g = sqrt(clamp(c, 0.0, 1.0));
    float hi = max(g.r, max(g.g, g.b)), lo = min(g.r, min(g.g, g.b));
    if (by == 2) return hi > 1e-3 ? (hi - lo) / hi : 0.0;
    if (hi - lo < 0.02) return 0.0;  // greys gather with red, the start of the wheel
    float a = g.r - 0.5 * (g.g + g.b);
    float b = 0.8660254 * (g.g - g.b);
    return fract(atan(b, a) / kTurn + 1.0);
}

bool meltIn(float l, float lo, float hi) { return l >= lo && l <= hi; }

// One place of the picture, the pixel it falls in (no filtering: a sort moves whole pixels, and
// a plain read costs about half a filtered one).
vec3 meltAt(vec2 q, vec2 ps) { return texelFetch(uPicture, ivec2(clamp(floor(q * ps), vec2(0.0), ps - 1.0)), 0).rgb; }

#define MELT_S(a, b) { float m_ = min(p[a], p[b]); p[b] = max(p[a], p[b]); p[a] = m_; }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float amount = uAmount;
    if (amount <= 0.0) return base;
    vec2 ps = vec2(textureSize(uPicture, 0));
    vec2 P = uv * ps - 0.5 * ps;  // pixels from the centre
    float th = uKnob.y * kHalfTurn;
    vec2 d = vec2(cos(th), sin(th));
    vec2 n = vec2(-d.y, d.x);
    float u = dot(P, d);
    float line = floor(dot(P, n));
    float bw = max(1.0, floor(3.0 * uPixelScale + 0.5));
    ivec2 strip = ivec2(int(floor(line / bw)), 0);
    float r1 = cellRandom(strip, 31u);
    float s = mix(1.0, 16.0, uKnob.x * uKnob.x) * uPixelScale;
    s = max(s * mix(1.0, 0.2 + 1.6 * r1, uDetail), 0.5);
    float sh = 256.0 * cellRandom(strip, 41u);  // each strip's pairs start at its own place, so no row lines up
    float fi = u / s + sh;
    float fl = floor(fi);
    float frac = fi - fl - 0.5;
    int i = int(fl);
    int s0 = i - 7;
    s0 -= s0 & 1;  // windows start on an even place, so the pairs are the whole line's
    int c = i - s0;  // 7 or 8
    vec2 across = (line + 0.5) * n + 0.5 * ps;
    float lo = uKnob.z, hi = uKnob.w;
    if (lo > hi) return base;  // nothing moves
    int by = uChoice2.x;
    bool flip = uChoice2.y == 1;
    int rounds = 2 + int(uKnob2.z * 4.0 + 0.5);  // at least one round of each evenness, so feedback after it keeps flowing
    float p[kMeltW];
    float run = 0.0;
    bool before = false;
    for (int k = 0; k < kMeltW; ++k) {
        vec2 q = (across + ((float(s0 + k) + 0.5 - sh) * s) * d) / ps;
        bool inside = q.x >= 0.0 && q.y >= 0.0 && q.x <= 1.0 && q.y <= 1.0;
        vec3 col = meltAt(q, ps);
        float l = meltLight(col);
        bool on = inside && meltIn(l, lo, hi);
        if (!on || !before) run += 1.0;
        before = on;
        float key = clamp(meltKey(col, l, by), 0.0, 1.0);
        if (flip) key = 1.0 - key;
        p[k] = run * 32768.0 + floor(key * 1023.0) * 32.0 + float(k);
    }
    // Odd-even transposition: round r swaps the pairs that start on places of r's evenness, each
    // round only over the places that can still reach this pixel's three.
    if (rounds > 0) { MELT_S(0,1) MELT_S(2,3) MELT_S(4,5) MELT_S(6,7) MELT_S(8,9) MELT_S(10,11) MELT_S(12,13) MELT_S(14,15) }
    if (rounds > 1) { MELT_S(1,2) MELT_S(3,4) MELT_S(5,6) MELT_S(7,8) MELT_S(9,10) MELT_S(11,12) MELT_S(13,14) }
    if (rounds > 2) { MELT_S(2,3) MELT_S(4,5) MELT_S(6,7) MELT_S(8,9) MELT_S(10,11) MELT_S(12,13) }
    if (rounds > 3) { MELT_S(3,4) MELT_S(5,6) MELT_S(7,8) MELT_S(9,10) MELT_S(11,12) }
    if (rounds > 4) { MELT_S(4,5) MELT_S(6,7) MELT_S(8,9) MELT_S(10,11) }
    if (rounds > 5) { MELT_S(5,6) MELT_S(7,8) MELT_S(9,10) }
    bool even = c == 7;
    float pm = even ? p[7] : p[8];
    float pa = even ? p[6] : p[7];
    float pb = even ? p[8] : p[9];
    vec2 qm = (across + ((float(s0) + mod(pm, 32.0) + 0.5 - sh) * s) * d) / ps;
    vec3 cm = meltAt(qm, ps);
    bool inside = qm.x >= 0.0 && qm.y >= 0.0 && qm.x <= 1.0 && qm.y <= 1.0;
    if (!inside || !meltIn(meltLight(cm), lo, hi)) return base;  // not moving: the pixel as it was
    float pn = frac > 0.0 ? pb : pa;
    vec3 result = cm;
    if (floor(pn / 32768.0) == floor(pm / 32768.0)) {
        vec2 qn = (across + ((float(s0) + mod(pn, 32.0) + 0.5 - sh) * s) * d) / ps;
        result = mix(cm, meltAt(qn, ps), abs(frac));
    }
    return fadeIn(base, result, amount);
}

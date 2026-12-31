// Rake: pixel sorting along straight lines. Each line of the picture, at any angle, is cut into
// runs; inside a run the pixels are put in order, darkest to brightest (or by hue, or by how
// colourful they are), so each run becomes a smooth streak poured across the picture. Only pixels
// between the low and high brightness limits are sorted; the rest stay exactly where they were and
// break the runs, so streaks start and stop at the picture's own edges. In a feedback loop placed
// after it the streaks keep pouring.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A length: uKnob.x, how far a run reaches: 12 pixels (every pixel sorted) up to about 290
// pixels at 1080p (every sixteenth pixel read, the streak smoothed between them).
// Knob B angle: uKnob.y, the lines' direction, across (0), up the picture (0.5), across the other
// way (1); the order runs along the direction, so the two ends are mirror images.
// Knob C low: uKnob.z, the darkest brightness that is sorted.
// Knob D high: uKnob.w, the brightest brightness that is sorted (below low, nothing is).
// The fifth control, Ragged: uDetail, from run ends lined up in rows (0) to every line's runs
// starting at its own place and reaching 30% more or less, ragged as torn paper (1).
// Knob 6 sort by: uChoice2.x, brightness, hue (round the colour wheel) or colourfulness.
// Knob 7 order: uChoice2.y, brightest (or last hue, or most colourful) at the far end, or at the
// near end.
// Knob 8 glitch: uKnob2.z, from every line its own (0) to bands up to 64 pixels high whose lines
// share their run ends and each pour at their own length, like a broken screen.
// Sorting: a run is 12 places along the line, read once each; every pixel of the run sorts the
// same 12 values with a fixed sorting network (Batcher's odd-even merge, a published 1968 method,
// written out below) and takes the one in its own place. Each value carries its run number, its
// key and its place in one exact float, so the runs between pixels that are not sorted stay apart
// and every pixel of a run gets the same order. 15 plain reads a pixel. Thauma's own maths.

const int kRakeN = 12;

float rakeLight(vec3 c) { return sqrt(clamp(lum(c), 0.0, 1.0)); }

// The sort key, 0..1: brightness, hue, or colourfulness, on the screen-like square roots.
float rakeKey(vec3 c, float light, int by) {
    if (by == 0) return light;
    vec3 g = sqrt(clamp(c, 0.0, 1.0));
    float hi = max(g.r, max(g.g, g.b)), lo = min(g.r, min(g.g, g.b));
    if (by == 2) return hi > 1e-3 ? (hi - lo) / hi : 0.0;
    if (hi - lo < 0.02) return 0.0;  // greys gather with red, the start of the wheel
    float a = g.r - 0.5 * (g.g + g.b);
    float b = 0.8660254 * (g.g - g.b);
    return fract(atan(b, a) / kTurn + 1.0);
}

bool rakeIn(float l, float lo, float hi) { return l >= lo && l <= hi; }

// One place of the picture, the pixel it falls in (no filtering: a sort moves whole pixels, and
// a plain read costs about half a filtered one).
vec3 rakeAt(vec2 q, vec2 ps) { return texelFetch(uPicture, ivec2(clamp(floor(q * ps), vec2(0.0), ps - 1.0)), 0).rgb; }

#define RAKE_S(a, b) { float m_ = min(p[a], p[b]); p[b] = max(p[a], p[b]); p[a] = m_; }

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
    // The line's band (glitch) and its two random numbers: where its runs start, how long they reach.
    float g = uKnob2.z;
    float bandH = max(1.0, floor(mix(1.0, 64.0, g * g) * uPixelScale + 0.5));
    ivec2 band = ivec2(int(floor(line / bandH)), 0);
    float r1 = cellRandom(band, 11u), r2 = cellRandom(band, 23u);
    float s = mix(1.0, 24.0, uKnob.x * uKnob.x) * uPixelScale;
    s *= mix(1.0, 0.7 + 0.6 * r2, uDetail);  // ragged lines also reach a little more or less
    s = max(s * mix(1.0, 0.35 + 1.3 * r2, g), 0.5);
    float off = floor(r1 * float(kRakeN) * uDetail);
    float fi = u / s;
    float i = floor(fi);
    float frac = fi - i - 0.5;  // where this pixel sits in its place, -0.5..0.5
    float i0 = floor((i + off + 0.5) / float(kRakeN)) * float(kRakeN) - off;  // + 0.5: safe from a division a hair low
    int m = int(i - i0);
    vec2 across = (line + 0.5) * n + 0.5 * ps;
    float lo = uKnob.z, hi = uKnob.w;
    if (lo > hi) return base;  // nothing to sort
    int by = uChoice2.x;
    bool flip = uChoice2.y == 1;
    // Read the run: run number (a pixel left alone is a run of its own), key and place, in one float.
    float p[kRakeN];
    float run = 0.0;
    bool before = false;
    for (int k = 0; k < kRakeN; ++k) {
        vec2 q = (across + ((i0 + float(k) + 0.5) * s) * d) / ps;
        bool inside = q.x >= 0.0 && q.y >= 0.0 && q.x <= 1.0 && q.y <= 1.0;
        vec3 c = rakeAt(q, ps);
        float l = rakeLight(c);
        bool on = inside && rakeIn(l, lo, hi);
        if (!on || !before) run += 1.0;
        before = on;
        float key = clamp(rakeKey(c, l, by), 0.0, 1.0);
        if (flip) key = 1.0 - key;
        p[k] = run * 32768.0 + floor(key * 1023.0) * 32.0 + float(k);
    }
    // Batcher's odd-even merge sort for 16, keeping only the comparisons inside the 12 (42).
    RAKE_S(0,1) RAKE_S(2,3) RAKE_S(4,5) RAKE_S(6,7) RAKE_S(8,9) RAKE_S(10,11) RAKE_S(0,2) RAKE_S(1,3)
    RAKE_S(4,6) RAKE_S(5,7) RAKE_S(8,10) RAKE_S(9,11) RAKE_S(1,2) RAKE_S(5,6) RAKE_S(9,10) RAKE_S(0,4)
    RAKE_S(1,5) RAKE_S(2,6) RAKE_S(3,7) RAKE_S(2,4) RAKE_S(3,5) RAKE_S(1,2) RAKE_S(3,4) RAKE_S(5,6)
    RAKE_S(9,10) RAKE_S(0,8) RAKE_S(1,9) RAKE_S(2,10) RAKE_S(3,11) RAKE_S(4,8) RAKE_S(5,9) RAKE_S(6,10)
    RAKE_S(7,11) RAKE_S(2,4) RAKE_S(3,5) RAKE_S(6,8) RAKE_S(7,9) RAKE_S(1,2) RAKE_S(3,4) RAKE_S(5,6)
    RAKE_S(7,8) RAKE_S(9,10)
    float pm = 0.0, pa = -1.0, pb = -1.0;
    for (int k = 0; k < kRakeN; ++k) {
        if (k == m) pm = p[k];
        if (k == m - 1) pa = p[k];
        if (k == m + 1) pb = p[k];
    }
    // The value in this pixel's place, and its neighbour on the side the pixel leans to, smoothed.
    float km = mod(pm, 32.0);
    vec2 qm = (across + ((i0 + km + 0.5) * s) * d) / ps;
    vec3 cm = rakeAt(qm, ps);
    bool inside = qm.x >= 0.0 && qm.y >= 0.0 && qm.x <= 1.0 && qm.y <= 1.0;
    if (!inside || !rakeIn(rakeLight(cm), lo, hi)) return base;  // not sorted: the pixel as it was
    float pn = frac > 0.0 ? pb : pa;
    vec3 result = cm;
    if (pn >= 0.0 && floor(pn / 32768.0) == floor(pm / 32768.0)) {
        vec2 qn = (across + ((i0 + mod(pn, 32.0) + 0.5) * s) * d) / ps;
        result = mix(cm, rakeAt(qn, ps), abs(frac));
    }
    return fadeIn(base, result, amount);
}

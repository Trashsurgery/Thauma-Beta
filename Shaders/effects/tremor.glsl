// Tremor: the last stretch of the picture, a tenth of a second up to a second, is treated as one
// long exposure, the way a time-average hologram records a vibrating drum. Where nothing moved,
// nothing changes. Where something moved, its long exposure shows, cut into rings by how far each
// place swung: a little swing gives one soft band, a lot gives ring after ring closing round it. Still parts, even busy ones, stay exactly the picture. On the bar the rings can bloom,
// and at the top of swell every edge is struck and rings once, even on a still picture.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A orders: uKnob.x, half an order (one soft dark line) to 12 tight rings.
// Knob B window: uKnob.y, 0.1 s (only quick shakes) to 1 s (a whole gesture).
// Knob C colour: uKnob.z, grey fringes to rainbow fringes (red rings wider, blue tighter).
// Knob D floor: uKnob.w, the faintest movement counts, to only clear movement.
// The fifth control, Soften: uDetail, crisp busy rings to broad, calm, gliding rings.
// Knob 6 style: uChoice2.x, dark contour lines on the picture, or bright fringe lines on a
// half-dimmed copy of what moves.
// Knob 7 swell: uKnob2.y, no beat tie, rings blooming on each bar, then every edge struck once a bar.
// 11 reads a pixel. Follows the bar.
// Thauma's own maths (the Bessel sums are the classic published polynomial fits).

float tremorLayer(int ago) {
    int layer = uFastHead - clamp(ago, 0, max(uFastFilled - 1, 0));
    return float(layer - uFastSlices * int(floor(float(layer) / float(uFastSlices))));
}
float tremorLt(vec3 c) { return sqrt(lum(clamp(c, 0.0, 16.0)) + 0.004); }

float tremorJ0(float x) {
    x = abs(x);
    if (x <= 3.0) {
        float y = (x / 3.0) * (x / 3.0);
        return 1.0 + y * (-2.2499997 + y * (1.2656208 + y * (-0.3163866 + y * (0.0444479 + y * (-0.0039444 + y * 0.0002100)))));
    }
    float z = 3.0 / x;
    float f0 = 0.79788456 + z * (-0.00000077 + z * (-0.00552740 + z * (-0.00009512 + z * (0.00137237 + z * (-0.00072805 + z * 0.00014476)))));
    float t0 = x - 0.78539816 + z * (-0.04166397 + z * (-0.00003954 + z * (0.00262573 + z * (-0.00054125 + z * (-0.00029333 + z * 0.00013558)))));
    return f0 * cos(t0) / sqrt(x);
}

float tremorF(float x, float Np) {
    float j = tremorJ0(x);
    float env = min(1.0, sqrt(2.0 / (kHalfTurn * max(x, 1e-4))));
    return max(mix(j * j, (j / env) * (j / env), smoothstep(2.0, 6.0, Np)), 0.08);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    float sf = uDetail;
    vec2 ringTexel = 1.0 / vec2(textureSize(uFast, 0).xy);
    vec2 q = uv + 0.5 * ringTexel;
    // (1) Six moments, and the long exposure: their mean colour.
    float win = mix(0.1, 1.0, uKnob.y);
    int S = clamp(int(win * uFastRate + 0.5), 5, uFastSlices - 1);
    float L[6];
    float mu = 0.0;
    vec3 E = vec3(0.0);
    for (int i = 0; i < 6; ++i) {
        vec3 c = texture(uFast, vec3(q, tremorLayer(int(float(i * S) / 5.0 + 0.5)))).rgb;
        L[i] = tremorLt(c);
        mu += L[i] / 6.0;
        E += max(c, vec3(0.0)) / 6.0;
    }
    // (2) Swing, its floor and the jump guard.
    float var = 0.0;
    for (int i = 0; i < 6; ++i) var += (L[i] - mu) * (L[i] - mu) / 6.0;
    float amp = 2.0 * sqrt(2.0) * sqrt(var);
    float fl = mix(0.01, 0.08, uKnob.w);
    float big = 0.0, sumd = 0.0;
    for (int i = 0; i < 5; ++i) { float dL = abs(L[i] - L[i + 1]); big = max(big, dL); sumd += dL; }
    float jmp = big / (sumd + 1e-4);
    float jf = 1.0 - smoothstep(0.55, 0.8, jmp) * smoothstep(0.08, 0.2, big);
    float aq = max(amp - fl, 0.0) * jf;
    // (3) The edge strength of the newest moment, for the struck shake.
    float dh = (1.0 + 3.0 * sf) * (2.0 / 1080.0);
    vec2 ps = vec2(textureSize(uPicture, 0));
    vec2 dv = dh * vec2(ps.y / ps.x, 1.0);
    float l0 = tremorLayer(0);
    float gx = 0.5 * (tremorLt(texture(uFast, vec3(q + vec2(dv.x, 0.0), l0)).rgb) - tremorLt(texture(uFast, vec3(q - vec2(dv.x, 0.0), l0)).rgb));
    float gy = 0.5 * (tremorLt(texture(uFast, vec3(q + vec2(0.0, dv.y), l0)).rgb) - tremorLt(texture(uFast, vec3(q - vec2(0.0, dv.y), l0)).rgb));
    float G = length(vec2(gx, gy));
    // (4) The bar: bloom on swell's lower half, a struck shake on its upper half.
    float T = uBarSeconds;
    float Tb = T;
    while (Tb < 1.2) Tb *= 2.0;
    float tb = mod((uBarCount + uBarPhase) * T, Tb);
    float pls = smoothstep(0.0, 0.08, tb) * exp(-tb / (0.35 * Tb));
    float sw = uKnob2.y;
    float strike = clamp(2.0 * sw - 1.0, 0.0, 1.0);
    if (strike > 0.0) {
        float shakePx = 3.0 * strike * smoothstep(0.0, 0.08, tb) * exp(-tb / max(0.5, 0.6 * Tb));
        aq += 2.0 * G * (shakePx / 1080.0) / dh;
    }
    float wm = smoothstep(0.0, 0.05, aq);
    // The ring order follows how much each place swung over the window: the swing falls away round
    // a moving thing, so the rings close round it like contour lines on a hologram.
    float m = aq / 0.06;
    float me = m / (1.0 + m / 4.0);
    float N = 0.5 + 11.5 * uKnob.x;
    float Np = N * (1.0 + 0.6 * min(2.0 * sw, 1.0) * pls);
    vec3 rc = mix(vec3(1.0), vec3(0.85, 1.0, 1.2), uKnob.z);
    float xg = kHalfTurn * Np * me;
    // (5) The fringe.
    vec3 F = vec3(tremorF(xg * rc.r, Np), tremorF(xg * rc.g, Np), tremorF(xg * rc.b, Np));
    // (6) No crawling rings.
    float fw = fwidth(xg) / max(uPixelScale, 1e-3);
    float aa = 1.0 - smoothstep(0.35 * kHalfTurn, kHalfTurn, fw * mix(1.0, 3.0, sf));
    vec3 Fe = mix(vec3(0.6), F, aa);
    // (7) Style: the long exposure of what moved, lit and cut by the rings; still parts untouched.
    vec3 lit = max(base, 1.8 * E);
    vec3 full;
    if (uChoice2.x == 0) full = mix(base, lit * Fe, wm);
    else {
        vec3 lines = pow(Fe, vec3(mix(3.0, 1.5, sf)));
        full = mix(base, 0.5 * base + 2.2 * E * lines, wm);
    }
    float top = max(1.0, maxChannel(base));
    if (maxChannel(full) > top) full *= top / maxChannel(full);
    // (8) Compose.
    vec3 res = fadeIn(base, full, a);
    return wm <= 0.0 ? base : res;
}

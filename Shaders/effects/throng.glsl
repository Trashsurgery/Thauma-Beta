// Throng: the picture stays whole at one spot, where the eye rests. Further out it falls into
// crisp pieces that grow with the distance, laid out in rings and sectors round the spot, each
// holding a bit of the picture from about where it sits, shifted, mirrored and at the top turned.
// Nothing is blurred and no lines are drawn. Every few seconds each piece quietly reshuffles; with
// rove on, the resting spot darts about on the bar like a glancing eye.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A focus: uKnob.x, a coin of clear picture to only the far corners touched.
// Knob B crowd: uChoice.y, five piece sizes, 28 sectors down to 9.
// Knob C jumble: uKnob.z, pieces nudged, to shifted and mirrored, to turned any way.
// Knob D pace: uKnob.w, runs the clock uPhase: still to a reshuffle every 0.75 s (big outer
// pieces two or four times slower).
// The fifth control, Fixation: uDetail, the resting place glides left, up, middle, down, right.
// Knob 6 rove: uChoice2.x, never, or a glance every 4, 2 or 1 bars (never faster than 1.5 s).
// Knob 7 seam: uKnob2.y, soft overlapping pieces to hard-cut tiles.
// 1 read inside the spot, 2 to 3 outside, 9 at most. Follows the bar.
// Thauma's own maths.

vec2 throngPlace() {
    float x = 4.0 * clamp(uDetail, 0.0, 1.0);
    vec2 P[5] = vec2[5](vec2(-uAspect / 6.0, 0.0), vec2(0.0, 1.0 / 6.0), vec2(0.0), vec2(0.0, -1.0 / 6.0), vec2(uAspect / 6.0, 0.0));
    int i = int(min(floor(x), 3.0));
    return mix(P[i], P[i + 1], x - float(i));
}

vec2 throngGlance(vec2 Ff, float i) {
    vec2 g = vec2(cellRandom(ivec2(int(i), 1), 0x54485231u), cellRandom(ivec2(int(i), 2), 0x54485231u));
    vec2 G = Ff + vec2((g.x - 0.5) * 0.6 * uAspect, (g.y - 0.5) * 0.5);
    return clamp(G, vec2(-0.38 * uAspect, -0.35), vec2(0.38 * uAspect, 0.35));
}

float throngHash(int k, float idR, float idw, int s, uint which) {
    return cellRandom(ivec2(int(idR) + 4096, int(idw) + 64 * k), 0x54485200u + uint(s) * 8u + which);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) Fixation, and rove on the bar.
    vec2 F = throngPlace();
    int rove = clamp(uChoice2.x, 0, 3);
    // Pace at nothing holds everything still, the roving glance too.
    if (rove > 0 && uKnob.w > 0.0) {
        float K = rove == 1 ? 4.0 : rove == 2 ? 2.0 : 1.0;
        float bs = max(uBarSeconds, 0.05);
        for (int r = 0; r < 4; ++r) if (K * bs < 1.5 && K < 16.0) K *= 2.0;
        float n = 16.0 / K;
        float i = floor(uBarCount / K), ip = mod(i + n - 1.0, n);
        float sb = (mod(uBarCount, K) + uBarPhase) * bs;
        F = mix(throngGlance(F, ip), throngGlance(F, i), smoothstep(0.0, 0.4, sb));
    }
    vec2 d = p - F;
    float e = length(d), th = atan(d.y, d.x);
    // (2) Focus.
    float fe = mix(0.03, 0.8, uKnob.x);
    float w = smoothstep(fe, 1.5 * fe + 0.05, e);
    if (w <= 0.0) return base;
    // (3) Log-polar grid.
    int ci = clamp(uChoice.y, 0, 4);
    float c = ci == 0 ? 0.25 : ci == 1 ? 0.35 : ci == 2 ? 0.5 : ci == 3 ? 0.7 : 1.0;
    float L = log(1.0 + c);
    float M = max(6.0, floor(kTurn / L + 0.5));
    float e0 = 0.084 / c;
    vec2 u = vec2(log(e + e0) / L, th * M / kTurn);
    // (4) Four grids that sum to one, with the seam.
    float ps = 2.0 + 22.0 * uKnob2.y * uKnob2.y;
    vec2 ok[4] = vec2[4](vec2(0.0), vec2(0.5, 0.0), vec2(0.0, 0.5), vec2(0.5));
    float wk[4];
    float ssum = 0.0;
    for (int k = 0; k < 4; ++k) {
        vec2 fr = fract(u - ok[k]) - 0.5;
        float cx = cos(kHalfTurn * fr.x), cy = cos(kHalfTurn * fr.y);
        wk[k] = pow(cx * cx * cy * cy, ps);
        ssum += wk[k];
    }
    // (5) to (7) Reshuffles, jumble, read.
    float rate = (1.0 / 48.0) * extendedReach(uKnob.w, 2.0);
    float j = uKnob.z;
    vec3 jumbled = vec3(0.0);
    for (int k = 0; k < 4; ++k) {
        float wkk = wk[k] / max(ssum, 1e-6);
        if (wkk < 1e-3) continue;
        vec2 q = u - ok[k];
        vec2 id = floor(q);
        vec2 fr0 = q - id - 0.5;
        float idw = id.y - M * floor(id.y / M), idR = id.x;
        float sz = exp((idR + ok[k].x + 0.5) * L) * L;
        float div = sz < 0.12 ? 1.0 : (sz < 0.25 ? 2.0 : 4.0);
        float n = 32.0 / div;
        float ut = uPhase * n + throngHash(k, idR, idw, 0, 7u);
        float st = floor(ut), ft = ut - st;
        int sNew = int(mod(st, n)), sOld = int(mod(st + n - 1.0, n));
        float xf = clamp(0.4 * rate * n, 1e-4, 0.8);
        float mixT = smoothstep(0.0, xf, ft);
        vec3 ck = vec3(0.0);
        for (int z = 0; z < 2; ++z) {
            float wz = z == 0 ? mixT : 1.0 - mixT;
            if (wz < 1e-3) continue;
            int s = z == 0 ? sNew : sOld;
            float h1 = throngHash(k, idR, idw, s + 1, 1u), h2 = throngHash(k, idR, idw, s + 1, 2u);
            vec2 sh = 0.6 * (vec2(throngHash(k, idR, idw, s + 1, 3u), throngHash(k, idR, idw, s + 1, 4u)) - 0.5) * min(2.0 * j, 1.0);
            vec2 fr = fr0;
            if (h2 < 0.5 * smoothstep(0.05, 0.5, j)) fr.y = -fr.y;
            fr = turn(fr, kHalfTurn * (2.0 * h1 - 1.0) * smoothstep(0.5, 1.0, j)) + sh;
            vec2 u2 = id + ok[k] + 0.5 + fr;
            float e2 = max(exp(u2.x * L) - e0, 0.0);
            float th2 = u2.y * kTurn / M;
            ck += wz * mirrored(toUV(F + e2 * vec2(cos(th2), sin(th2))));
        }
        jumbled += wkk * ck;
    }
    // (8) Compose.
    return fadeIn(base, mix(base, jumbled, w), a);
}

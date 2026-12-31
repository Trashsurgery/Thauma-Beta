// Shroud: banks of fog drift slowly across the picture in two layers that slide past each other.
// Where the fog is thick the picture goes soft and pale toward its own colours, and bright lights
// glow through as wide halos. Gaps open and close over seconds to show it sharp again, and
// whatever moves clears the fog round it, leaving a clearing that closes behind it.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A travel: uKnob.x, runs the clock uPhase: banks frozen, to a slow drift, to a steady roll.
// Knob B cover: uKnob.y, a few wisps, to half the frame, to nearly all with small clear windows.
// Knob C banks: uKnob.z, one huge bank, to a few, to many small patches.
// Knob D shine: uKnob.w, dull fog in the scene's average colour, to fog carrying the colours
// beneath it.
// The fifth control, Gaps: uDetail, a soft haze, to soft-edged banks, to clear-cut windows.
// Knob 6 wake: uKnob2.x, movers leave the fog alone, to movers clearing a wide trail.
// The fog is drawn from the newest slow-ring slice (a quarter-size picture, so already soft):
// 25 reads a pixel. Its noise repeats every 32 cells and the drift moves a whole number of
// repeats each time the clock wraps, so it never jumps.
// Thauma's own maths.

// Smooth value noise on a 32-cell loop.
float shroudNoise(vec2 q, uint salt) {
    vec2 i = floor(q);
    vec2 f = q - i;
    vec2 w = f * f * (3.0 - 2.0 * f);
    ivec2 c = ivec2(mod(i, 32.0)), c1 = ivec2(mod(i + 1.0, 32.0));
    float a = cellRandom(c, salt), b = cellRandom(ivec2(c1.x, c.y), salt);
    float d = cellRandom(ivec2(c.x, c1.y), salt), e = cellRandom(c1, salt);
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}

// One layer of fog: three sizes of noise, the finer ones drifting faster, so banks churn as they
// slide (gaps open and close, not only move along). `step` is the drift per clock turn, in cells.
float shroudLayer(vec2 q, vec2 stepv, float t, uint salt) {
    float n = 0.0;
    n += 0.55 * shroudNoise(q + stepv * t, salt);
    n += 0.30 * shroudNoise(2.0 * q + 2.0 * stepv * 2.0 * t + vec2(7.3, 1.9), salt + 1u);
    n += 0.15 * shroudNoise(4.0 * q + 4.0 * stepv * 3.0 * t + vec2(3.1, 5.7), salt + 2u);
    return n;
}

vec3 shroudSlow(vec2 uv) {
    uv = clamp(uv, 0.0, 1.0);
    if (uSlowFilled > 0) return historySlice(uSlow, uSlowSlices, uSlowHead, uv, 0);
    return texture(uPicture, uv).rgb;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) Two layers of fog, 27 degrees apart. Over the clock's wrap at 64 turns each moves a whole
    // number of 32-cell repeats: a cell or so a turn.
    float sc = mix(1.2, 5.0, uKnob.z);
    vec2 q = p * sc + vec2(11.0, 4.0);
    float t = uPhase;
    float fA = shroudLayer(q, vec2(1.0, 0.5), t, 0x5348u);
    float fB = shroudLayer(q * 1.13 + vec2(17.0, 9.0), vec2(1.0, 0.0), t, 0x5352u);
    float f = max(fA, fB);
    float c = mix(0.86, 0.38, uKnob.y);
    float e = mix(0.20, 0.015, uDetail);
    float F = smoothstep(c - e, c + e, f);
    // (2) Wake: whatever moved in the last second and a half clears the fog round it; the
    // clearing closes behind it as the older slice catches up.
    float wake = uKnob2.x;
    if (wake > 0.0 && uSlowFilled > 4) {
        int a1 = clamp(int(round(0.6 * uSlowRate)), 1, uSlowFilled - 1);
        int a2 = clamp(int(round(1.5 * uSlowRate)), 1, uSlowFilled - 1);
        // Measured at two places a little apart, so the clearing is a soft hole round the mover,
        // not its outline; a faint veil always stays.
        float m = 0.0;
        for (int j = 0; j < 2; ++j) {
            vec2 g = clamp(uv + (j == 0 ? 1.0 : -1.0) * vec2(0.012 / uAspect, 0.012), 0.0, 1.0);
            float now = lum(toScreen(historySlice(uSlow, uSlowSlices, uSlowHead, g, 0)));
            m += 0.5 * max(abs(now - lum(toScreen(historySlice(uSlow, uSlowSlices, uSlowHead, g, a1)))),
                           0.7 * abs(now - lum(toScreen(historySlice(uSlow, uSlowSlices, uSlowHead, g, a2)))));
        }
        F *= 1.0 - mix(0.5, 0.85, wake) * smoothstep(mix(0.4, 0.06, wake), mix(0.7, 0.25, wake), m);
    }
    if (F <= 0.001) return base;
    // (3) The soft picture: ten reads of the quarter-size slice on a fixed spiral, wider where the
    // fog is thick.
    float r = mix(0.025, 0.06, F);
    vec3 soft = vec3(0.0);
    for (int i = 0; i < 10; ++i) {
        float rr = r * sqrt((float(i) + 0.5) / 10.0), th = 2.39996 * float(i);
        soft += shroudSlow(uv + rr * vec2(cos(th) / uAspect, sin(th)));
    }
    soft /= 10.0;
    // (4) The scene's own colour (four far reads) and the wide glow round bright lights (six).
    vec3 mean = vec3(0.0), wide = vec3(0.0);
    for (int i = 0; i < 4; ++i) {
        float th = kTurn * (float(i) + 0.5) / 4.0;
        mean += shroudSlow(vec2(0.5) + vec2(0.3 * cos(th), 0.3 * sin(th))) / 4.0;
    }
    for (int i = 0; i < 6; ++i) {
        float th = kTurn * float(i) / 6.0 + 0.4;
        wide += shroudSlow(uv + 0.11 * vec2(cos(th) / uAspect, sin(th))) / 6.0;
    }
    // (5) What the fog looks like: the scene's colour, toward the colours under it with shine,
    // lifted pale (tinted, never plain grey), with halos round bright lights.
    float shine = uKnob.w;
    vec3 tintC = mix(mean, soft, shine);
    float tl = max(lum(tintC), 1e-3);
    vec3 hue = mix(vec3(0.85, 0.9, 1.0), tintC / tl * 0.6 + 0.4, smoothstep(0.0, 0.05, tl) * (0.4 + 0.6 * shine));
    vec3 fog = tintC + 0.10 * F * hue;
    vec3 halo = max(max(wide, soft) - vec3(0.6), vec3(0.0));
    fog += 0.8 * halo * F;
    fog = min(fog, vec3(max(maxChannel(base), maxChannel(wide)) + 0.15));
    // Thicker and thinner inside a bank, never a flat sheet.
    float thick = 0.65 + 0.35 * smoothstep(0.2, 0.8, fA * fB * 2.0);
    vec3 full = mix(base, fog, 0.88 * F * thick);
    return fadeIn(base, full, a);
}

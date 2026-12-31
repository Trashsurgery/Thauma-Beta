// Fetch: an invisible twin made of glass dances beside the performer, a moment late. Only the
// shape of the change is kept (an arm's sweep, a head's turn); slid to the side or flipped across
// the frame and played back up to most of a second late, it becomes a glass body that bends the
// picture behind it, with a fine dark rim and a faint rainbow at its edges. Where nothing moved,
// there is no twin. Cloak turns the same glass on the mover itself, hiding it in a dark shimmer
// of the background.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A stand: uKnob.x, the twin 0.6 of the width to the left, to 0.6 to the right.
// Knob B late: uKnob.y, in step to most of a second behind.
// Knob C warp: uKnob.z, a faint ripple (about 4 px) to a heavy lens (about 69 px).
// Knob D flip: uChoice.w, beside (moves as the performer does) or across (mirrored).
// The fifth control, Rim: uDetail, no outline to a strong dark line, 85%.
// Knob 6 prism: uKnob2.x, clean glass to a strong red and blue split.
// Knob 7 body: uKnob2.y, a thin glass outline to a swollen glass solid.
// Knob 8 span: uKnob2.z, only quick flicks make a body, to slow gestures too.
// Knob 9 cloak: uChoice2.w, off (the glass twin beside), or on (the mover cloaked).
// 20 reads a pixel, about 26 cloaked.
// Thauma's own maths.

int gFtN0, gFtN1;
float gFtO;
bool gFtCloak;

vec2 fetchPlace(vec2 u) {
    if (gFtCloak) return u;
    return uChoice.w == 1 ? vec2(1.0 - u.x + gFtO, u.y) : vec2(u.x - gFtO, u.y);
}
float fetchWin(vec2 s) {
    return smoothstep(-0.03, 0.0, s.x) * smoothstep(1.03, 1.0, s.x) * smoothstep(-0.03, 0.0, s.y) * smoothstep(1.03, 1.0, s.y);
}
float fetchLf(vec3 c) { return sqrt(clamp(lum(c), 0.0, 4.0)); }

// The twin's body at q: only the shape of the change between two moments survives.
float body(vec2 q) {
    vec2 s = fetchPlace(toUV(q));
    float w = fetchWin(s);
    if (w <= 0.0) return 0.0;
    s = clamp(s, 0.0, 1.0);
    float Ln = fetchLf(historySlice(uFast, uFastSlices, uFastHead, s, gFtN0));
    float Lo = fetchLf(historySlice(uFast, uFastSlices, uFastHead, s, gFtN1));
    return w * smoothstep(0.035, 0.115, abs(Ln - Lo));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    int top = uFastFilled - 1;
    if (top < 2) return base;
    vec2 p = toPlane(uv);
    gFtCloak = uChoice2.w == 1;
    // (1) Which two moments.
    float spanS = mix(0.04, 0.3, uKnob2.z);
    float lateS = gFtCloak ? 0.0 : (0.95 - spanS) * uKnob.y;
    int n0 = max(1, int(floor(lateS * uFastRate + 0.5)));
    int sp = max(1, int(floor(spanS * uFastRate + 0.5)));
    gFtN1 = min(n0 + sp, top);
    gFtN0 = min(n0, gFtN1 - 1);
    // (2) Where the twin stands.
    gFtO = 1.2 * (uKnob.x - 0.5);
    // (4) The body's slope, fine and wide.
    const float e1 = 0.006, e2 = 0.024;
    vec2 D1 = vec2(body(p + vec2(e1, 0.0)) - body(p - vec2(e1, 0.0)), body(p + vec2(0.0, e1)) - body(p - vec2(0.0, e1)));
    vec2 D2 = vec2(body(p + vec2(e2, 0.0)) - body(p - vec2(e2, 0.0)), body(p + vec2(0.0, e2)) - body(p - vec2(0.0, e2)));
    vec2 D = mix(D1, D2, 0.8 * uKnob2.y);
    // (5) The bend, with prism.
    float R = 0.004 * pow(16.0, uKnob.z);
    vec2 d = -R * D;  // the full bend; Amount mixes it in straight, so it fades in evenly
    float dl = length(d);
    if (dl > R) d *= R / dl;
    vec3 col = base;
    if (dot(d, d) >= 1e-12) {
        vec2 du = d / vec2(uAspect, 1.0);
        float fr = 0.2 * uKnob2.x;
        col = vec3(mirrored(uv + du * (1.0 - fr)).r, mirrored(uv + du).g, mirrored(uv + du * (1.0 + fr)).b);
    }
    // Cloak: the mover hidden behind a dark shimmer of the empty background.
    if (gFtCloak) {
        float M = body(p);
        if (M > 0.0) {
            float px = 1.0 / float(textureSize(uPicture, 0).y);
            int col8 = int(floor(uv.x * float(textureSize(uPicture, 0).x) / (8.0 * uPixelScale)));
            int step15 = uFrame / 4;
            float off = (2.0 * cellRandom(ivec2(col8, step15), 0x4601u) - 1.0) * max(R, 2.0 * px);
            vec2 bu = clamp(uv + vec2(0.0, off), 0.0, 1.0);
            vec3 b1 = pastAny(bu, 1.0), b2 = pastAny(bu, 2.0), b4 = pastAny(bu, 4.0);
            float d12 = dot(abs(b1 - b2), kLuma), d24 = dot(abs(b2 - b4), kLuma), d14 = dot(abs(b1 - b4), kLuma);
            vec3 bg = d12 <= d24 && d12 <= d14 ? 0.5 * (b1 + b2) : (d24 <= d14 ? 0.5 * (b2 + b4) : 0.5 * (b1 + b4));
            float k4 = float(uFrame) / 15.0;
            int ki = int(floor(k4));
            float h0 = cellRandom(ivec2(col8, ki), 0x4602u) < 0.5 ? 0.7 : 0.85;
            float h1 = cellRandom(ivec2(col8, ki + 1), 0x4602u) < 0.5 ? 0.7 : 0.85;
            float dark = mix(h0, h1, smoothstep(0.7, 1.0, fract(k4)));
            col = mix(col, bg * dark, M);
        }
    }
    // (6) The rim.
    float E = smoothstep(0.15, 0.6, length(D1));
    col *= 1.0 - 0.85 * uDetail * E;
    return fadeIn(base, col, a);
}

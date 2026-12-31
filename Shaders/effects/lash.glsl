// Lash: the picture is held at one edge like the handle of a whip. On the bar a flick sends one
// big loop across the frame, speeding up and getting shorter and taller as it goes, until the far
// edge cracks into a zigzag on the downbeat and settles in a slow dying sway. It only moves the
// picture, with at most a faint shade on the bend.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Amount is how far the picture bends inside the loop; it is never a cross-fade.
// Knob A throw: uKnob.x, a short tight kink to a loop half the frame long.
// Knob B crack: uKnob.y, no snap to a wide zigzag at the far edge on the downbeat.
// Knob C every: uChoice.z, a throw every 1, 2 or 4 bars (at least 1.2 s apart).
// Knob D from: uChoice.w, the handle: left, right, top, bottom, both sides, or top and bottom.
// The fifth control, Ring: uDetail, a clean loop and one flick, to a loop that shudders as it
// travels and a long shudder after the crack (2.5 shakes a second, dying away).
// 1 read a pixel. Follows the bar.
// Thauma's own maths.

float lashS(float x) { return -x * exp(0.5 - 0.5 * x * x); }

// The bend at u (0 at the handle, 1 at the far edge), t seconds into the throw.
float lashBend(float u, float t, float T, float A0, float C) {
    const float k = 0.35;
    float c = pow(max(t, 0.0) / T, 1.8);
    float w = mix(0.04, 0.25, uKnob.x) * (1.0 - k * u) * mix(1.25, 0.75, uKnob.y);  // a harder crack throws a tighter loop
    float A = A0 * (1.0 + k * u);
    float z = (u - c) / w;
    float d = A * lashS(z) * smoothstep(0.0, 0.1, t / T);
    // Ring also makes the loop shudder as it travels: a ripple riding inside the loop.
    if (t <= T) d += uDetail * 0.35 * A * sin(kTurn * 1.5 * z) * exp(-0.5 * z * z) * smoothstep(0.0, 0.1, t / T);
    if (t > T) {
        float tr = mix(0.06, 0.6, uDetail);
        d += uKnob.y * A0 * (1.0 + k) * exp(-(t - T) / tr) * sin(kTurn * 2.5 * (t - T)) * smoothstep(0.7, 1.0, u);
        // Then it settles: a slow sway along the whip, a wave as long as the loop, dying away and gone
        // before the next throw (0.6 swings a second).
        float since = t - T, rest = max(C - T, 0.3);
        float settle = (0.25 + 0.5 * uKnob.y) * A0 * exp(-since / max(0.6, 0.35 * rest)) * (1.0 - smoothstep(0.7 * rest, rest, since));
        d += settle * sin(kTurn * 0.6 * since) * sin(kTurn * u / (4.0 * w)) * u;
    }
    return d;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float tb = uBarCount + uBarPhase;
    // (1) Timing: the throw starts T before each N-bar downbeat so it cracks on the one.
    float N = exp2(float(clamp(uChoice.z, 0, 2)));
    while (N * uBarSeconds < 1.2 && N < 16.0) N *= 2.0;
    float T = 0.6 * uBarSeconds;
    float tn = (N - mod(tb, N)) * uBarSeconds;
    float t = tn <= T ? T - tn : T + mod(tb, N) * uBarSeconds;
    // (2) Handle and axis.
    int from = clamp(uChoice.w, 0, 5);
    bool across = from == 0 || from == 1 || from == 4;  // the loop runs left to right
    vec2 nrm = across ? vec2(0.0, 1.0) : vec2(1.0, 0.0);
    float u0 = across ? uv.x : uv.y;
    float A0 = 0.15;  // the full throw; Amount mixes it in straight, so it fades in evenly
    // (3, 4) The loop and its crack, from one handle or both.
    float d = 0.0, slope = 0.0;
    const float e = 0.004;
    for (int h = 0; h < 2; ++h) {
        bool use = from >= 4 || (h == 0 ? (from == 0 || from == 3) : (from == 1 || from == 2));
        if (!use) continue;
        float u = h == 0 ? u0 : 1.0 - u0;
        float b = lashBend(u, t, T, A0, N * uBarSeconds);
        d += b;
        slope = max(slope, abs(lashBend(u + e, t, T, A0, N * uBarSeconds) - b) / e);
    }
    // (5) Read.
    vec3 col = mirrored(toUV(p + nrm * d));
    // (6) Shade on the bend.
    col *= 1.0 - 0.15 * clamp(slope * 0.5, 0.0, 1.0);
    return fadeIn(base, col, a);
}

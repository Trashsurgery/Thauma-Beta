// Glance: the frame goes grey, except a coin of vivid colour where an invisible eye is looking. The
// eye hops about the frame, on its own pace or on the beat, wandering a little round each point
// while it rests, and every place it leaves keeps the colour it had when the eye was last there,
// slowly greying with age. Shapes and brightness are always live: only colour is remembered.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A coin: uKnob.x, the eye sees most of the frame, to a coin a twelfth of the frame.
// Knob B memory: uKnob.y, colour lingers about a second, to 16 s.
// Knob C drain: uKnob.z, old colour stays full, to old colour going grey.
// Knob D pace: uKnob.w, runs the clock uPhase: the eye holds still, to a hop a second (on the
// beat: a hop every 4, 2 or 1 beats, never under half a second).
// The fifth control, Thirds: uDetail, the eye lands anywhere, to almost always on a thirds point.
// Knob 6 sync: uChoice2.x, free hops or hops on the beat.
// Lightness is always the live picture's, so it cannot add a flash. 3 to 5 reads a pixel.
// Follows the bar.
// Thauma's own maths.

vec2 glanceFix(float j) {
    int ji = int(mod(j, 4096.0));
    vec2 r = vec2(cellRandom(ivec2(ji, 1), 0x47A3u), cellRandom(ivec2(ji, 2), 0x47A3u));
    vec2 q = vec2(0.08, 0.10) + vec2(0.84, 0.80) * r;
    vec2 t = vec2(q.x < 0.5 ? 1.0 / 3.0 : 2.0 / 3.0, q.y < 0.5 ? 1.0 / 3.0 : 2.0 / 3.0);
    return toPlane(mix(q, t, 0.8 * uDetail));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    // (1) Sizes and times.
    float rho = mix(0.42, 0.04, uKnob.x);
    float mem = 1.0 + 15.0 * uKnob.y * uKnob.y;
    float reach = uSlowRate > 0.0 ? float(uSlowSlices - 1) / uSlowRate : 16.0;
    float cap = min(mem * (0.5 + 0.5 * softNoise(2.2 * p + 7.0, 0x47A3u)), 0.97 * reach);
    float pace = uKnob.w;
    float k, f, T;
    if (uChoice2.x == 1) {
        float beat = 0.25 * max(uBarSeconds, 0.05);
        float K = pace < 1.0 / 3.0 ? 4.0 : pace < 2.0 / 3.0 ? 2.0 : 1.0;
        while (K * beat < 0.5 && K < 64.0) K *= 2.0;
        T = K * beat;
        float x = (uBarCount * 4.0 + uBarPhase * 4.0) / K;
        k = floor(x); f = x - k;
        if (pace <= 0.0) { k = 0.0; f = 1.0; }
        k += 2048.0;  // the beat's own path of fixations, so switching sync moves the eye elsewhere
    } else {
        T = 1.0 / max(pace, 1.0 / 16.0);
        float x = uPhase * 128.0;
        k = floor(x); f = x - k;
    }
    float J = min(0.06 / T, 0.25);
    // (4) Colour age of this place: oldest fixations first, newer ones override.
    float age = cap;
    vec2 prevF = glanceFix(k - 21.0);
    for (int i = 20; i >= 0; --i) {
        float n = k - float(i);
        vec2 Fn = glanceFix(n);
        vec2 d = Fn - prevF;
        float dd = max(dot(d, d), 1e-8);
        float s = clamp(dot(p - prevF, d) / dd, 0.0, 1.0);
        float dl = length(p - prevF - s * d);
        float passed = i == 0 ? step(s, smoothstep(0.0, J, f)) : 1.0;
        float ws = (1.0 - smoothstep(0.15 * rho, 0.30 * rho, dl)) * passed;
        if (ws > 0.5) age = min(cap, (float(i) + f - J * s) * T);
        if (i > 0) {
            float wd = 1.0 - smoothstep(0.85 * rho, 1.15 * rho, length(p - Fn));
            if (wd > 0.5) age = min(cap, (float(i) - 1.0 + f) * T);
        }
        prevF = Fn;
    }
    // (6) Remembered colour, greying with age; lightness stays live.
    vec3 pc = pastAny(uv, age);
    vec3 labP = linearToLab(max(pc, vec3(0.0)));
    vec3 labL = linearToLab(max(base, vec3(0.0)));
    vec2 abP = labP.yz * min(1.0, (labL.x + 0.02) / (labP.x + 0.02));
    abP *= 1.0 - 0.95 * uKnob.z * smoothstep(0.15, 1.0, age / mem);
    // (7) The current coin.
    // While it rests the eye wanders a little round its point, as a gaze does, at the pace knob's
    // speed (still when the pace is at zero).
    float wa = kTurn * 128.0 * uPhase;  // whole turns as the clock wraps, so it never jumps
    vec2 wander = 0.55 * rho * vec2(sin(wa), sin(1.375 * wa + 1.0));
    float wC = (1.0 - smoothstep(0.85 * rho, 1.15 * rho, length(p - glanceFix(k) - wander))) * smoothstep(J, min(J + 0.3 / T, 1.0), f);
    vec2 ab = mix(abP, 1.35 * labL.yz, wC);  // what the eye looks at is vivid
    vec3 full = max(labToLinear(vec3(labL.x, ab)), vec3(0.0));
    return fadeIn(base, full, a);
}

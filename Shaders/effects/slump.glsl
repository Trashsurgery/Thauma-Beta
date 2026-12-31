// Slump: on the bar a still copy of the picture, taken at that moment, slides down off the screen
// in tall uneven strips like wet paint running off a sheet, uncovering the moving picture
// underneath. The strips start falling at different moments and speed up as they go, and the
// sheet always clears before the next one comes. At the top of drip each strip leaves a wet streak
// of its own colour that fades.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A columns: uKnob.x, 6 fat slabs to 48 thin strips.
// Knob B ragged: uKnob.y, one straight edge falls, to wildly staggered strips.
// Knob C fall: uKnob.z, a quick 1-second slide to an ooze filling 90% of the wait.
// Knob D every: uChoice.w, a sheet every 1, 2 or 4 bars (at least 1.2 s, at most 12 s), or stream:
// each sheet taken as the last clears (look format 19 keeps an older look's choice).
// The fifth control, Shade: uDetail, the sheet as it was, to clearly dimmer and blue-grey.
// Knob 6 drip: uKnob2.x, rigid slabs, to strips running like syrup and leaving wet streaks.
// 2 reads a pixel, 3 in a streak. Follows the bar.
// Thauma's own maths.

// Which slow-ring slice holds each beat (Engine::noteBeatSlices), as in Daub.
uniform int uBeatSlice[64];

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0 || uSlowFilled <= 0) return live;
    float tb = uBarCount + uBarPhase;
    float yt = 1.0 - uv.y;
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    // (1) The cycle.
    // Stream (the fourth choice, 1.1, set B ranges): a new sheet is taken the moment the last one
    // clears, so it falls without end; the fall knob sets how many bars each sheet takes (1, 2 or 4).
    bool stream = uChoice.w >= 3;
    float N = exp2(float(stream ? (uKnob.z < 1.0 / 3.0 ? 0 : (uKnob.z < 2.0 / 3.0 ? 1 : 2)) : clamp(uChoice.w, 0, 2)));
    while (N * uBarSeconds < 1.2 && N < 16.0) N *= 2.0;
    while (N * uBarSeconds > 12.0 && N > 1.0) N *= 0.5;
    float m = floor(tb / N);
    float t = mod(tb, N) * uBarSeconds;
    float C = N * uBarSeconds;
    // (2) The held sheet: the picture at the melt's first beat.
    int Lm = uBeatSlice[int(4.0 * N * m) & 63];
    if (Lm < 0) return live;
    Lm = min(Lm, uSlowSlices - 1);
    // (3) Fall time; (4) strips.
    float Tf = stream ? 0.98 * C : mix(1.0, 0.9 * C, uKnob.z);
    float n = floor(6.0 * pow(8.0, uKnob.x) + 0.5);
    float k = floor(uv.x * n);
    float dmax = 0.35 * Tf * uKnob.y;
    float dk = dmax * softNoise(vec2(0.35 * k, 7.0 * m), 0x5201u);
    // (5) The drop.
    float gk = 1.08 / ((Tf - dmax) * (Tf - dmax));
    float drop = gk * max(t - dk, 0.0) * max(t - dk, 0.0);
    // (6) Drip.
    float drip = uKnob2.x;
    float ys = (yt - drop) / (1.0 + drip * drop);
    // (7) What the pixel shows.
    float alpha = smoothstep(0.0, 0.17, t);
    vec3 under = live;
    // Lift to A: a wet streak of the sheet's own colour where a strip has passed, fading.
    float streak = clamp(2.0 * drip - 1.0, 0.0, 1.0);
    if (streak > 0.0 && yt < drop) {
        float passed = dk + sqrt(max(yt, 0.0) / gk);
        float age = t - passed;
        float tau = mix(1.0, 3.0, streak);
        float s = 0.35 * streak * exp(-max(age, 0.0) / tau) * (1.0 - smoothstep(0.8 * C, C, t));
        vec3 stain = texture(uSlow, vec3(uv.x, uv.y, float(Lm))).rgb;
        under = mix(live, stain * 0.8, s);
    }
    float onSheet = (ys >= 0.0 && ys <= 1.0 && yt >= drop) ? 1.0 : 0.0;
    vec3 full = under;
    if (onSheet > 0.0) {
        vec3 held = texture(uSlow, vec3(uv.x, 1.0 - ys, float(Lm))).rgb;
        // (8) Shade and the edge.
        held = mix(held, held * vec3(0.88, 0.95, 1.08) * 0.6, uDetail);
        if (drop > 0.0) held *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 3.5 * px, yt - drop));
        full = mix(under, held, alpha);
    }
    return fadeIn(live, full, a);
}

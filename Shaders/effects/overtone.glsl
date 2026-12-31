// Overtone: the picture rebuilt from only its lowest few waves, in its own soft colours. With few
// waves it is a handful of huge soft ripples; turn partials up and finer waves add in, with
// rippling fringes along every edge, until the picture is nearly back. Sweep builds it up out of
// waves and melts it back by itself.
// The inputs are listed at the top of shaders/effects/common.glsl. The waves are worked out by
// the engine before this runs (engine_effects.cpp, runOvertone: the frequency step the loop
// stages use, at 256 by 256, on a softened copy) and arrive as uExtra.
// Knob A sweep: uKnob.x, runs the clock the engine reads: held, to a build and melt every 4 s.
// Knob B partials: uKnob.y, the bottom half one wave to twelve; the top half climbs back to the
// picture.
// Knob C scatter: uKnob.z, the finer waves slid sideways (engine side).
// Knob D ring: uKnob.w, a soft melt to hard echoes along edges (engine side).
// The fifth control, Lean: uDetail, level bars, an even melt, upright bars (engine side).
// 4 reads a pixel (the waves read smoothly back up) and one of the picture.
// Thauma's own maths.

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec3 waves = max(smoothRead(uExtra, uv), vec3(0.0));
    // Over the top half of partials the waves give way to the picture itself.
    float back = smoothstep(0.5, 1.0, uKnob.y);
    vec3 full = mix(waves, base, back);
    // Edge (knob 6, knobs set A, 15 Nov 2026): the waves rebuild only the broad shapes, so it is soft
    // everywhere. Toward the right the picture's own fine detail (the picture less a soft copy of it,
    // three pixels across) is laid back over the ripples, up to twice over at the end, so
    // edges come back sharp through the waves; toward the left its outlines are drawn in light, in the
    // picture's own colours made vivid. All soft in the middle, as before. Four reads more.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float t = abs(uKnob2.x - 0.5) * 2.0;
        vec2 px = 1.5 * uPixelScale / vec2(textureSize(uPicture, 0));
        vec3 l = texture(uPicture, uv - vec2(px.x, 0.0)).rgb, r = texture(uPicture, uv + vec2(px.x, 0.0)).rgb;
        vec3 d = texture(uPicture, uv - vec2(0.0, px.y)).rgb, u = texture(uPicture, uv + vec2(0.0, px.y)).rgb;
        if (uKnob2.x > 0.5) {
            vec3 soft = 0.2 * (base + l + r + d + u);
            full = max(full + (base - soft) * 2.0 * t, vec3(0.0));
        } else {
            float gx = lum(r) - lum(l), gy = lum(u) - lum(d);
            float edge = clamp(2.5 * length(vec2(gx, gy)), 0.0, 1.0);
            vec3 vivid = min(base / max(maxChannel(base), 0.02), vec3(1.0));
            full += mix(vec3(1.0), vivid, 0.6) * edge * t;
        }
    }
    full = min(full, vec3(max(maxChannel(base), 1.0)));
    return fadeIn(base, full, a);
}

// Curdle (Colour): like colours drift towards each other and clump, leaving thin seams between the
// clumps, the way milk curdles: over seconds the picture separates into curds of one colour that
// keep its layout only roughly. The kept picture holds where each pixel reads the picture from (red
// and green, an offset in kept pixels). Each frame a pixel looks at the colour it now shows and at
// eight neighbours round it at the reach, and its offset moves towards the one most like it and
// away from the one least like it; the offsets are smoothed a little with their neighbours (a
// 1080-line picture's kept pixel away, whatever the size), so the field never shears into noise, and
// they fall back towards nothing over the hold time, the leak,
// so a change of scene or switching it off lets the picture un-curdle. Shown as the picture read
// through the offsets, darkened where pixels have pulled apart (the seams). The pull and the
// smoothing are a pace a second (as much each 60th), so it curdles the same at any frame rate.
// Knob A speed (0.02 to 0.3 kept pixels a frame at 60 a second), knob B reach (1 to 6 kept pixels,
// never under one), knob C hold (2 to 30 s), knob D seam. Thauma's own (invented 25 Oct 2026): a segregation model, each pixel drifting towards the
// neighbour most like itself, run as an offset field that builds up.

#define kCurdleMost (20.0 * exp2((uDetail - 0.5) * 2.0))  // the furthest a pixel reads from, in a 1080-line picture's kept pixels

vec3 curdleColour(vec2 uv) { return toScreen(texture(uBlur0, uv).rgb); }

vec4 keepStart(vec2 uv) { return vec4(0.0); }

vec4 keepStep(vec2 uv) {
    vec2 t = uKeepTexel;
    vec2 d = texture(uKeep, uv).rg;
    vec2 at = uv + d * t;
    vec3 me = curdleColour(at);
    // In a 1080-line picture's kept pixels, and never under one kept pixel: on a small picture
    // closer neighbours read the same colour, and nothing curdles (memory-second-4).
    float reach = max(mix(1.0, 6.0, uKnob.y) * uPixelScale, 1.0);
    float best = 9.0, worst = -1.0;
    vec2 toBest = vec2(0.0), toWorst = vec2(0.0);
    for (int i = 0; i < 8; ++i) {
        vec2 dir = vec2(cos(float(i) * 0.785398163), sin(float(i) * 0.785398163));
        vec3 c = curdleColour(at + reach * dir * t);
        vec3 g = c - me;
        float gap = dot(g, g);
        if (gap < best) {
            best = gap;
            toBest = dir;
        }
        if (gap > worst) {
            worst = gap;
            toWorst = dir;
        }
    }
    float frames = 60.0 * uKeepDt;  // this frame as 60ths of a second: the pull and the smoothing are a pace a second (fps-1)
    vec2 v = (toBest - 0.5 * toWorst) * mix(0.02, 0.3, uKnob.x) * uPixelScale * frames * step(1e-5, worst);  // a flat patch: no pull
    // Knob 6 Swirl (effect upgrades train H, 13 Nov 2026): the like colours stir as they gather.
    // The pull turned up to a quarter turn to one side (left) or the other (right), so the curds
    // spiral in instead of drawing straight together; straight in the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float a = (uKnob2.x - 0.5) * kHalfTurn * 0.5;
        v = vec2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a));
    }
    // Smoothed with its four neighbours a 1080-line picture's kept pixel away (nearer than a kept
    // pixel on a small picture, so the field is as sharp there), a fifth of the way each 60th.
    vec2 n = t * uPixelScale;
    vec2 around = 0.25 * (texture(uKeep, uv + vec2(n.x, 0.0)).rg + texture(uKeep, uv - vec2(n.x, 0.0)).rg +
                          texture(uKeep, uv + vec2(0.0, n.y)).rg + texture(uKeep, uv - vec2(0.0, n.y)).rg);
    d = mix(d, around, min(0.2 * frames, 1.0)) + v;
    d *= 1.0 - uKeepDt / mix(2.0, 30.0, uKnob.z);  // the leak: it falls back
    float len = length(d);
    if (len > kCurdleMost * uPixelScale) d *= kCurdleMost * uPixelScale / len;
    return vec4(d, 0.0, 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 t = uKeepTexel;
    vec2 d = texture(uKeep, uv).rg;
    vec2 at = uv + d * t;
    vec3 c = texture(uPicture, at).rgb;
    // The seams: where the offsets spread apart, the pixels either side read from further away.
    float spread = 0.5 * (texture(uKeep, uv + vec2(t.x, 0.0)).r - texture(uKeep, uv - vec2(t.x, 0.0)).r +
                          texture(uKeep, uv + vec2(0.0, t.y)).g - texture(uKeep, uv - vec2(0.0, t.y)).g);
    c *= 1.0 - 0.8 * uKnob.w * smoothstep(0.0, 0.5, spread);
    return fadeIn(base, c, uAmount);
}

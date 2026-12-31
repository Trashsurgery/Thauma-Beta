// Terrace (posterize): each colour falls onto a few flat levels. Knob A the number of levels
// (2 to 16, at full amount), knob B dither: a fixed 4 by 4 pattern that softens the steps. The
// pattern is fixed to the screen, so it never shimmers on a still picture. The amount drives the
// level count itself: at full the knob's count, at a middle amount about twice as many, at 10%
// about ten times as many (steps a tenth as tall), blended between neighbouring whole counts so
// the amount turns smoothly and black and white stay where they are. The pattern is pattern4
// (effects/common.glsl).
// Knobs 6 to 9 (knobs set A, 15 Nov 2026), each the old picture at its middle, to the bit: outline
// (ink lines between the levels, a screen print), palette (the levels painted in a palette of their
// own), channels (red, green and blue stepped apart for colour fringes, or the lightness alone) and
// smooth (rounded glossy terraces, or bevelled ones). Thauma's own maths.

// The level a lightness falls on, undithered, for the outline and the bevel (screen light, 0..1).
float terraceLevel(vec2 uv, float steps, float bias) {
    return floor(toScreen(vec3(lum(texture(uPicture, uv).rgb))).x * steps + 0.5 + bias);
}

// A rounded step (Smooth to the right): the staircase x - sin(2 pi x) / (2 pi), flat on each level and
// steepest halfway between, mixed in from the hard step by `t`.
vec3 terraceStep(vec3 x, float t) {
    vec3 hard = floor(x + 0.5);
    if (t <= 0.0) return hard;
    vec3 soft = x - sin(kTurn * x) / kTurn;
    return mix(hard, soft, t);
}

// Palette (knob 7): the levels painted by their lightness l (screen light, 0..1).
vec3 terracePalette(float l, int which) {
    l = clamp(l, 0.0, 1.0);
    if (which == 0) {  // heat: black, red, orange, yellow, white
        return clamp(vec3(3.0 * l, 3.0 * l - 1.0, 3.0 * l - 2.0), 0.0, 1.0);
    }
    if (which == 1) {  // neon: each level its own vivid hue, lit by its level
        float hue = kTurn * fract(l * 2.618);
        return clamp(toScreen(labToLinear(vec3(mix(0.35, 0.92, l), 0.2 * cos(hue), 0.2 * sin(hue)))), 0.0, 1.0);
    }
    if (which == 3) {  // duotone: deep blue to warm cream
        return mix(vec3(0.08, 0.1, 0.32), vec3(1.0, 0.88, 0.62), l);
    }
    // ice: black, deep blue, cyan, white
    return clamp(vec3(3.0 * l - 2.0, 2.0 * l - 0.6, 1.6 * l), 0.0, 1.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float wanted = float(1 + uChoice.x);        // steps between levels at full amount (levels - 1)
    float steps = wanted / max(uAmount, 0.02);  // more, finer steps at a lower amount
    float s0 = floor(steps), f = steps - s0;
    // A dither cell is sized in pixels of a 1080-line picture, so it keeps its size against the
    // picture, and is never under one real pixel (below that the pattern broke up and darkened).
    float cellPx = max(1.0, exp2((uKnob.z - 0.5) * 6.0) * uPixelScale);
    float d = (pattern4(floor(gl_FragCoord.xy / cellPx)) - 0.5) * uKnob.y + (uKnob.w - 0.5);
    vec3 s = toScreen(base);
    bool plain = abs(uKnob2.x - 0.5) <= 1e-4 && uChoice2.y == 2 && abs(uKnob2.z - 0.5) <= 1e-4 && abs(uKnob2.w - 0.5) <= 1e-4;
    if (plain) {
        vec3 a = floor(s * s0 + 0.5 + d) / s0;
        vec3 b = floor(s * (s0 + 1.0) + 0.5 + d) / (s0 + 1.0);
        // Light past white is put back on top of the levels, so a hot light stays hot.
        return fromScreen(clamp(mix(a, b, f), 0.0, 1.0)) + max(base - 1.0, vec3(0.0));
    }

    // Channels (knob 8): to the right red and blue are read up to four pixels either side and their
    // steps set a third of a step apart, so colour fringes run along the steps like a print out of
    // register; to the left only the lightness is stepped and the colours keep their smooth hues.
    vec3 dd = vec3(d);
    float chan = (uKnob2.z - 0.5) * 2.0;
    if (chan > 0.0) {
        vec2 o = vec2(4.0 * chan * uPixelScale / float(textureSize(uPicture, 0).x), 0.0);
        s.r = toScreen(texture(uPicture, uv + o).rgb).r;
        s.b = toScreen(texture(uPicture, uv - o).rgb).b;
        dd += vec3(1.0, 0.0, -1.0) * chan / 3.0;
    }
    float round_ = max(uKnob2.w - 0.5, 0.0) * 2.0;
    vec3 q = mix(terraceStep(s * s0 + dd, round_) / s0, terraceStep(s * (s0 + 1.0) + dd, round_) / (s0 + 1.0), f);
    vec3 full = fromScreen(clamp(q, 0.0, 1.0));
    if (chan < 0.0) {
        vec3 lab = linearToLab(base);
        float l = clamp(lab.x, 0.0, 1.0);
        float lq = mix(floor(l * s0 + 0.5 + d) / s0, floor(l * (s0 + 1.0) + 0.5 + d) / (s0 + 1.0), f);
        full = mix(full, labToLinear(vec3(clamp(lq, 0.0, 1.0), lab.yz)), -chan);
    }
    if (uChoice2.y != 2) full = fromScreen(terracePalette(toScreen(vec3(lum(full))).x, uChoice2.y));

    // Outline (knob 6) and the bevel (Smooth to the left) read the undithered level two pixels
    // away each way: a line wherever a neighbour sits on another level, and the bevel lit from
    // the top left by which way the levels climb.
    float outline = (uKnob2.x - 0.5) * 2.0, bevel = max(0.5 - uKnob2.w, 0.0) * 2.0;
    if (abs(outline) > 0.0 || bevel > 0.0) {
        vec2 px = 2.0 * uPixelScale / vec2(textureSize(uPicture, 0));
        float bias = uKnob.w - 0.5, n = max(s0, 1.0);
        float c = terraceLevel(uv, n, bias);
        float l = terraceLevel(uv - vec2(px.x, 0.0), n, bias), r = terraceLevel(uv + vec2(px.x, 0.0), n, bias);
        float dn = terraceLevel(uv - vec2(0.0, px.y), n, bias), up = terraceLevel(uv + vec2(0.0, px.y), n, bias);
        float line = clamp(abs(c - l) + abs(c - r) + abs(c - dn) + abs(c - up), 0.0, 1.0);
        if (outline > 0.0) full *= 1.0 - 0.92 * outline * line;
        if (outline < 0.0) full += vec3(0.9) * -outline * line;
        if (bevel > 0.0) {
            // Climbing toward the light (left and up) lights the step's edge, away shades it.
            float lit = clamp((l - r) * 0.7 + (up - dn) * 0.7, -1.0, 1.0);
            full *= 1.0 + 0.6 * bevel * lit;
        }
    }
    return max(full, vec3(0.0)) + max(base - 1.0, vec3(0.0));
}

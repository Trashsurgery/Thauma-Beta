// Strata (threshold palette, in the spirit of the old analogue colourisers): the picture's
// brightness is cut into a few bands and each band painted one colour from a wheel of hues.
// Knob A how many bands (2 to 8), knob B how soft the steps between them are, knob C which hue
// the wheel starts on, knob D how fast the colours walk through the bands (its own clock).
// Knobs 6 to 9 (knobs set A, 15 Nov 2026): lines, breathe, palette and source, each the old picture
// at its middle.
// The soft banding follows level_of and palette_at in rasterwarp's colorize.wgsl
// (https://github.com/rommix0/rasterwarp), MIT, Copyright (c) 2026 Anthony C. Bartman. Changed for
// Thauma: even steps, a palette of hues instead of a list, the walk on the effect's clock.
float strataLevel(float g, float levels, float width) {
    float x = 0.0;
    for (int k = 1; k < 8; ++k) {
        if (float(k) >= levels) break;
        float th = float(k) / levels;
        x += width > 0.0 ? smoothstep(th - 0.5 * width, th + 0.5 * width, g) : step(th, g);
    }
    return x;
}

vec3 strataColour(float band, float levels) {
    float hue = kTurn * (uKnob.z + band / levels * (2.0 * uDetail));
    float light = mix(0.35, 0.85, band / max(levels - 1.0, 1.0));
    // Palette (knob 8, knobs set A, 15 Nov 2026): the wheel of hues in the middle, as before; fire
    // and ice ramps (turned round by Hue) and neon to its left and right, and two colours opposite on
    // the wheel taking the bands in turn at the far right. Palette Spread spreads the neon's hues.
    if (uChoice2.z != 2) {
        float u = band / max(levels - 1.0, 1.0);
        if (uChoice2.z == 0 || uChoice2.z == 1) {
            vec3 ramp = uChoice2.z == 0 ? clamp(vec3(2.4 * u + 0.25, 2.2 * u - 0.45, 2.6 * u - 1.6), 0.0, 1.0)
                                         : clamp(vec3(2.4 * u - 1.4, 1.6 * u - 0.15, 0.3 + 0.9 * u), 0.0, 1.0);
            return turnHue(max(fromScreen(ramp), vec3(0.0)), kTurn * uKnob.z);
        }
        if (uChoice2.z == 3) hue = kTurn * (uKnob.z + band * 0.38 * (2.0 * uDetail + 0.5));
        else hue = kTurn * (uKnob.z + 0.5 * mod(band, 2.0));
        float chroma = uChoice2.z == 3 ? 0.24 : 0.18;
        if (uChoice2.z == 3) light = mix(0.62, 0.86, u);
        return max(labToLinear(vec3(light, chroma * cos(hue), chroma * sin(hue))), vec3(0.0));
    }
    vec3 lab = vec3(light, 0.16 * cos(hue), 0.16 * sin(hue));
    return max(labToLinear(lab), vec3(0.0));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float levels = 2.0 + float(uChoice.x);
    float g = toScreen(vec3(dot(vec3(0.2126, 0.7152, 0.0722), max(base, vec3(0.0))))).r;
    // Source (knob 9, knobs set A, 15 Nov 2026): what the bands are cut from. The brightness in the
    // middle, as before; toward the right how much the picture moved over the last fifth of a second
    // (the fast history, which Strata then records: Engine's effectReadsPast), so only moving things
    // climb the bands; toward the left the hue, so the bands follow the colour wheel round (greys
    // keep their brightness).
    if (abs(uKnob2.w - 0.5) > 1e-4) {
        float t = abs(uKnob2.w - 0.5) * 2.0;
        if (uKnob2.w > 0.5) {
            vec2 nowThen = historyLumNowThen(uv, 0.2);
            float moved = clamp(abs(toScreen(vec3(nowThen.x)).x - toScreen(vec3(nowThen.y)).x) * 4.0, 0.0, 1.0);
            g = mix(g, moved, t);
        } else {
            vec3 lab = linearToLab(base);
            float hue = fract(atan(lab.z, lab.y) / kTurn + 1.0);
            g = mix(g, hue, t * smoothstep(0.02, 0.08, length(lab.yz)));
        }
    }
    // Breathe (knob 7): the band edges sway on Strata's own clock, half a sway for each band the
    // colours walk (so Speed and tempo sync carry it). Toward the right as waves running across the
    // screen, toward the left all together; up to a third of a band at the ends. Still in the middle.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        float t = abs(uKnob2.y - 0.5) * 2.0;
        vec2 p = toPlane(uv);
        float wave = uKnob2.y > 0.5 ? sin(kTurn * (1.2 * p.x + 0.7 * p.y) - kHalfTurn * uPhase) : cos(kHalfTurn * uPhase);
        g += wave * t / (3.0 * levels);
    }
    float level = strataLevel(g, levels, 0.2 * uKnob.y);
    float c = level + uPhase;
    float i0 = floor(c);
    float a = mod(i0, levels), b = mod(i0 + 1.0, levels);
    vec3 full = mix(strataColour(a, levels), strataColour(b, levels), c - i0);
    // Lines (knob 6): a contour line along every band edge, like a map, about a pixel and a half
    // wide: dark ink toward the right, light toward the left. None in the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float t = abs(uKnob2.x - 0.5) * 2.0;
        float fw = fwidth(level);
        float edge = fw > 1e-4 ? 1.0 - smoothstep(0.6, 1.2, abs(fract(level) - 0.5) / fw) : 0.0;
        full = uKnob2.x > 0.5 ? full * (1.0 - 0.92 * t * edge) : full + vec3(0.9) * t * edge;
    }
    return fadeIn(base, full, uAmount);
}

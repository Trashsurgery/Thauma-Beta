// Diffract (diffraction glasses): every light seen through a diffraction grating. Each bright
// place throws copies of itself to its sides in rows, split into a spectrum: the first order bright,
// the second fainter and twice as far, red furthest out and violet nearest, as the grating sends
// longer waves at wider angles. The rows run along one axis, two (across and up) or four (every 45
// degrees), turned a little off the pixel grid. Dark parts get nothing; the picture itself stays as
// it was under the added light. The lights come from the blur's half-size picture, so a light a
// pixel wide still throws its copies. Knob A spread (the first order 0.02 to 0.12 screen heights
// out for red), knob B threshold (the lightness a light must pass, 0.15 to 0.8 on the screen's
// scale), knob C axes (one, two, four), knob D orders (one, two; four axes keep to one). The amount
// fades it in. Thauma's own maths (the grating equation: each order's angle grows with the
// wavelength).
const int kDiffractWaves = 5;
#define kDiffractTilt (0.2 + (uDetail - 0.5) * kHalfTurn)  // the axes' turn off the pixel grid, radians

// The five wavelengths' colours, violet (w 0) to red (w 1), which together add up to white.
vec3 diffractColour(int k) {
    const vec3 kWaves[kDiffractWaves] = vec3[kDiffractWaves](vec3(0.55, 0.0, 1.0), vec3(0.0, 0.45, 1.0), vec3(0.05, 1.0, 0.25),
                                                             vec3(1.0, 0.8, 0.0), vec3(1.0, 0.05, 0.0));
    const vec3 kSum = vec3(2.6, 2.3, 2.25);
    return kWaves[k] / kSum;
}

// What of the colour at `uv` is bright enough to diffract: the part of its lightness (on the
// screen's scale) past the threshold, keeping its colour. Past the frame the light goes on as
// the frame's edge, so a light leaving the picture keeps its copies.
vec3 diffractLight(vec2 uv, float level) {
    vec3 c = max(texture(uBlur0, clamp(uv, 0.0, 1.0)).rgb, vec3(0.0));
    float l = lum(c);
    float shown = pow(l, 1.0 / 2.2);
    return c * (max(shown - level, 0.0) / max(shown, 1e-4)) * 2.0;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float spread = mix(0.02, 0.12, uKnob.x);  // screen heights, the first order's red
    float level = mix(0.15, 0.8, uKnob.y);
    int axes = uChoice.z == 0 ? 1 : (uChoice.z == 1 ? 2 : 4);
    // Four axes keep to the first order: two orders on four axes would read 80 times a pixel.
    int orders = uChoice.w == 0 || axes == 4 ? 1 : 2;
    float share = 1.0 / float(axes);
    vec3 added = vec3(0.0);
    // Fixed loop counts with skips inside: a count that follows a knob stops the loops being laid
    // out in full.
    for (int a = 0; a < 4; ++a) {
        if (a >= axes) continue;
        float t = kDiffractTilt + float(a) * (axes == 2 ? 0.25 * kTurn : 0.125 * kTurn);
        vec2 dir = vec2(cos(t), sin(t)) / vec2(uAspect, 1.0);
        for (int m = 1; m <= 2; ++m) {
            if (m > orders) continue;
            float strength = (m == 1 ? 0.5 : 0.18) * share;
            for (int k = 0; k < kDiffractWaves; ++k) {
                float w = float(k) / float(kDiffractWaves - 1);
                // This pixel sees the copy thrown by a light this far back along the axis, each side.
                vec2 off = dir * (float(m) * mix(0.4, 1.0, w) * spread);
                vec3 lit = diffractLight(uv - off, level) + diffractLight(uv + off, level);
                added += diffractColour(k) * lit * strength;
            }
        }
    }
    // Streak, knob 6 (effect upgrades, train 5, 12 Nov 2026): nothing at its middle. Each light also
    // throws a line along every axis, out to twice the first order's red: white to the right (the
    // grating's zero-order glare), the light's own colour to the left. Four reads a side an axis.
    float streak = (uKnob2.x - 0.5) * 2.0;
    if (abs(streak) > 1e-4) {
        vec3 line = vec3(0.0);
        for (int a = 0; a < 4; ++a) {
            if (a >= axes) continue;
            float t = kDiffractTilt + float(a) * (axes == 2 ? 0.25 * kTurn : 0.125 * kTurn);
            vec2 dir = vec2(cos(t), sin(t)) / vec2(uAspect, 1.0);
            for (int j = 1; j <= 4; ++j) {
                vec2 off = dir * (2.0 * spread * float(j) / 4.0);
                vec3 lit = diffractLight(uv - off, level) + diffractLight(uv + off, level);
                if (streak > 0.0) lit = vec3(lum(lit));
                line += lit * (1.0 - float(j) / 5.0) * 0.15 * share;
            }
        }
        added += line * abs(streak);
    }
    return fadeIn(base, addLight(base, added), uAmount);
}

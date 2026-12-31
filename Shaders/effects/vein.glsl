// Vein (glowing vessels): the picture's thin lines and valleys, found by how its brightness curves
// across them rather than by its edges, lit as glowing vessels over the picture dimmed to a quarter
// and stained a little by their colour, with a slow pulse running along them. Across a thin dark
// line the brightness curves up on both sides and stays flat along it (the brightness's second
// differences, the Hessian, are large one way and small the other): that is a vein, one down the
// middle of the line, never one on each side as an outline would draw. The curve is told along
// four ways through the pixel, and a way counts only where both places either side are brighter
// than the middle, so where the brightness only steps (an edge, or the flank of a line) there is
// no vein, and broad shapes get no outline. Switched, bright lines make the veins instead. The
// brightness is read on the screen's scale at nine places round the pixel, the vessel width apart,
// from the blur's halved pictures softened to half that width (between the two nearest), so wide
// vessels find wide lines and the width means the same share of the screen at every size. The
// pulse is a smooth wave in brightness that moves down the picture's slopes along the veins, at
// most once round a second. Knob A vessel width (0.4% to 3% of the screen's height), knob B lines
// (dark, bright), knob C pulse (still to one a second), knob D colour (blood red through violet to
// cold cyan, then on round the wheel to red). The amount fades it in. Thauma's own maths (Hessian ridge and vessel measures, after
// Frangi and others' vesselness of 1998, told here by the smaller rise either side).

// The halved picture softened nearest below `sigma` pixels of this picture, and how far toward the
// next one `sigma` lies, by ratio.
int veinLevel(float sigma, out float toward) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && uBlurSigma[k] <= sigma) n = k;
    toward = 0.0;
    if (n < uBlurTop && sigma > uBlurSigma[n])
        toward = clamp(log(sigma / max(uBlurSigma[n], 1e-3)) / log(uBlurSigma[n + 1] / max(uBlurSigma[n], 1e-3)), 0.0, 1.0);
    return n;
}

// Brightness on the screen's scale at the nine places: the middle, then right, up, left, down, then
// the four corners (up right, up left, down left, down right).
void veinNine(sampler2D t, vec2 uv, vec2 step_, out float s[9]) {
    const vec2 kAt[9] = vec2[9](vec2(0.0), vec2(1.0, 0.0), vec2(0.0, 1.0), vec2(-1.0, 0.0), vec2(0.0, -1.0), vec2(1.0, 1.0),
                                vec2(-1.0, 1.0), vec2(-1.0, -1.0), vec2(1.0, -1.0));
    for (int k = 0; k < 9; ++k) s[k] = pow(lum(texture(t, uv + kAt[k] * step_).rgb), 1.0 / 2.2);
}

void veinNineAt(int n, vec2 uv, vec2 step_, out float s[9]) {
    if (n == 0) veinNine(uBlur0, uv, step_, s);
    else if (n == 1) veinNine(uBlur1, uv, step_, s);
    else if (n == 2) veinNine(uBlur2, uv, step_, s);
    else if (n == 3) veinNine(uBlur3, uv, step_, s);
    else veinNine(uBlur4, uv, step_, s);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float width = mix(0.004, 0.03, uKnob.x);  // screen heights
    float height = float(textureSize(uPicture, 0).y);
    vec2 step_ = width / vec2(uAspect, 1.0);
    float toward;
    int n = veinLevel(0.5 * width * height, toward);
    float s[9];
    veinNineAt(n, uv, step_, s);
    if (toward > 0.0) {
        float t[9];
        veinNineAt(n + 1, uv, step_, t);
        for (int k = 0; k < 9; ++k) s[k] = mix(s[k], t[k], toward);
    }
    // The curve across each of four ways through the pixel (across, up and the two diagonals): a
    // vein needs both places either side brighter than the middle (darker, for bright lines), so the
    // flank of a line, with one side brighter and one darker, never makes a second vein. The way
    // with the deepest such curve is across the line; the curve the other way, along it, must be
    // small. Differences a vessel width apart (the diagonals' halved, being further), so the measure
    // is the same at every width.
    bool bright = uChoice.y == 1;
    float sign_ = bright ? -1.0 : 1.0;
    const ivec2 kPair[4] = ivec2[4](ivec2(1, 3), ivec2(2, 4), ivec2(5, 7), ivec2(6, 8));
    float vessel = 0.0;
    for (int k = 0; k < 4; ++k) {
        float scale = k < 2 ? 1.0 : 0.5;
        ivec2 a = kPair[k], b = kPair[k ^ 1];
        float across = 2.0 * scale * min(sign_ * (s[a.x] - s[0]), sign_ * (s[a.y] - s[0]));
        float along = scale * abs(s[b.x] + s[b.y] - 2.0 * s[0]);
        if (across > 0.0) vessel = max(vessel, across * exp(-along / across));
    }
    // Within two vessel widths of the frame the places read past it, where the picture stops: no veins.
    vec2 fromFrame = min(uv, 1.0 - uv) / step_;
    float v = smoothstep(0.004, 0.04, vessel) * smoothstep(1.0, 2.0, min(fromFrame.x, fromFrame.y));
    // Find, knob 7 (effect upgrades, train 5, 12 Nov 2026): nothing at its middle. To the left the
    // veins also follow the picture's edges (a step in brightness a vessel width across lights a vein
    // too); to the right they keep to the picture's light, fading where it is dark.
    float find = (uKnob2.y - 0.5) * 2.0;
    if (find < -1e-4) {
        float edge = abs(s[1] - s[3]) + abs(s[2] - s[4]);
        v = max(v, -find * smoothstep(0.08, 0.3, edge) * smoothstep(1.0, 2.0, min(fromFrame.x, fromFrame.y)));
    } else if (find > 1e-4) {
        v *= mix(1.0, smoothstep(0.2, 0.7, s[0]), find);
    }
    // The pulse moves down the brightness along the veins, at the pace's clock.
    float depth = 0.9 * uDetail;
    float pulse = 1.0 - depth + depth * sin(40.0 * s[0] - kTurn * uPhase);
    // Colour: the old blood red, violet and cold cyan over the first half (an older look's place is
    // halved by look format 19, so it lands on the same colour), then on round the wheel (1.1, set B
    // ranges): cyan to green, to yellow, back to red at the top.
    float cw = uKnob.w * 2.0;
    vec3 colour;
    if (cw <= 1.0) colour = cw < 0.5 ? mix(vec3(1.0, 0.12, 0.25), vec3(0.6, 0.15, 1.0), cw * 2.0)
                                     : mix(vec3(0.6, 0.15, 1.0), vec3(0.1, 0.8, 1.0), cw * 2.0 - 1.0);
    else {
        float t = (cw - 1.0) * 3.0;
        colour = t < 1.0 ? mix(vec3(0.1, 0.8, 1.0), vec3(0.2, 1.0, 0.3), t)
               : t < 2.0 ? mix(vec3(0.2, 1.0, 0.3), vec3(1.0, 0.85, 0.1), t - 1.0)
                         : mix(vec3(1.0, 0.85, 0.1), vec3(1.0, 0.12, 0.25), t - 2.0);
    }
    vec3 glow = colour * v * pulse * 3.0 + vec3(1.0, 0.7, 0.6) * v * v * v * pulse;
    // The picture dimmed to a quarter and a little stained by the veins' colour, as skin over them.
    // Skin, knob 6 (train 5): how much of the picture shows between the veins; a quarter at the
    // middle as it always was, none at the left, all of it at the right.
    float skin = uKnob2.x <= 0.5 ? 0.5 * uKnob2.x : 0.25 + (uKnob2.x - 0.5) * 1.5;
    vec3 under = base * skin * mix(vec3(1.0), 1.4 * colour / maxChannel(colour), 0.35);
    return fadeIn(base, addLight(under, glow), uAmount);
}

// Cycle (colours slide and wrap round): every colour's hue, saturation and brightness are moved
// along, and a saturation or brightness pushed past the top comes round again from the bottom,
// so smooth gradients break into bands with steep seams while the shapes stay. Knob A hue (how
// far the hue is turned, a whole turn across the knob), knob B seams (how far the brightness is
// pushed round: none at 0, so no seams; with speed it swings between that and half of it),
// knob C colour (how far the saturation is pushed round), knob D speed (the hue walks round and
// the seams swing, from still to a turn every 6.7 seconds; uPhase counts turns). A wrap falls
// back over a twelfth of the range rather than at once, so a seam passing over a flat area
// darkens it over a few frames instead of in one. Works on screen values as hue, saturation and
// value. The amount fades it in. Thauma's own maths (study note effect-cycle.md: words and
// formulas only); the hue, saturation and value conversion is the standard one.
#define kCycleDrop (exp2((uDetail - 0.5) * 3.0) / 12.0)  // how far past the top a wrap takes to fall back to 0

// A value pushed along by `by`: as it was up to the top, then back down to 0 over kCycleDrop,
// then up again.
float cycleWrap(float v, float by) {
    float u = mod(v + by, 1.0 + kCycleDrop);
    return u <= 1.0 ? u : (1.0 + kCycleDrop - u) / kCycleDrop;
}

vec3 toHsv(vec3 c) {
    float hi = max(c.r, max(c.g, c.b)), lo = min(c.r, min(c.g, c.b)), d = hi - lo;
    float h = 0.0;
    if (d > 1e-5) {
        if (hi == c.r) h = mod((c.g - c.b) / d, 6.0);
        else if (hi == c.g) h = (c.b - c.r) / d + 2.0;
        else h = (c.r - c.g) / d + 4.0;
    }
    return vec3(h / 6.0, hi > 1e-5 ? d / hi : 0.0, hi);
}

vec3 fromHsv(vec3 hsv) {
    vec3 k = clamp(abs(mod(hsv.x * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
    return hsv.z * mix(vec3(1.0), k, hsv.y);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 hsv = toHsv(toScreen(base));
    float swing = 0.5 - 0.5 * cos(kTurn * uPhase);
    hsv.x = fract(hsv.x + uKnob.x + uPhase);
    // Fan (knob 6, effect upgrades train E, 13 Nov 2026): the hue turn differs across the screen,
    // up to a whole turn from one side to the other, one way at the left and the other at the
    // right, so a flat colour becomes a rainbow sweep and the wrap seam a band that leans. None at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) hsv.x = fract(hsv.x + (uKnob2.x - 0.5) * 2.0 * (uv.x - 0.5));
    hsv.y = cycleWrap(hsv.y, uKnob.z);
    hsv.z = cycleWrap(hsv.z, uKnob.y * (1.0 - 0.5 * swing));
    return fadeIn(base, fromScreen(fromHsv(hsv)), uAmount);
}

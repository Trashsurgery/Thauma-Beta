// Drift (pushed by its own colour): each pixel is read from a little way off, in a direction and
// by a distance set by how its red, green and blue differ. Greys stay put; where one colour meets
// another the picture slides, so colour borders crawl and wander while flat colour and plain
// gradients barely move. Knob A push (how far: up to 8% of the screen's height at full), knob B
// turn (the push's direction turned 0 to 360 degrees, so the same border slides another way),
// knob C soft (the push taken from a small blurred patch instead of the pixel, so the slide is
// smooth rather than ragged), knob D pairs (which channel differences push across and down:
// green-red and blue-green, blue-red and red-green, or red-blue and green-blue). Reads off the
// picture fold back at its edges. No clock: a still picture stays still. The amount fades it in.
// Thauma's own maths (study note effect-drift.md: words and formulas only).
#define kDriftMost (0.08 * exp2((uDetail - 0.5) * 3.0))  // screen heights at full push

vec2 driftPush(vec3 c, int pairs) {
    vec3 s = toScreen(c);
    if (pairs == 0) return vec2(s.g - s.r, s.b - s.g);
    if (pairs == 1) return vec2(s.b - s.r, s.r - s.g);
    return vec2(s.r - s.b, s.g - s.b);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // The colour that pushes: the pixel, or a patch around it (up to 3% of the height across).
    vec3 c = base;
    if (uKnob.z > 0.0) {
        vec2 r = vec2(0.03 * uKnob.z / uAspect, 0.03 * uKnob.z);
        c = (base + texture(uPicture, uv + vec2(r.x, 0.0)).rgb + texture(uPicture, uv - vec2(r.x, 0.0)).rgb +
             texture(uPicture, uv + vec2(0.0, r.y)).rgb + texture(uPicture, uv - vec2(0.0, r.y)).rgb) / 5.0;
    }
    // A gentle colour difference pushes further than its size alone (the square root of it), so
    // soft colours move too; a grey still has no push.
    vec2 raw = driftPush(c, uChoice.w);
    float size = length(raw);
    vec2 push = turn(raw * sqrt(size) / max(size, 1e-4), uKnob.y * kTurn) * kDriftMost * uKnob.x;
    vec3 moved = mirrored(uv + push / vec2(uAspect, 1.0));
    return fadeIn(base, moved, uAmount);
}

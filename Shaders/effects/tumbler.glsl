// Tumbler (safe dial): the picture cut into rings round the middle of the screen, like the dial of
// a combination lock; each ring turned by its own angle, every other one the other way, and they
// can keep turning. The rings reach the corners, so nothing goes black. Knob A rings (2 to 8),
// knob B spread (how far each ring is turned against its neighbour, up to a quarter turn), knob C
// spin (its own clock: from still to the outer ring going round once every eight seconds, the
// inner rings slower), knob D seam (a soft dark line between the rings, as between metal rings).
// The amount fades it in. Idea after Vidvox Triple Rotate (MIT); Thauma's own shader.
#define kTumblerSeamDark (0.6 * (2.0 * uDetail))  // the seam's darkest, a share of the light taken away

// Ring i's angle (of n rings): turned against its neighbours by the spread, every other one the
// other way, and going round on the clock. The clock wraps at 840 (engine_effects.cpp), a whole number
// of turns for every ring of every count, so the wrap never jumps.
float tumblerAngle(float i, float n) {
    float way = mod(i, 2.0) < 0.5 ? 1.0 : -1.0;
    float spin = fract(uPhase * (i + 1.0) / n);
    return way * ((i + 1.0) * uKnob.y * 0.25 * kTurn + spin * kTurn);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float n = float(uChoice.x + 2);
    vec2 p = toPlane(uv);
    float r = length(p);
    float reach = 0.5 * length(vec2(uAspect, 1.0));  // the corners
    float at = n * r / reach;
    float i = min(floor(at), n - 1.0);
    vec3 full = mirrored(toUV(turn(p, tumblerAngle(i, n))));
    // Softness (knob 6, Athron's test notes, 15 Nov 2026): across each border the two rings' pictures
    // cross-fade, half and half on the border, over a band up to half a ring wide each side, so the
    // rings melt into each other. A cross-fade, not a twist: a twist between two angles flips its
    // way once in every half turn they drift apart, and jumps. At 0 the cut is hard, as it was.
    float soft = uKnob2.x * 0.5;
    if (soft > 0.0) {
        float f = at - floor(at);
        float j = f < 0.5 ? i - 1.0 : i + 1.0;
        float d = f < 0.5 ? f : 1.0 - f;
        if (j >= 0.0 && j <= n - 1.0 && at < n) {
            vec3 other = mirrored(toUV(turn(p, tumblerAngle(j, n))));
            full = mix(full, other, 0.5 * (1.0 - smoothstep(0.0, soft, d)));
        }
    }
    // The seam between two rings (not at the middle, nor past the outer ring).
    float seam = uKnob.w * 0.06;
    if (seam > 0.0) {
        float f = at - floor(at);
        float d = i < 1.0 ? 1.0 - f : (at >= n ? 1.0 : min(f, 1.0 - f));
        full *= 1.0 - kTumblerSeamDark * (1.0 - smoothstep(0.0, seam, d));
    }
    return fadeIn(base, full, uAmount);
}

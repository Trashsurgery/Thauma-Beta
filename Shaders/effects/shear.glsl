// Shear: the picture cut into strips that slide against each other, each easing from one place to
// the next on the effect's own clock. Knob A how many strips (3 to 120 a screen height, even by
// ratio), knob B how far they slide (up to half a screen height either way), knob C the strips'
// angle (the middle level, both ends upright), knob D speed (its own clock: how often each strip
// takes a new place, 0.1 to 2.5 times a second, the top reached at about four fifths of the knob).
// The strips are fixed to the screen; the picture folds back at its edges.
// The amount fades the sheared picture in.
const uint kShearSalt = 0x5bd1e995u;

// Where strip `strip` has slid to now, -1..1: smooth noise along the clock, each strip a little
// out of step with the others.
float shearSlide(float strip) {
    int lane = int(strip) + 4096;
    float late = stepRandom(0.0, 1.0, lane, kShearSalt + 1u);
    return 2.0 * clockNoise(uPhase + late, kDamageWrap, lane, kShearSalt) - 1.0;
}

// From Kino (Slice.shader), Unlicense, Keijiro Takahashi. Changed for Thauma: each strip's slide
// eases between random places on the effect's own clock (Kino's are new with each seed), the
// picture folds back at its edges instead of smearing, and the strips' edges blend over a pixel.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float angle = (uKnob.z - 0.5) * kHalfTurn;
    vec2 along = vec2(cos(angle), sin(angle));  // the way the strips slide
    vec2 across = vec2(-along.y, along.x);
    float strips = 3.0 * pow(40.0, uKnob.x);
    float reach = 0.5 * uKnob.y * uKnob.y;
    vec2 p = toPlane(uv);
    float q = dot(p, across) * strips + (uDetail - 0.5);
    // Uneven (knob 6, effect upgrades train D, 13 Nov 2026): the strips' widths warped, by a map
    // that only ever climbs (so no strip is lost or doubled): at the left every other strip is
    // wider and its neighbour narrower, at the right the widths wander with no pattern. Nothing at
    // the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float a = 0.9 * abs(uKnob2.x - 0.5) * 2.0;
        if (uKnob2.x < 0.5) q += a * cos(kHalfTurn * q) / kHalfTurn;  // every strip line moves one way, the next the other
        else q += a * (0.5 * sin(kTurn * q / 3.0) / (kTurn / 3.0) + 0.5 * sin(kTurn * q / 7.3) / (kTurn / 7.3));
    }
    float strip = floor(q), f = q - strip;
    vec3 c = mirrored(toUV(p + along * reach * shearSlide(strip)));
    // Within a pixel of the next strip, blend into it so the cut never stair-steps.
    float edge = min(f, 1.0 - f) / max(fwidth(q), 1e-5);
    if (edge < 0.5) {
        float other = f < 0.5 ? strip - 1.0 : strip + 1.0;
        vec3 o = mirrored(toUV(p + along * reach * shearSlide(other)));
        c = mix(c, o, 0.5 - edge);
    }
    return fadeIn(base, c, uAmount);
}

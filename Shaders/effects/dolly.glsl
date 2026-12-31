// Dolly (the dolly zoom): the film shot where the camera moves while its lens zooms the other way,
// so one depth keeps its size while everything nearer and further stretches away or rushes in.
// The picture has no depth of its own, so Dolly guesses one: from the middle (near on the axis,
// far in the corners) or from brightness (bright is near). A camera moved forward by d whose lens
// keeps depth z_a the same size moves a point at depth z on screen by the scale
// s(z) = z (z_a - d) / (z_a (z - d)). Knob A dolly (pull back at the left, push in at the right,
// still in the middle; equal steps either side are opposite shots), knob B relief (the guessed
// depth turned inside out at the left, the middle far and the edges near as down a stairwell; flat
// in the middle, where nothing moves; deep at the right), knob C anchor (which depth holds still,
// far at the left to near at the right), knob D depth from (the middle, or brightness). Past the
// frame the read folds back in. The amount fades it in. Maths after Vertigo by Stoatworks Labs
// (MIT); Thauma's own shader.
#define kDollyDeepest (3.0 * exp2((uDetail - 0.5) * 3.0))  // the far depth at full relief, past the near depth of 1
const float kDollyMost = 4.0;     // at either end, the far background grows or shrinks this many times
const float kDollyNearest = 0.8;  // the camera never comes nearer than this to the nearest depth

float dollyRelief() { return (uKnob.y - 0.5) * 2.0; }

// Knob 6 Floor (effect upgrades train J, 13 Nov 2026): a ground plane the dolly zoom respects.
// None in the middle; to the right the guessed depth leans toward a floor, near at the bottom of
// the screen and far at the middle and above, so the zoom reads on a flat picture; to the left a
// ceiling, near at the top.
float dollyFloor(vec2 p, float share) {
    if (abs(uKnob2.x - 0.5) <= 1e-4) return share;
    float plane = uKnob2.x > 0.5 ? clamp((p.y + 0.5) * 2.0, 0.0, 1.0) : clamp((0.5 - p.y) * 2.0, 0.0, 1.0);
    return mix(share, plane, abs(uKnob2.x - 0.5) * 2.0);
}

// How near (0) or far (1) the picture is at a point, before the relief.
float dollyShare(vec2 p) {
    if (uChoice.w == 0) {
        float corner = 0.5 * length(vec2(uAspect, 1.0));
        return dollyFloor(p, pow(min(length(p) / corner, 1.0), 1.5));
    }
    // Bright is near. Averaged over a small cross, so a single bright dot does not tear.
    vec2 uv = toUV(p);
    vec2 px = 3.0 * uPixelScale / vec2(1080.0 * uAspect, 1080.0);
    float l = lum(texture(uPicture, uv).rgb) + lum(texture(uPicture, uv + vec2(px.x, 0.0)).rgb) +
              lum(texture(uPicture, uv - vec2(px.x, 0.0)).rgb) + lum(texture(uPicture, uv + vec2(0.0, px.y)).rgb) +
              lum(texture(uPicture, uv - vec2(0.0, px.y)).rgb);
    return dollyFloor(p, 1.0 - clamp(sqrt(l / 5.0), 0.0, 1.0));
}

float dollyDepth(vec2 p) {
    float r = dollyRelief();
    float t = dollyShare(p);
    if (r < 0.0) t = 1.0 - t;
    return 1.0 + kDollyDeepest * abs(r) * t;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float r = dollyRelief();
    float far = 1.0 + kDollyDeepest * abs(r);
    float anchor = mix(far, 1.0, uKnob.z);
    // The far background's size: kDollyMost times smaller at the right end, larger at the left.
    float grow = pow(kDollyMost, (0.5 - uKnob.x) * 2.0);
    // Pushing in, the camera stops kDollyNearest short of the nearest depth. Where the anchor would
    // take it past that before the knob's end, the push is scaled so the knob's whole travel reaches
    // it instead of stopping part way (dolly-1, 12 Nov 2026); with the anchor at its start nothing changes.
    float d = anchor * (1.0 - grow);
    float most = anchor * (1.0 - 1.0 / kDollyMost);
    if (d > 0.0 && most > kDollyNearest) d *= kDollyNearest / most;
    vec2 p = toPlane(uv);
    // Where this pixel's point came from: a first guess with the depth here, then once more with
    // the depth found there.
    float z = dollyDepth(p);
    float s = z * (anchor - d) / (anchor * (z - d));
    vec2 from = p / s;
    z = dollyDepth(from);
    s = z * (anchor - d) / (anchor * (z - d));
    from = p / s;
    return fadeIn(base, mirrored(toUV(from)), uAmount);
}

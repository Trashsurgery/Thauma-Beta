// Gaze (focus follows the movement): only the part of the picture that moves is sharp; the rest is
// soft, a little darker and a little greyer, as seen by an eye that follows the action. The
// Measures part finds where the picture is changing; a spring on the processor (damped at half, so
// it overshoots a little) carries the point of focus after it, so when something new moves the
// focus takes a moment to find it, and on a still picture it drifts slowly back to the middle.
// A faint lift marks where the eye rests. Knob A radius (0.05 to 0.4 screen heights), knob B follow
// (0.2 to 3 seconds, on the processor), knob C softness (the blur outside, 4 to 64 pixels of a
// 1080-line picture), knob D vignette (how much darker and greyer outside, up to 20%). The amount
// fades it in. Thauma's own maths (the centroid of motion; a lagging point of regard; focus by
// distance from it).

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float radius = mix(0.05, 0.4, uKnob.x);
    vec2 eye = toPlane(uFollow.xy);
    vec2 pp = toPlane(uv);
    float r = length(pp - eye);
    float focus = 1.0 - smoothstep(radius, radius * (1.0 + mix(0.05, 1.15, uDetail)), r);
    vec3 soft = blurredBy(uBlurWant, uv, base);
    // Knob 6 Lens (effect upgrades train F, 13 Nov 2026): the focus spot magnifies, up to 1.6 times
    // at the right, and shrinks what it holds at the left; the warp fades out at the spot's edge, and
    // the middle of the knob is no lens.
    vec3 sharp = base;
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float mag = exp2((uKnob2.x - 0.5) * 1.36);
        sharp = mirrored(toUV(eye + (pp - eye) * mix(1.0, 1.0 / mag, focus)));
    }
    vec3 c = mix(soft, sharp, focus);
    // Outside the focus: darker and greyer by the vignette knob.
    float out_ = (1.0 - focus) * uKnob.w;
    c = mix(c, vec3(lum(c)), 0.2 * out_) * (1.0 - 0.2 * out_);
    // Where the eye rests: a lift of up to 4%, full from the vignette's default up.
    float rest = 1.0 - smoothstep(0.0, 0.6 * radius, r);
    c *= 1.0 + 0.04 * rest * clamp(uKnob.w / 0.4, 0.0, 1.0);
    return fadeIn(base, c, uAmount);
}

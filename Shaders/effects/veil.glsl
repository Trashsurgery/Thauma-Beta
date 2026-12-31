// Veil (soft focus): the whole picture seen through a soft veil, a Gaussian blur made across and
// down over a smaller picture (effects/blur.glsl) and read back up smoothly. Knob A width (from a
// slight softening to a wide haze), knob B mist (from a plain blur to the soft light laid over the
// sharp picture, as a mist filter on a lens does), knob C edges (from the same softness all over
// to a sharp middle with the softness growing towards the corners, as a cheap lens; at the top
// the middle fifth stays sharp). The amount fades the softened picture in.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // How much of the blur each pixel takes: all of it everywhere at edges 0.
    float corner = length(toPlane(uv)) / length(vec2(0.5 * uAspect, 0.5));
    float share = mix(1.0, smoothstep(0.1, 1.0, pow(corner, exp2((uDetail - 0.5) * 3.0))), uKnob.z);
    // The blurred picture itself only when the blur asked for is at least the first halved copy's:
    // under that the engine makes no blur pass, and blurredBy goes from the sharp picture to that
    // copy, so the bottom of width still softens on small pictures (veil-1, 12 Nov 2026).
    vec3 soft = share >= 1.0 && uBlurWant >= uBlurSigma[0] ? blurPicture(uBlurTop, uv) : blurredBy(uBlurWant * share, uv, base);
    // The soft light screened over the sharp picture; light already past white takes no more.
    vec3 misted = base + soft * clamp(1.0 - base, 0.0, 1.0);
    return fadeIn(base, mix(soft, misted, uKnob.y), uAmount);
}

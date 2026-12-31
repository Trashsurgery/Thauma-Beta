// Tilt (tilt-shift): a sharp band along a line across the picture, the blur growing with distance
// from it, so the scene looks like a model seen up close. The blur is Veil's (effects/blur.glsl),
// read at the strength each pixel needs between the sharp picture and the widest blur. Knob A
// where the line sits (across the whole picture, whatever its angle), knob B its angle (the middle
// level, the ends upright), knob C how wide the sharp band is, knob D how wide the blur grows.
// The amount fades the blurred picture in.
#define kTiltRamp (0.25 * exp2((uDetail - 0.5) * 4.0))  // screen heights from the band's edge to the widest blur

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float angle = (uKnob.y - 0.5) * kHalfTurn;
    vec2 across = vec2(-sin(angle), cos(angle));  // at right angles to the line
    float reach = 0.5 * (abs(across.x) * uAspect + abs(across.y));  // from the middle to the far corner, along it
    float offset = (uKnob.x - 0.5) * 2.0 * reach;
    float d = abs(dot(toPlane(uv), across) - offset);
    float band = 0.45 * uKnob.z;
    float t = clamp((d - band) / kTiltRamp, 0.0, 1.0);
    float sigma = uBlurWant * t * t * (3.0 - 2.0 * t);
    return fadeIn(base, blurredBy(sigma, uv, base), uAmount);
}

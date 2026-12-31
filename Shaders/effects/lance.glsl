// Lance (anamorphic streaks): the bright points drawn out into long thin streaks of light, as a
// wide-screen lens draws them. The streaks are made at half size by effects/light.glsl
// (Engine::runLance) and arrive in uExtra. Knob A threshold (how bright a part must be to
// streak), knob B length, knob C angle (the middle level, both ends upright), knob D tint (the
// light's own colour to a cold blue). The amount fades the streaked picture in.
const vec3 kLanceBlue = vec3(0.55, 0.55, 1.0);  // Kino's starting tint
#define kLanceGain (3.0 * exp2((uDetail - 0.5) * 3.0))

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 light = smoothRead(uExtra, uv);
    // From Kino (Streak.shader, FragmentComposition), Unlicense, Keijiro Takahashi. Changed for
    // Thauma: the tint keeps the light's brightness, and the sum is eased under the limit.
    vec3 blue = kLanceBlue * (lum(light) / lum(kLanceBlue));
    vec3 streak = kLanceGain * mix(light, blue, uKnob.w);
    return fadeIn(base, addLight(base, streak), uAmount);
}

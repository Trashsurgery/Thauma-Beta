// Shafts (sun rays): light streaming out of the picture's bright parts, away from a sun you set,
// as light through mist. The rays are made at half size by effects/light.glsl (Engine::runShafts)
// and arrive in uExtra. Knob A where the sun sits across, knob B how high (both reach a little past
// the picture's edges, so the light can come in from outside), knob C how far the rays reach,
// knob D threshold (how bright a part must be to shine). The amount fades the rays in.
#define kShaftsGain (2.5 * exp2((uDetail - 0.5) * 3.0))

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 rays = smoothRead(uExtra, uv);
    return fadeIn(base, addLight(base, kShaftsGain * rays), uAmount);
}

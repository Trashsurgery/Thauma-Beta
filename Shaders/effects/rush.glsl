// Rush (zoom blur): the picture streaks out from a point, as if rushing towards it. Knob A how
// long the streaks are, knob B how much of the middle stays sharp, knob C where the point sits
// (left to right). The amount fades the streaked picture in.
// From pixi-filters zoom-blur.frag (https://github.com/pixijs/filters), MIT, Copyright (c) 2013-2025
// Mathew Groves, Chad Engler. Changed for Thauma: a fixed 32 samples with a steady per-pixel offset,
// the sharp middle as a soft ring, sizes in screen heights.
float rushOffset(vec2 co) {
    float dt = mod(dot(co, vec2(12.9898, 78.233)), 3.14159);
    return fract(sin(dt) * 43758.5453);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 centre = vec2(0.2 + 0.6 * uKnob.z, uDetail);
    vec2 dir = centre - uv;
    float dist = length(dir * vec2(uAspect, 1.0));
    float calm = 0.5 * uKnob.y;
    float strength = mix(0.05, 0.6, uKnob.x) * smoothstep(calm, calm + 0.2, dist);
    if (strength <= 0.0) return base;
    float offset = rushOffset(uv * 1000.0);
    vec3 sum = vec3(0.0);
    float total = 0.0;
    const float kSamples = 32.0;
    for (float t = 0.0; t < kSamples; t += 1.0) {
        float percent = (t + offset) / kSamples;
        float weight = 4.0 * (percent - percent * percent);
        sum += texture(uPicture, uv + dir * strength * percent).rgb * weight;
        total += weight;
    }
    return fadeIn(base, sum / total, uAmount);
}

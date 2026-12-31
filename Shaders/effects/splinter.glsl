// Splinter (RGB split): red and blue are pulled apart, green stays. Knob A the angle, knob B
// from a straight split to one that spreads outwards from the middle, knob C the distance.
// The amount scales the distance, so it starts as a faint fringe.
vec3 runEffect(vec2 uv) {
    vec2 p = toPlane(uv);
    float angle = uKnob.x * kTurn;
    vec2 straight = vec2(cos(angle), sin(angle));
    float r = length(p);
    vec2 outward = r > 1e-4 ? p / r * min(r * 2.0, 1.0) : vec2(0.0);
    vec2 offset = mix(straight, outward, uKnob.y) * mix(0.002, 0.04, uKnob.z) * uAmount;
    // Read folded back at the edges, so the split never smears the edge inwards (warble-1).
    return vec3(mirrored(toUV(p + offset)).r, mirrored(toUV(p + offset * ((uDetail - 0.5) * 2.0))).g, mirrored(toUV(p - offset)).b);
}

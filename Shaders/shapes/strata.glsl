// Strata: parallel bands. Knob A sets each band's profile (soft swell, ramp, hard bar);
// knob B pushes the brightness past the top and back down, splitting bands into more bands.
// Travel moves the bands across.
float shapeStrata(vec2 q, vec2 k, float travel, float clock, float aa) {
    float x = fract(q.x + travel);
    float ramp = 1.0 - abs(2.0 * x - 1.0);
    float swell = 0.5 - 0.5 * cos(kTurn * x);
    float halfEdge = max(aa, 0.001);
    float bar = smoothstep(0.5 - halfEdge, 0.5 + halfEdge, ramp);
    float v = k.x < 0.5 ? mix(swell, ramp, k.x * 2.0) : mix(ramp, bar, k.x * 2.0 - 1.0);
    float pushed = v * (1.0 + 3.0 * k.y);
    return 1.0 - abs(1.0 - mod(pushed, 2.0));
}

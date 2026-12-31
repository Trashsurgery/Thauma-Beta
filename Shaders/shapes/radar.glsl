// Radar: a sweep turning round a ring of range lines, leaving a fading glow, with blips that
// flare as the sweep passes them.
// Knob A sets the length of the glowing tail; knob B how many blips (each new one fades in).
// Travel turns the sweep on; its own clock turns it once every two seconds.
float shapeRadar(vec2 q, vec2 k, float travel, float clock, float aa) {
    float r = length(q);
    if (r > 1.0 + 4.0 * aa) return 0.0;
    float a = atan(q.y, q.x);
    float sweep = kTurn * (0.5 * clock + travel);
    float tail = mix(0.1, 3.0, k.x);
    float behind = mod(sweep - a, kTurn);
    float glow = exp(-behind / tail) * smoothstep(1.0, 1.0 - 2.0 * aa, r);
    float rings = 0.0;
    for (int i = 1; i <= 4; ++i) rings = max(rings, lineOf(abs(r - 0.25 * float(i)), 0.004, aa));
    rings = max(rings, max(lineOf(abs(q.x), 0.003, aa), lineOf(abs(q.y), 0.003, aa)) * step(r, 1.0));
    float blips = 0.0;
    float count = 12.0 * k.y;
    for (int j = 0; j < 12; ++j) {
        float w = clamp(count - float(j), 0.0, 1.0);
        if (w <= 0.0) break;
        ivec2 id = ivec2(j, 9);
        float br = 0.15 + 0.8 * cellHash(id, 91), ba = kTurn * cellHash(id, 92);
        vec2 at = br * vec2(cos(ba), sin(ba));
        // A blip flares as the sweep passes and fades over the turn, but never below half, so every
        // blip shows wherever the sweep is (and brighter than the rings and the tail it sits on).
        float lit = 0.5 + 0.5 * exp(-0.8 * mod(sweep - ba, kTurn));
        blips = max(blips, w * lit * (1.0 - smoothstep(0.05, 0.12 + 2.0 * aa, length(q - at))));
    }
    return clamp(max(max(0.3 * rings, 0.85 * glow), blips), 0.0, 1.0);
}

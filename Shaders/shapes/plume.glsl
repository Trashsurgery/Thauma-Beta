// Plume: space folded over and over, leaving feathery lines at every size.
// Knob A sets how many folds (3 to 10, the last one eased in) and how fine the lines are: each
// added fold lays a thinner, sharper set of feathers over the last. Knob B where the folds fall;
// at 0 they already open into a wide feathered flower (16 Nov 2026, docs/design/plume.md).
// Travel turns it; its own clock makes the folds breathe slowly.
float shapePlume(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 z = turn(q, travel * kTurn);
    float folds = 3.0 + 7.0 * k.x;
    vec2 offset = mix(vec2(0.25, 0.12), vec2(0.95, 0.6), 0.22 + 0.78 * k.y);
    float angle = 0.6 + 0.25 * loopWave(clock, 9, 0.0);
    // Every fold grows space by 1.3, so shrinking by the running size keeps each line's width in
    // the shape's own units: a crisp core with a soft vane trailing off one side (the feather).
    // Lines never go thinner than about a pixel across, so the finest feathers stay smooth moving.
    float shrink = 1.0, width = max(0.02 * (1.0 - 0.5 * k.x), 0.5 * aa), weight = 1.0, v = 0.0;
    for (int i = 0; i < 10; ++i) {
        float w = clamp(folds - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        z = turn(abs(z) - offset, angle) * 1.3;
        shrink *= 0.76923077;  // 1 / 1.3
        float d = z.y * shrink;
        float core = 1.0 - smoothstep(width, width + 1.5 * aa, abs(d));
        float vane = d > 0.0 ? 0.35 * exp(-max(d - width, 0.0) / (3.0 * width + aa)) : 0.0;
        v = max(v, w * weight * max(core, vane));
        width = max(width * 0.82, 0.5 * aa);
        weight *= 0.94;
    }
    return clamp(v, 0.0, 1.0);
}

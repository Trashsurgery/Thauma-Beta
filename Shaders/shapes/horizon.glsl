// Horizon: a grid floor running away to the horizon, seen from just above it.
// Knob A raises the horizon from near the bottom to near the top; knob B sets the line width.
// Lines thin out and fade into haze with distance. Travel flies forward over the floor.
// Knob C (gMore.x), ceiling: the same grid comes up overhead, the floor's mirror image in the horizon, so the
// plain becomes a corridor (27 Dec 2026).
float shapeHorizon(vec2 q, vec2 k, float travel, float clock, float aa) {
    float horizon = mix(-0.9, 0.9, k.x);
    float below = horizon - q.y;
    float strength = 1.0;
    if (below <= 0.0) {
        if (gMore.x <= 0.0) return 0.0;
        strength = gMore.x;
        below = max(-below, 1e-6);
    }
    float z = 1.0 / below;             // distance into the floor
    vec2 w = vec2(q.x * z, z + travel);  // where on the floor this pixel lands
    // Distance to the nearest line, measured back on the screen: floor distance over how fast
    // the floor moves under the pixel.
    float acrossX = abs(fract(w.x + 0.5) - 0.5) / max(z * sqrt(1.0 + q.x * q.x * z * z), 1e-4);
    float acrossZ = abs(fract(w.y + 0.5) - 0.5) / max(z * z, 1e-4);
    float width = mix(0.004, 0.03, k.y);
    float lines = max(lineOf(acrossX, width, aa), lineOf(acrossZ, width, aa));
    float haze = exp(-0.12 * z);
    float glow = 0.35 * exp(-below / max(4.0 * aa, 0.02));  // a thin glow along the horizon
    float v = clamp(lines * haze + glow, 0.0, 1.0);
    return strength < 1.0 ? strength * v : v;
}

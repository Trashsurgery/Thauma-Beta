// Filigree: thin bright threads that curl like frost on glass, from an orbit trap.
// Each pixel's point is pushed 48 times through the same map: an inversion through the unit
// circle (1/z), a shift, a small shrink and a turn. The closest the orbit ever comes to the
// x axis and to the y axis sets the brightness, so pixels whose orbit grazed an axis light up
// along thin continuous curves, and the inversion curls them into circles and spirals at every
// size. Knob A (pattern) slides the shift round a closed loop, so an LFO can sweep it without an
// end stop; knob B (thread) sets the thread width, never thinner than about a pixel.
// Travel turns the plane; its own clock breathes the per-step turn a few degrees either way.
// Knob C (gMore.x), curl, sets the turn of each step and knob D (gMore.y), shrink, how much each step shrinks:
// both change how the circles fold into each other, and both are as before in the middle (27 Dec 2026).
float shapeFiligree(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 z = turn(q, travel * kTurn);
    float loop = k.x * kTurn;
    vec2 shift = vec2(0.9, 0.0) + 0.45 * vec2(cos(loop), sin(loop));  // length 0.45 to 1.35
    float curl = 0.35;
    if (gMore.x != 0.5) curl = gMore.x < 0.5 ? mix(0.2, 0.35, 2.0 * gMore.x) : mix(0.35, 1.1, 2.0 * gMore.x - 1.0);
    float angle = curl + 0.06 * loopWave(clock, 11, 0.0);               // about 3.5 degrees of breath
    float c = cos(angle), s = sin(angle);
    float shrink = 0.92;
    if (gMore.y != 0.5) shrink = gMore.y < 0.5 ? mix(0.75, 0.92, 2.0 * gMore.y) : mix(0.92, 1.0, 2.0 * gMore.y - 1.0);
    float width = max(mix(0.003, 0.035, k.y), aa);
    float trapX = 10.0, trapY = 10.0;
    for (int i = 0; i < 48; ++i) {
        float r2 = max(dot(z, z), 1e-6);  // 1/z, guarded near the origin
        z = vec2(z.x, -z.y) / r2;
        z = (z - shift) * shrink;
        z = vec2(c * z.x - s * z.y, s * z.x + c * z.y);
        trapX = min(trapX, abs(z.x));
        trapY = min(trapY, abs(z.y));
    }
    return clamp(exp(-trapX / width) + exp(-trapY / width), 0.0, 1.0);
}

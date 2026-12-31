// Starstream: stars rushing out from the centre with short streaks behind them.
// Knob A sets how many stars; knob B their speed in beats, so the flight follows the tempo.
// Travel turns the whole field. Stars fade in far away and leave off-screen, so none pop.
// Knob C, streak: the short streaks (the middle, where it rests) shrink to round stars at the bottom or grow
// to long warp lines at the top (docs/design/starstream.md).

// The same field with the streak knob off its rest. At rest shapeStarstream draws it as it always has.
float starstreamStreaks(float r, float around, float density, float clock, float aa) {
    const int kLayers = 6;
    const float kCells = 40.0;
    float slice = r * kTurn / kCells;  // how wide a star's slice of the circle is here
    float warp = max(2.0 * gMore.x - 1.0, 0.0), roundness = max(1.0 - 2.0 * gMore.x, 0.0);  // up, and down
    float reach = 0.016 + 1.5 * aa;    // the widest a star gets, soft edge and all
    float v = 0.0;
    // Near the centre a slice is narrower than a star. A streak may lose its sides there; a round star must not, so
    // on the way down the stars of the slices on either side are looked at too, wherever they can reach this far.
    int slices = roundness > 0.0 && 0.2 * slice < 1.1 * reach ? 3 : 1;
    for (int s = 0; s < slices; ++s)
    for (int layer = 0; layer < kLayers; ++layer) {
        float pos = (around + float(layer) * 0.37) * kCells;
        float cellF = floor(pos);
        float weight = 1.0;
        if (s > 0) {  // the slice before this one, then the one after
            float inside = s == 1 ? pos - cellF : cellF + 1.0 - pos;  // from the side they share
            if ((inside + 0.2) * slice > 1.1 * reach) continue;
            cellF += s == 1 ? -1.0 : 1.0;
            weight = min(4.0 * roundness, 1.0);
        }
        ivec2 id = ivec2(int(mod(cellF, kCells)), layer);
        if (cellHash(id, 501) > density) continue;
        float h1 = cellHash(id, 502), h2 = cellHash(id, 503);
        float angle = (pos - (cellF + 0.2 + 0.6 * h1)) / kCells * kTurn;  // from the star's ray
        float z = max(1.0 - fract(h2 + clock), 0.03);                   // 1 far away .. 0 here
        float near = 1.0 - z;
        // How far behind the star its streak ends, in depth: 0.06 at rest, none for round stars. Warp lines let go
        // of the centre as the star flies past, so the line leaves with it instead of vanishing whole.
        float trail = 0.06 * (1.0 - roundness) + 0.06 * (pow(15.0, warp) - 1.0) * smoothstep(0.03, 0.06, z);
        float width = 0.004 + 0.012 * near;
        if (warp > 0.0) {
            // Warp lines thin towards the centre to what their slice has room for, so its sides cut little of them.
            float room = (0.2 + 0.6 * min(h1, 1.0 - h1)) * slice - 1.5 * aa;
            width = mix(width, clamp(room, 0.0, width), min(4.0 * warp, 1.0));
            // Nearer still, where not even the soft edge has room, they fade out.
            weight = mix(1.0, clamp(1.0 + room / (1.5 * aa), 0.0, 1.0), min(4.0 * warp, 1.0));
        }
        float head = 0.1 / z;
        float tail = 0.1 / (z + trail);
        float along = r * cos(angle);
        float t = clamp((along - tail) / max(head - tail, 1e-4), 0.0, 1.0);
        float d = length(vec2(along - mix(tail, head, t), r * sin(angle)));
        // A round star is as bright all over as its head.
        v += weight * near * near * mix(mix(0.4, 1.0, t), 1.0, roundness) * lineOf(d, width, aa);
    }
    return clamp(v, 0.0, 1.0);
}

float shapeStarstream(vec2 q, vec2 k, float travel, float clock, float aa) {
    float r = length(q);
    float around = atan(q.y, q.x) / kTurn + 0.5 + travel;
    float density = mix(0.12, 0.95, k.x);
    if (gMore.x != 0.5) return starstreamStreaks(r, around, density, clock, aa);
    const int kLayers = 6;
    const float kCells = 40.0;
    float v = 0.0;
    for (int layer = 0; layer < kLayers; ++layer) {
        float pos = (around + float(layer) * 0.37) * kCells;
        float cellF = floor(pos);
        ivec2 id = ivec2(int(mod(cellF, kCells)), layer);
        if (cellHash(id, 501) > density) continue;
        float h1 = cellHash(id, 502), h2 = cellHash(id, 503);
        float angle = (pos - (cellF + 0.2 + 0.6 * h1)) / kCells * kTurn;  // from the star's ray
        float z = max(1.0 - fract(h2 + clock), 0.03);                   // 1 far away .. 0 here
        float head = 0.1 / z;
        float tail = 0.1 / (z + 0.06);
        float along = r * cos(angle);
        float side = abs(r * sin(angle));
        float t = clamp((along - tail) / max(head - tail, 1e-4), 0.0, 1.0);
        float d = length(vec2(along - mix(tail, head, t), side));
        float near = 1.0 - z;
        v += near * near * mix(0.4, 1.0, t) * lineOf(d, 0.004 + 0.012 * near, aa);
    }
    return clamp(v, 0.0, 1.0);
}

// Membrane: cell walls round wandering points. Knob A sets the wall width;
// knob B how fast the points wobble. Travel slides the cells sideways.
// Knob C, order: the points are drawn to the middles of their cells, a grid at the top. Knob D, stagger: every
// other row slides half a cell, a honeycomb with order up. Knob E, cell shade: each cell gets a flat grey of its
// own. All three rest at 0 (docs/design/membrane.md).

// The same cells with any of the three turned up. At rest shapeMembrane draws them as it always has.
float membraneOrdered(vec2 p, float wallKnob, float clock, float aa) {
    float order = gMore.x, stagger = gMore.y, shade = gMore.z;
    float row = floor(p.y);
    float nearest = 9.0, second = 9.0;
    ivec2 mine = ivec2(0);  // the cell this pixel lies in
    for (int y = -1; y <= 1; ++y) {
        // Even rows go one way and odd rows the other, a quarter of a cell each at the top. Each row is looked at
        // from its own three nearest cells, so no point is missed however far the rows slide.
        float along = p.x + (((int(row) + y) & 1) == 0 ? 0.25 : -0.25) * stagger;
        vec2 cell = vec2(floor(along), row);
        vec2 f = vec2(along, p.y) - cell;
        for (int x = -1; x <= 1; ++x) {
            ivec2 c = ivec2(cell) + ivec2(x, y);
            float h1 = cellHash(c, 11), h2 = cellHash(c, 23), h3 = cellHash(c, 37);
            int cycles = 40 + int(h3 * 60.0);
            vec2 wander = 0.3 * vec2(loopWave(clock, cycles, h1 * kTurn), loopWave(clock, cycles + 7, h2 * kTurn));
            vec2 point = vec2(float(x), float(y)) + 0.5 + (1.0 - order) * ((vec2(h1, h2) - 0.5) * 0.4 + wander);
            float d = length(point - f);
            if (d < nearest) {
                second = nearest;
                nearest = d;
                mine = c;
            } else if (d < second) {
                second = d;
            }
        }
    }
    float wall = mix(0.012, 0.25, wallKnob);
    float v = 1.0 - smoothstep(wall, wall + 1.5 * aa, 0.5 * (second - nearest));
    // Two greys meet in the middle of a wall, where v is 1, so they need no soft edge of their own.
    float glow = 0.18 * (1.0 - smoothstep(0.0, 0.8, nearest));
    return clamp(v + mix(glow, 0.12 + 0.7 * cellHash(mine, 77), shade) * (1.0 - v), 0.0, 1.0);
}

float shapeMembrane(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 p = q + vec2(travel, 0.0);
    if (gMore.x > 0.0 || gMore.y > 0.0 || gMore.z > 0.0) return membraneOrdered(p, k.x, clock, aa);
    vec2 cell = floor(p);
    vec2 f = p - cell;
    float nearest = 9.0, second = 9.0;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            ivec2 c = ivec2(cell) + ivec2(x, y);
            float h1 = cellHash(c, 11), h2 = cellHash(c, 23), h3 = cellHash(c, 37);
            int cycles = 40 + int(h3 * 60.0);
            vec2 wander = 0.3 * vec2(loopWave(clock, cycles, h1 * kTurn), loopWave(clock, cycles + 7, h2 * kTurn));
            vec2 point = vec2(float(x), float(y)) + 0.5 + (vec2(h1, h2) - 0.5) * 0.4 + wander;
            float d = length(point - f);
            if (d < nearest) {
                second = nearest;
                nearest = d;
            } else if (d < second) {
                second = d;
            }
        }
    }
    float wall = mix(0.012, 0.25, k.x);
    float v = 1.0 - smoothstep(wall, wall + 1.5 * aa, 0.5 * (second - nearest));
    return clamp(v + 0.18 * (1.0 - smoothstep(0.0, 0.8, nearest)) * (1.0 - v), 0.0, 1.0);
}

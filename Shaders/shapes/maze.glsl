// Maze: each tile holds two quarter-arcs; tiles turn a quarter on the beat, making new mazes.
// Knob A sets the line width; knob B how many turns happen per beat (0 = still).
// A turn takes about a third of the time between turns, so tiles swing rather than snap.
// Travel slides the maze sideways.
// Knob C, corners: the round arcs (the middle, where it rests) go straight, a maze of diagonals at the bottom,
// or square, a circuit board at the top (docs/design/maze.md).

// How far w is from the path round one corner of the tile (w = 0 there; the path joins the middles of the two
// sides that meet there). On a side it depends only on how far w is from that side's middle, the same both ways,
// so the lines of two tiles always meet.
float mazePath(vec2 w, float corners) {
    if (corners > 0.5) {
        // Two straight lines with a round bend between them; its radius goes from the whole arc to nothing. While a
        // tile swings, w runs past the corner: there the path closes round it, as the arc closes into its circle.
        float bend = 1.0 - corners;
        vec2 past = abs(w) - (0.5 - bend);
        return abs(length(max(past, 0.0)) + min(max(past.x, past.y), 0.0) - bend);
    }
    // From the arc to the straight line between its ends. Both are true distances; the mix of the two is
    // divided by how steep it is (never under 0.9 near the path), so the line keeps its width on the way.
    float straight = 1.0 - 2.0 * corners;
    float r = length(w);
    float across = (w.x + w.y) * 0.70710678;
    float steep = (1.0 - straight) * (1.0 - straight) + straight * straight
                  + 2.0 * straight * (1.0 - straight) * across / max(r, 1e-4);
    return abs(mix(r - 0.5, across - 0.35355339, straight)) / sqrt(max(steep, 0.25));
}

float shapeMaze(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 p = q + vec2(travel, 0.0);
    ivec2 c = ivec2(floor(p));
    vec2 f = fract(p) - 0.5;
    float era = floor(clock);
    int now = int(mod(era, kLoop));
    int before = int(mod(era - 1.0, kLoop));
    float from = step(0.5, cellHash(c, 1000 + before));
    float to = step(0.5, cellHash(c, 1000 + now));
    float swing = smoothstep(0.0, 0.35, clock - era);
    vec2 g = turn(f, mix(from, to, swing) * kTurn * 0.25);
    float d = min(abs(length(g - vec2(0.5)) - 0.5), abs(length(g + vec2(0.5)) - 0.5));
    if (gMore.x != 0.5) d = min(mazePath(vec2(0.5) - g, gMore.x), mazePath(vec2(0.5) + g, gMore.x));
    return lineOf(d, mix(0.03, 0.22, k.x), aa);
}

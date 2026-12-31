// Rain: columns of falling streaks, each column at its own speed, stacked like characters.
// Knob A sets how many columns are falling (each new one fades in); knob B the tail length.
// Travel slides the columns sideways; its own clock makes them fall.
// Strengthened 16 Nov 2026 (docs/design/shape-rain.md): a third of the columns fall at knob A 0,
// streaks a third of a column wide with a soft glow, a bright head on each, and tails that start as
// a visible streak.
float shapeRain(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec2 p = q + vec2(travel, 0.0);
    int column = int(floor(p.x));
    float across = abs(fract(p.x) - 0.5);
    ivec2 id = ivec2(column, 0);
    float h2 = cellHash(id, 82), h3 = cellHash(id, 83);
    // Which columns fall first: a golden-ratio step from column to column with a little hash on
    // top, so the falling columns are spread across the screen at every setting of knob A instead
    // of bunching on one side. It repeats every 64 columns, like the hash.
    float h1 = fract(float(column & 63) * 0.618034 + 0.3 * cellHash(id, 81));
    float on = clamp((mix(0.33, 1.10, k.x) - h1) * 10.0, 0.0, 1.0);
    if (on <= 0.0) return 0.0;
    // The fall repeats every `period` up the column; each column falls a whole number of
    // periods per clock loop, so the loop's wrap never shows. 152 to 372 periods a loop, in steps
    // of four, keeps the old falling speeds (0.59 to 1.45 units a second) with a drop every 4 units,
    // not every 6.
    const float period = 4.0;
    float speed = period * 4.0 * (38.0 + floor(h2 * 56.0)) / kLoop;
    float fall = clock * speed + h3 * period;
    float head = mod(fall, period);
    // How far above the head this point is, -0.5 to period - 0.5: the tail rises from 0 and the
    // head's glow spills a little below it.
    float d = mod(q.y + head + 0.5, period) - 0.5;
    // Each drop keeps its own length and brightness all the way down, in a cycle of four drops
    // up the column. A column falls a multiple of four periods per clock loop, so the cycle is
    // unchanged across the loop's wrap, and no drop changes as it falls. q.y + fall - d is a whole
    // number of periods for every point of one drop.
    int which = int(floor((q.y + fall - d) / period + 0.5)) & 3;
    float own = cellHash(ivec2(column, which), 84);
    float tail = min(mix(1.4, 3.3, k.y) * mix(0.8, 1.15, own), 3.4);
    float bright = mix(0.75, 1.0, cellHash(ivec2(column, which), 85));
    float t = max(d, 0.0) / tail;
    float front = clamp(d / (1.5 * aa) + 0.5, 0.0, 1.0);  // the head's leading edge, anti-aliased
    float streak = t < 1.0 ? front * (1.0 - t) * (1.0 - t) : 0.0;
    // The bright head, about a third of a unit tall at half brightness; it reaches exactly nothing
    // at the window's edge half a unit below, so no faint line shows there.
    float drop = max(exp(-d * d * 20.0) - exp(-5.0), 0.0) / (1.0 - exp(-5.0));
    float cells = 0.45 + 0.55 * bandOf(fract(q.y * 5.0), 0.75, 5.0 * aa);
    // The core's soft edge never reaches the column's edge, however small the columns get.
    float core = lineOf(across, 0.16, min(aa, 0.2));
    float glow = 1.0 - smoothstep(0.0, 0.5, across);  // reaches nothing at the column's edge
    float v = bright * (core * (0.6 * streak * cells + drop) + 0.35 * glow * glow * max(streak, drop));
    return on * min(v, 1.0);
}

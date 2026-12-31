// Palisade: hard-edged bars. Knob A is the share of each repeat that is lit;
// knob B slides each row of bars against the next, from straight bars into stairs and bricks.
// Travel moves the bars sideways. Its own knob C, row gap (27 Dec 2026, docs/design/shape-palisade.md),
// cuts the bars into rows with a dark gap between them; 0 = the rows touch.
float shapePalisade(vec2 q, vec2 k, float travel, float clock, float aa) {
    float rowPos = q.y + 0.5;
    float row = floor(rowPos);
    // The step from one row's offset to the next is eased over about two pixels.
    float ease = smoothstep(1.0 - 2.0 * aa, 1.0, rowPos - row);
    float shift = (k.y - 0.5) * (row + ease);
    float x = fract(q.x + travel + shift);
    float duty = mix(0.06, 0.94, k.x);
    float d = x < duty ? min(x, duty - x) : -min(x - duty, 1.0 - x);
    float v = clamp(d / (1.5 * aa) + 0.5, 0.0, 1.0);
    if (gMore.x > 0.0) {
        // Half a row's height: from just past the row's edge (no gap at all) down to a twentieth.
        float tall = mix(0.5 + 0.75 * aa, 0.05, gMore.x);
        v *= clamp((tall - abs(rowPos - row - 0.5)) / (1.5 * aa) + 0.5, 0.0, 1.0);
    }
    return v;
}

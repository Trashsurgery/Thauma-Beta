// Sync (oscillator hard sync, carried to space): the frame is cut into equal cells (the master
// period), and inside each cell the picture's own slice is read at a second period (the slave)
// that restarts at every cell's edge. Where the two periods disagree each cell is cut off early or
// late: a cell holds its slice squeezed and repeated with a part copy at its end, or only the
// first part of its slice stretched across it, with a hard cut at every restart, the comb-toothed
// look of a hard-synced oscillator. Sweep the ratio and the teeth change shape; at a ratio of one
// the picture comes back whole. The ratio breathes a little, once in 15 seconds, so the teeth
// creep. Replicate tiles the whole picture, every tile complete; Sync keeps each slice in its
// place and cuts it short or long. Knob A master (two to twelve cells), knob B ratio (a quarter of
// the cell, to four times round it; one is the plain picture), knob C window (hard cuts, to each
// cell fading back to the picture at its edges), knob D axis (across, down, or both: a grid of
// restarts). The amount fades it in. Thauma's own maths (hard sync: a phase reset at a second,
// independent period).
#define kSyncBreath (0.1 * uDetail)  // how far the ratio breathes either way

// The read position along one axis: the cell's start plus the slave's phase within the cell.
// Knob 6 Read (effect upgrades train G, 13 Nov 2026), a list of three ways the slave reads its
// slice: 0 fold (it runs back and forth, a mirror at every restart), 1 slide (it restarts from the
// slice's start, the old read, the middle of the knob), 2 grade (it eases out and back, a smooth
// wave, so the teeth have no hard edge inside the cell).
float syncRead(float x, float cells, float ratio) {
    float u = fract(x * cells);
    float phase = u * ratio;
    float slave = fract(phase);
    if (uChoice2.x == 0) slave = 1.0 - abs(2.0 * fract(0.5 * phase) - 1.0);
    else if (uChoice2.x == 2) slave = 0.5 - 0.5 * cos(kHalfTurn * phase);
    return (floor(x * cells) + slave) / cells;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float cells = floor(mix(2.0, 12.0, uKnob.x) + 0.5);
    // Knob 7 Tune (effect upgrades train J, 13 Nov 2026): the ratio's breath locked to the bar
    // (common.glsl tunePhase); its own fifteen-second clock in the middle.
    float ratio = 0.25 * pow(16.0, uKnob.y) * (1.0 + kSyncBreath * sin(tunePhase(uPhase, uChoice2.y) * kTurn));
    int axis = uChoice.w;  // 0 across, 1 down, 2 both
    vec2 at = uv;
    float edge = 0.5;  // how far from a cell's edge, 0..0.5 of the cell
    if (axis != 1) {
        at.x = syncRead(uv.x, cells, ratio);
        float u = fract(uv.x * cells);
        edge = min(edge, min(u, 1.0 - u));
    }
    if (axis != 0) {
        at.y = syncRead(uv.y, cells, ratio);
        float u = fract(uv.y * cells);
        edge = min(edge, min(u, 1.0 - u));
    }
    vec3 synced = texture(uPicture, at).rgb;
    // The window: near a cell's edge, back to the picture over a fifth of the cell at most.
    float w = uKnob.z > 0.0 ? smoothstep(0.0, 0.2 * uKnob.z, edge) : 1.0;
    return fadeIn(base, mix(base, synced, w), uAmount);
}

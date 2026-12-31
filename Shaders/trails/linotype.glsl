// Linotype (26 Oct 2026, docs/design/feedback-modes.md): the page of letters, one texel a slot of
// the grid (uLino.xy slots across and down). Each slot sits on the picture where the grid has
// drifted to (uLino.zw slots; Ticker: each line slid by its own share of uLinoTick) and holds
// which letter it shows: r its rank (letters.h: lightest first), g the brightness it was set at,
// a 1 once set. Press: the letter whose ink is nearest the memory's brightness there, kept until
// the brightness has moved more than uHold from the one it was set at (so small letters do not
// swap every pass and shimmer). Word: the word's letters in reading order (top line first), over
// and over. Typewriter: as Press, but only the slots the cursor passed this pass (uCursor: from
// and to, in slots in reading order, wrapping) are re-set, the rest keep theirs. Ticker: as Press
// on sliding lines. Joined after common.glsl; drawn each pass by engine_trails.cpp linotypeSide
// into the page's other picture.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uMemory;
uniform sampler2D uPage;
uniform vec4 uLino;       // slots across and down, how far the grid has drifted (slots)
uniform float uLinoTick;  // Ticker: how far its lines have slid (slots)
uniform float uInk[95];   // each rank's share of its cell inked
uniform int uWord[32];    // Word: its letters' ranks
uniform int uWordLength;
uniform vec2 uCursor;     // Typewriter: the slots re-set this pass, from (inclusive) to (exclusive)
uniform float uHold;
uniform int uFlavour;
uniform int uStart;

// Ticker: each line slides its own way (one and two slots' worth, left and right in turn).
float lineSlide(float row) {
    if (uFlavour != 3) return 0.0;
    float m = mod(row, 4.0);
    return uLinoTick * (m < 1.0 ? 1.0 : (m < 2.0 ? -2.0 : (m < 3.0 ? 2.0 : -1.0)));
}

void main() {
    vec2 grid = uLino.xy;
    vec2 slot = floor(vUV * grid);
    vec2 off = uLino.zw + vec2(lineSlide(slot.y), 0.0);
    vec2 centre = fract((slot + 0.5 - off) / grid);
    vec2 cell = 1.0 / grid;
    float l = 0.0;
    l += lum(texture(uMemory, centre).rgb);
    l += lum(texture(uMemory, clamp(centre + 0.25 * vec2(cell.x, cell.y), 0.0, 1.0)).rgb);
    l += lum(texture(uMemory, clamp(centre + 0.25 * vec2(-cell.x, cell.y), 0.0, 1.0)).rgb);
    l += lum(texture(uMemory, clamp(centre + 0.25 * vec2(cell.x, -cell.y), 0.0, 1.0)).rgb);
    l += lum(texture(uMemory, clamp(centre - 0.25 * cell, 0.0, 1.0)).rgb);
    l /= 5.0;
    vec4 was = texelFetch(uPage, ivec2(slot), 0);
    float order = (grid.y - 1.0 - slot.y) * grid.x + slot.x;  // reading order, top line first
    if (uFlavour == 1) {
        int n = max(uWordLength, 1);
        fragColor = vec4(float(uWord[int(mod(order, float(n)))]), l, 0.0, 1.0);
        return;
    }
    bool set = uStart == 1 || was.a < 0.5;
    if (uFlavour == 2) {
        float n = grid.x * grid.y;
        float from = mod(uCursor.x, n), to = mod(uCursor.y, n);
        bool passed = uCursor.y - uCursor.x >= n || (from <= to ? (order >= from && order < to) : (order >= from || order < to));
        set = set || passed;
    } else {
        set = set || abs(l - was.g) > uHold;
    }
    if (!set) {
        fragColor = was;
        return;
    }
    // The letter whose ink is nearest the brightness (full ink at 0.8 brightness and up; dim
    // trails, the most of a picture, still take real letters rather than dots: the square root).
    float want = sqrt(clamp(l / 0.8, 0.0, 1.0)) * uInk[94];
    int best = 0;
    float gap = 1e9;
    for (int r = 0; r < 95; ++r) {
        float d = abs(uInk[r] - want);
        if (d < gap) {
            gap = d;
            best = r;
        }
    }
    fragColor = vec4(float(best), l, 0.0, 1.0);
}

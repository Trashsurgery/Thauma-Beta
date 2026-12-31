// Granular (the picture from grains of time): the picture is rebuilt from hundreds of small soft
// round grains, each a patch of the picture from a slightly different recent moment and a slightly
// different place, laid one over another, as a sound is rebuilt from grains in granular synthesis.
// The grains sit on a jittered grid, each its own size and in its own place in the pile; each pixel
// gathers the four that can reach it, over the live picture. Each grain takes new values once a
// refresh (a second and a half; the engine's clock counts them), at its own moment in the cycle so
// they never change together, and slides to them over 0.3 s, so nothing cuts. Still parts look
// almost as they are; moving parts become a cloud of moments. Knob A grain size (0.005 to 0.4
// screen heights; 0.02 to 0.12 before 15 Nov 2026), knob B time spread (each grain up to 0 to 8
// seconds back, never past the history recorded so far; 2 before), knob C scatter (how far a
// grain's patch comes from, up to four grains on a curve; half a grain before), knob D mode: forgery (large grains near a
// tenth of the screen's height, barely moved, half a second back at most, refreshed every four
// seconds, each a few degrees off in hue and a few percent in brightness: the picture looks like
// itself but not quite, a copy of a copy), grain (as above), cloud (half the size, twice the
// scatter, edges soft all the way in) and stutter (each grain's moment a whole number of quarter
// seconds back). The amount fades it in. Thauma's own maths (granular synthesis carried from sound
// to picture).
// Flagship lift, round two (13 Nov 2026; knob 6 colour drift came from the upgrades' train I the
// same day and stays as built there). Knob 7 breathe (rests at 0): the grains shrink to a dot on the downbeat
// and grow back over the bar, the live picture showing between them in the pulse. Knob 8 zoom
// (rests at the middle): each grain's patch magnified about the grain's own centre, up to twice
// at the right (every grain a small lens), or shrunk to half at the left so each holds more of the
// picture. Knob 9 shape (a choice, rests on round): round grains, square ones, ribbons lying across
// or ribbons standing up.
const float kGrainSlide = 0.2;
// The biggest grain reaches this far, in grain spacings (each grain 75% to all of it): short of
// the nearest grain left out of the four gathered (at least 0.85 away, the centres being jittered
// by 0.15 at most), so no edge is cut. Where no grain reaches, the live picture shows.
#define kGrainReach (0.84 * exp2(min(uDetail - 0.5, 0.0)))  // of a refresh: the 0.3 s a grain takes to move to its new values

// A grain's values at generation n: its time back (0..1 of the spread), its patch's offset (a
// point in the unit disc) and two more for forgery's drift.
vec4 grainDraw(ivec2 cell, float n, uint salt) {
    uint s = mixBits(uint(mod(n, 4096.0)) * 0x9e3779b9u + salt);
    return vec4(cellRandom(cell, s), cellRandom(cell, s + 1u), cellRandom(cell, s + 2u), cellRandom(cell, s + 3u));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int mode = uChoice.w;  // 0 forgery, 1 grain, 2 cloud, 3 stutter
    // Since Athron's test notes (15 Nov 2026; look format 19 moves old looks): grains 0.005 to 0.4 of the
    // screen height (0.02 to 0.12 before), the time spread up to 8 seconds back (2), the scatter up to
    // four grains (half a grain), on a curve so the old range keeps the knob's first third.
    float size = mix(0.005, 0.4, uKnob.x);
    float sizeOld = clamp((uKnob.x - 0.015 / 0.395) / (0.1 / 0.395), 0.0, 1.0);  // forgery keeps the old knob
    float spread = 8.0 * uKnob.y;
    float scatter = 8.0 * uKnob.z * uKnob.z;
    float soft = 0.55;  // where a grain's soft edge starts, of its reach
    float cycles = uPhase;  // refreshes
    if (mode == 0) {
        size = mix(0.08, 0.12, sizeOld);  // large grains whatever the size knob, near 0.1
        scatter *= 0.1;
        spread = min(spread, 0.5);
        cycles = uPhase * (1.5 / 4.0);  // one refresh every four seconds
    } else if (mode == 2) {
        size *= 0.5;
        scatter *= 2.0;
        soft = 0.0;
    }
    // The time spread never reaches past the history recorded so far (16 Nov 2026): just after the
    // effect is switched on the rings hold only a few seconds, and grains sent further back all stood
    // on the same oldest picture, so neighbouring patches met in hard edges along the grid. Now the
    // spread grows with the history, each grain easing back to its own moment as the rings fill.
    float recorded = max(uFastSince + float(max(uFastFilled - 1, 0)) / uFastRate,
                         uSlowSince + float(max(uSlowFilled - 1, 0)) / uSlowRate);
    spread = min(spread, recorded);
    // Grain Overlap above the middle stops growing the grains (they would be cut off by the grid)
    // and softens their edges instead.
    soft *= 1.0 - 1.6 * max(uDetail - 0.5, 0.0);
    // Breathe: the grains' reach, 1 between the downbeats, down to 0.3 on them at the top.
    // Deeper since 15 Nov 2026: down to 0.05 (0.3 before).
    float breathe = 1.0 - uKnob2.y * 0.95 * (0.5 + 0.5 * cos(kTurn * uBarPhase));
    float zoom = exp2(4.0 * (uKnob2.z - 0.5));  // a quarter to four times about the grain's centre (half to twice before 15 Nov 2026)
    int shape = uChoice2.w;  // 0 round, 1 square, 2 ribbon across, 3 ribbon up
    vec2 p = toPlane(uv);
    vec2 q = p / size;
    ivec2 c0 = ivec2(floor(q - 0.5));
    // The four grains that can reach this pixel, each a soft disc of its own size, laid one over
    // another in an order of their own (so they read as round patches, not as tiles), over the
    // live picture.
    vec3 col[4];
    float alpha[4], depth[4];
    for (int k = 0; k < 4; ++k) {
        ivec2 cell = c0 + ivec2(k & 1, k >> 1);
        vec2 centre = (vec2(cell) + 0.5 + 0.3 * (vec2(cellRandom(cell, 11u), cellRandom(cell, 12u)) - 0.5)) * size;
        float reach = kGrainReach * size * mix(0.75, 1.0, cellRandom(cell, 14u)) * breathe;
        vec2 rel = p - centre;
        float d;
        if (shape == 1) d = max(abs(rel.x), abs(rel.y)) / reach;
        else if (shape == 2) d = max(abs(rel.x) * 0.5, abs(rel.y) * 1.6) / reach;
        else if (shape == 3) d = max(abs(rel.x) * 1.6, abs(rel.y) * 0.5) / reach;
        else d = length(rel) / reach;
        alpha[k] = 1.0 - smoothstep(soft, 1.0, d);
        depth[k] = cellRandom(cell, 15u);
        col[k] = base;
        if (alpha[k] <= 0.0) continue;
        // This grain's refresh: its own moment in the cycle, sliding from the last values to the new.
        float at = cycles + cellRandom(cell, 13u);
        float gen = floor(at);
        float slide = smoothstep(0.0, kGrainSlide, at - gen);
        vec4 g = grainDraw(cell, gen, 21u);
        if (slide < 1.0) g = mix(grainDraw(cell, gen - 1.0, 21u), g, slide);
        float back = spread * g.x;
        if (mode == 3) back = 0.25 * floor(back / 0.25 + 0.5);
        float ang = kTurn * g.y, rad = sqrt(g.z);
        vec2 off = scatter * 0.5 * size * rad * vec2(cos(ang), sin(ang));
        // The fast ring alone while it reaches (two reads), both rings past it.
        // Zoom: the patch read about the grain's centre, magnified or shrunk.
        vec2 from = clamp(toUV(centre + rel / zoom - off), 0.0, 1.0);
        col[k] = back < 0.7 ? pastFast(from, back) : pastAny(from, back);
        // Knob 6 Colour Drift (effect upgrades train I, 13 Nov 2026): the grain's colour from another
        // moment than its light. Its own moment in the middle; to the right its hue and colourfulness
        // come from further back still (by up to the time spread, at least half a second), to the
        // left from the live picture, so the grains' shapes are of the past but their colours of now.
        if (abs(uKnob2.x - 0.5) > 1e-4) {
            vec3 tone = uKnob2.x < 0.5 ? texture(uPicture, from).rgb : pastAny(from, back + (uKnob2.x - 0.5) * 2.0 * max(spread, 0.5));
            vec3 own = linearToLab(col[k]), other = linearToLab(tone);
            col[k] = mix(col[k], labToLinear(vec3(own.x, other.yz)), abs(uKnob2.x - 0.5) * 2.0);
        }
        if (mode == 0) {
            // Forgery's drift: up to four degrees of hue and 3% of brightness, the grain's own.
            col[k] = turnHue(col[k], radians(8.0) * (g.w - 0.5)) * (1.0 + 0.06 * (g.y - 0.5));
        }
    }
    // Deepest first: a fixed four-place sort.
    for (int pass = 0; pass < 3; ++pass)
        for (int k = 0; k < 3 - pass; ++k)
            if (depth[k] > depth[k + 1]) {
                float t = depth[k]; depth[k] = depth[k + 1]; depth[k + 1] = t;
                t = alpha[k]; alpha[k] = alpha[k + 1]; alpha[k + 1] = t;
                vec3 v = col[k]; col[k] = col[k + 1]; col[k + 1] = v;
            }
    vec3 c = base;
    for (int k = 0; k < 4; ++k) c = mix(c, col[k], alpha[k]);
    return fadeIn(base, c, uAmount);
}

// Lasso: a glowing wire traced by two oscillators, one a step faster than the other.
// Knob A sets the speed ratio. Only whole ratios close the wire, so between two whole
// ratios the two closed wires cross-fade. Knob B sets the phase between the oscillators;
// travel keeps turning the phase.
// The wire's 160 points are worked out once a frame on the processor (engine.cpp, shapes.cpp
// lassoPath) and handed over as a picture (review of 9 Nov 2026, Athron's 6a): rows 0 and 2 hold
// the two wires' points (x, y), rows 1 and 3 a ball (centre, radius) round each run of eight
// segments, so a pixel far from a run skips it, as Moth's path does. Until then every pixel walked
// all 160 segments itself, twice while ratios cross-fade: the costliest shape by far.
// Its own knob C (gMore.x, 27 Dec 2026), weight: a wider wire, its glow round it as before.
uniform sampler2D uLassoPath;

const int kLassoChunk = 8;    // segments a ball covers; must match shapes.cpp
const int kLassoChunks = 20;  // balls, so kLassoChunk * kLassoChunks segments; must match shapes.cpp

const float kLassoGrowth = 0.078;  // how much further out the wire's edge lies at full weight

float lassoDistance(vec2 q, int wire, float aa) {
    // Past `reach` the wire adds less than one 8-bit step: its glow 0.35 exp(-22 d) is under 1/255
    // from 0.204 on, and its line ends at 0.012 + 1.5 aa. A run whose ball is farther is skipped,
    // and what it would have added the picture could not show.
    float reach = max(0.21, 0.012 + 1.5 * aa);
    if (gMore.x > 0.0) reach += kLassoGrowth * gMore.x;
    float best = 1e9;
    for (int c = 0; c < kLassoChunks; ++c) {
        vec4 ball = texelFetch(uLassoPath, ivec2(c, wire * 2 + 1), 0);
        if (length(q - ball.xy) > ball.z + reach) continue;
        int first = c * kLassoChunk;
        vec2 last = texelFetch(uLassoPath, ivec2(first, wire * 2), 0).xy;
        for (int i = 1; i <= kLassoChunk; ++i) {
            vec2 point = texelFetch(uLassoPath, ivec2(first + i, wire * 2), 0).xy;
            best = min(best, segmentDistance(q, last, point));
            last = point;
        }
    }
    return best;
}

float lassoWire(float d, float aa) {
    if (gMore.x > 0.0) {
        float grown = kLassoGrowth * gMore.x;
        return lineOf(d, 0.012 + grown, aa) + 0.35 * exp(-max(d - grown, 0.0) * 22.0);
    }
    return lineOf(d, 0.012, aa) + 0.35 * exp(-d * 22.0);
}

float shapeLasso(vec2 q, vec2 k, float travel, float clock, float aa) {
    // The knob's ratio picks the two wires (the processor drew them for this knob and travel);
    // between whole ratios they cross-fade.
    float ratio = 1.0 + 5.0 * k.x;
    float whole = floor(ratio);
    float between = smoothstep(0.2, 0.8, ratio - whole);
    float v = 0.0;
    if (between < 1.0) v += (1.0 - between) * lassoWire(lassoDistance(q, 0, aa), aa);
    if (between > 0.0) v += between * lassoWire(lassoDistance(q, 1, aa), aa);
    return clamp(v, 0.0, 1.0);
}

// Halo: concentric rings. Knob A widens thin rings into solid discs;
// knob B (centre = even) fades the rings towards the edge or towards the middle.
// Travel sends the rings outwards.
// Its own knobs (27 Dec 2026, docs/design/shape-halo.md): C, arms, joins the rings into one to six
// spiral arms either way (centre = none); D, rings, leaves only the innermost few (0 = endless).

// How many rings the Rings knob leaves: one at the top, two half way, more the further down, past the
// edge of any screen near 0. It stands a little on whole numbers and glides between. Nest asks it too.
float ringCount(float knob) {
    float n = 1.0 / clamp(knob, 1e-4, 1.0);
    float whole = floor(n);
    return whole + clamp((n - whole - 0.1) / 0.8, 0.0, 1.0);
}

// One where a single ring is left, 0 from two up: a single ring at full width closes to a solid piece.
float ringAlone(float count) { return clamp(2.0 - count, 0.0, 1.0); }

// The picture inside the last ring's edge.
float ringsEnd(float d, float count, float aa) { return clamp((count - d) / (1.5 * aa) + 0.5, 0.0, 1.0); }

// The rings joined into `arms` arms (none = 0, below 0 the other way); `around` is the angle in turns.
// Arms slant the bands, so towards the middle they cross a pixel ever faster: the edge softens with
// them, and in the last pixel or two, where all the arms meet, the picture is their average.
float haloArms(float r, float around, float travel, float arms, float knobA, float alone, float aa) {
    float own = aa * length(vec2(1.0, arms / (kTurn * max(r, 1e-4))));
    float width = mix(0.05, mix(0.95, 1.0, alone), knobA);
    // A single ring at full width reaches past its softened edges, so nothing shows where it closes.
    float past = 1.5 * own * alone * smoothstep(0.9, 1.0, knobA);
    float v = bandOf(fract(r - travel + arms * around), width + past, own);
    return mix(v, width, smoothstep(0.35, 0.8, own - aa));
}

float shapeHalo(vec2 q, vec2 k, float travel, float clock, float aa) {
    float r = length(q);
    float v;
    if (gMore.x == 0.5 && gMore.y == 0.0) {
        v = bandOf(fract(r - travel), mix(0.05, 0.95, k.x), aa);
    } else {
        float count = gMore.y > 0.0 ? ringCount(gMore.y) : 1e9;
        float alone = ringAlone(count);
        float arms = (gMore.x - 0.5) * 12.0;  // -6 to 6
        float lower = floor(arms);
        float between = smoothstep(0.2, 0.8, arms - lower);
        float around = r > 1e-6 ? atan(q.y, q.x) / kTurn : 0.0;
        v = 0.0;
        if (between < 1.0) v += (1.0 - between) * haloArms(r, around, travel, lower, k.x, alone, aa);
        if (between > 0.0) v += between * haloArms(r, around, travel, lower + 1.0, k.x, alone, aa);
        v *= ringsEnd(r, count, aa);
    }
    float f = (k.y - 0.5) * 2.0;
    float glow = exp(-r * 0.45);
    float fall = f >= 0.0 ? mix(1.0, glow, f) : mix(1.0, 1.0 - 0.85 * glow, -f);
    return v * fall;
}

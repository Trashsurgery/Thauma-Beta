// Ghosteye (hidden-picture stereogram): the picture as a single-image stereogram. Strips of its own
// colours repeat across the screen, the repeat a little shorter wherever the picture is bright, so a
// viewer who looks through the screen (eyes relaxed, as if at something far behind it) sees the
// picture's bright shapes float out in depth. Each pixel takes the colour of the pixel one repeat
// to its left, the repeat measured where it stands, all the way back to the first strip at the
// left edge, which holds the pattern. Depth is the softened lightness, so only shapes, not fine
// detail, stand out. Knob A pop (how far the shapes stand out), knob B strip width (0.06 to 0.32 of
// the screen's width; 0.06 to 0.16 is the comfortable range for eyes apart, wider is a big
// repeating wallpaper), knob C pattern (a narrow slice of the picture stretched across the strip,
// coloured noise, both, random dots, or marbled bands), knob D invert (bright parts forward, or
// dark parts forward). The amount fades it in. Thauma's own shader from the textbook
// (single-image stereograms, Thimbleby, Inglis and Witten, 1994): the repeat is found stepping back
// from each pixel rather than building rows left to right, which reads the same.
//
// The rework (Athron's test notes, 15 Nov 2026; docs/design/effects-t1-geometry.md): strips twice
// as wide at the top, two more patterns, and knobs 6 to 9, each resting at the old picture:
// 6 "depth from" (what hides in the strips: brightness, the picture's outlines, rings rolling out
// from the middle on the beat, or warm colours forward), 7 "drift" (two-way, the pattern slides
// through the strips at a speed that follows the tempo, the hidden shape held still; the clock is
// uPhase, in strips), 8 "colours" (the pattern as it is, rainbow, neon, mono, or "reveal", which
// tints each pixel by its own depth so the hidden shape shows to anyone), 9 "pulse" (the hidden
// shape pumps toward you on every beat).
const int kGhostSteps = 34;       // steps back at most: the narrowest strip at the most pop (0.5, pulse included) needs 34
#define kGhostSlice (0.25 * exp2((uDetail - 0.5) * 2.0))   // the share of the picture's width the picture pattern shows

// The depth's and the tint's softness: the halved pictures 2 and 3 as they are on a 1080-line
// picture, the same share of the screen at every size (ghosteye-1, 12 Nov 2026).
#define kGhostDepthLevel halvedLevelOf(uBlurSigma[2] * uPixelScale)
#define kGhostTintLevel halvedLevelOf(uBlurSigma[3] * uPixelScale)

const float kTau = 6.283185307;

// Rings rolling out from the middle, one ring a beat, on the bar clock (64 beats round, a whole
// number of rings, so the wrap never jumps): 0..1.
float ghostRings(vec2 at) {
    float beats = (uBarCount + uBarPhase) * 4.0;
    float r = length(toPlane(at));
    return 0.5 + 0.5 * cos(kTau * (r * 6.0 - beats));
}

// How far forward the picture stands at `at`, 0..1, from what knob 6 picks.
float ghostDepth(vec2 at, float level) {
    int from = uChoice2.x;
    float l;
    if (from == 1) {
        // The outlines: where the softened picture differs from a softer one.
        float a = lum(halvedAt(level, at, false)), b = lum(halvedAt(level + 1.5, at, false));
        l = smoothstep(0.01, 0.12, abs(a - b) / (0.15 + b));
    } else if (from == 3) {
        // Warm colours forward, cool ones back, the lightness keeping a share.
        vec3 c = halvedAt(level, at, false);
        float warm = (c.r - c.b) / (lum(c) + 0.08);
        l = smoothstep(-0.6, 0.9, warm) * smoothstep(0.0, 0.25, lum(c));
    } else {
        l = smoothstep(0.02, 0.6, lum(halvedAt(level, at, false)));
        if (from == 2) l = mix(ghostRings(at), l, 0.35) * (0.4 + 0.6 * l);
    }
    return uChoice.w == 1 ? 1.0 - l : l;
}

// The pattern at `f` across the first strip (0..1), at height `y`, inked by `tint`: its colour, and
// in .a its own shape as 0..1 (dark to light, whatever the picture's brightness), which knob 8 recolours.
vec4 ghostPattern(float f, float y, vec3 tint) {
    int kind = uChoice.z;
    vec3 slice = texture(uPicture, vec2(0.5 + (f - 0.5) * kGhostSlice, y)).rgb;
    float sliceShape = smoothstep(0.0, 2.0 * lum(tint) + 0.02, lum(slice));
    if (kind == 0) return vec4(slice, sliceShape);
    float grain = exp2((uDetail - 0.5) * 2.0);
    vec3 ink = max(tint, vec3(0.03));
    if (kind == 3) {
        // Random dots: one dot to a cell, 12 cells across the strip, some cells empty.
        vec2 p = vec2(f * 12.0, y * 60.0) * grain;
        ivec2 c = ivec2(floor(p));
        vec2 centre = vec2(0.33) + 0.34 * vec2(cellRandom(c, 21u), cellRandom(c, 23u));
        float on = step(0.35, cellRandom(c, 29u));
        float d = length(fract(p) - centre);
        float dot_ = on * (1.0 - smoothstep(0.24, 0.32, d));
        return vec4((0.12 + 1.6 * dot_) * ink, dot_ * (0.6 + 0.4 * cellRandom(c, 31u)));
    }
    if (kind == 4) {
        // Marbled bands: stripes across the strip, bent by soft noise.
        vec2 p = vec2(f * 3.0, y * 9.0) * grain;
        float bend = softNoise(p, 31u) + 0.5 * softNoise(p * 2.3, 37u);
        float band = 0.5 + 0.5 * sin(kTau * (f * 2.0 + 1.6 * bend));
        return vec4((0.15 + 1.4 * band * band) * ink, band);
    }
    // Coloured noise fixed to the strip: 12 cells across it, 60 down the screen, coloured by the
    // softened picture where the chain began, so every repeat carries the same colour.
    // Pattern Coverage sets the noise's grain too, coarse to fine, the middle as before: on the noise
    // pattern alone it did nothing (its fifth-knob job, his "merge the fifth knob jobs on green", 12 Nov 2026).
    vec2 cell = vec2(f * 12.0, y * 60.0) * grain;
    float n = 0.6 * softNoise(cell, 7u) + 0.4 * softNoise(cell * 2.7, 11u);
    vec3 noise = (0.25 + 1.5 * n) * ink;
    float noiseShape = smoothstep(0.15, 0.85, n);
    return kind == 1 ? vec4(noise, noiseShape) : vec4(mix(slice, noise, 0.5), mix(sliceShape, noiseShape, 0.5));
}

// Knob 8: the pattern recoloured from its shape `v` (0..1). `f` and `y` place it in the first strip,
// `tint` is the colour it was inked with, `depth` is the depth where the pixel itself stands (reveal).
// Every choice but reveal reads only what every repeat shares, so the hidden shape still fuses.
vec3 ghostColours(vec3 c, float v, float f, float y, vec3 tint, float depth) {
    int mode = uChoice2.z;
    if (mode == 0) return c;
    float lit = 0.55 + 0.45 * smoothstep(0.0, 0.35, lum(tint));  // the picture's light keeps a share
    if (mode == 1) {
        // Rainbow: the pattern's shape walks round the wheel, full colour, darker where it is dark.
        float h = fract(v * 1.3 + y * 0.4 + f * 0.1);
        vec3 hue = 0.5 + 0.5 * cos(kTau * (h + vec3(0.0, 0.333, 0.667)));
        return hue * hue * (0.12 + 0.95 * v) * lit;
    }
    if (mode == 2) {
        // Neon: thin bright contour lines of the pattern's shape on near black, magenta to cyan.
        float bands = fract(v * 4.0);
        float line = (1.0 - smoothstep(0.0, 0.09, min(bands, 1.0 - bands))) * smoothstep(0.04, 0.14, v);
        vec3 hue = mix(vec3(1.0, 0.05, 0.6), vec3(0.05, 0.9, 1.0), smoothstep(0.2, 0.8, fract(v * 1.7 + y * 0.5)));
        return hue * (0.012 + 1.3 * line) * lit;
    }
    if (mode == 3) return vec3(v * v * (0.15 + 0.85 * lit));  // mono: the shape alone, grey
    // Reveal: the hidden shape shows in plain sight, a cool-to-hot tint by the depth here.
    vec3 cool = vec3(0.1, 0.3, 1.0), hot = vec3(1.0, 0.4, 0.05);
    float t = smoothstep(0.05, 0.6, depth);
    return (0.04 + 1.8 * c) * mix(cool, hot, t) * (0.6 + 0.8 * t);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float S = mix(0.06, 0.32, uKnob.y);
    // Knob 9, pulse: the shapes are furthest forward on the beat itself and settle back through it,
    // a rise over the last 0.08 of the beat before. Each pulse shifts the strips, and with wide strips
    // that is a light and dark swing across a part of the screen: one a beat up to 168 beats a
    // minute (2.8 a second), then one every two beats, then every bar, so never past the flash limit.
    // While drift moves (up to 1.25 strips, so swings, a second) the pulse keeps to 1.7 a second, so
    // the two together stay under 3.
    float pulses = 4.0, most = uPhase != 0.0 ? 1.7 : 2.8;
    for (int i = 0; i < 2; ++i)
        if (pulses / max(uBarSeconds, 1e-3) > most) pulses *= 0.5;
    float beat = fract(uBarPhase * pulses);
    float swell = max(exp(-4.0 * beat), smoothstep(0.92, 1.0, beat));
    float pop = min(mix(0.05, 0.35, uKnob.x) * (1.0 + 1.2 * uKnob2.w * swell), 0.5);
    float x = uv.x;
    float depthLevel = kGhostDepthLevel;
    for (int i = 0; i < kGhostSteps; ++i) {
        if (x < S) break;
        x -= S * (1.0 - pop * ghostDepth(vec2(x, uv.y), depthLevel));
    }
    float f = clamp(x / S, 0.0, 1.0);  // across the first strip
    // Knob 7, drift: the pattern slides through the strips; the depth chain is untouched, so the
    // hidden shape stays put while its surface flows. The clock rests at 0 at the middle (the engine
    // glides it home there), where nothing is added.
    if (uPhase != 0.0) f = fract(f + uPhase);
    vec3 tint = halvedAt(kGhostTintLevel, vec2(x, uv.y), false);
    vec4 pattern = ghostPattern(f, uv.y, tint);
    vec3 full = pattern.rgb;
    if (uChoice2.z != 0) full = ghostColours(full, pattern.a, f, uv.y, tint, uChoice2.z == 4 ? ghostDepth(uv, depthLevel) : 0.0);
    return fadeIn(base, full, uAmount);
}

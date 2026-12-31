// Effects, part 2 (after Shaders/common.glsl): what every effect shares. Each effect file then
// defines `vec3 runEffect(vec2 uv)`, and effects/main.glsl writes its result.

uniform sampler2D uPicture;  // the picture arriving at this effect, linear light
uniform float uAmount;       // 0..1, already faded in or out by the on/off switch
uniform float uDetail; // effect-specific extension, legacy value at 0.5
uniform vec4 uKnob;          // the effect's own knobs, 0..1
uniform ivec4 uChoice;       // for knobs that pick from a list: which choice
uniform vec4 uKnob2;         // own knobs 6 to 9 (a recipe's `more`), 0..1: .x is knob 6
uniform ivec4 uChoice2;      // and which choice, for those that pick from a list
uniform vec4 uKnob3;         // own knobs 10 to 12 (16 Nov 2026), 0..1: .x is knob 10, .w unused
uniform ivec4 uChoice3;      // and which choice
uniform float uPhase;        // the effect's own running clock (its speed knob sets the pace)
uniform float uClockRate;    // how fast uPhase moved over the last step, turns a second (recipes only; 14 Nov 2026)
uniform int uFrame;          // counts frames, for grain
uniform float uPixelScale;   // picture height / 1080, so sizes in pixels mean 1080p pixels

// The picture history: two rings of past pictures. Slice 0 is the newest.
uniform sampler2DArray uFast;  // about a second, half size
uniform sampler2DArray uSlow;  // sixteen seconds, quarter size
uniform int uFastSlices, uSlowSlices;
uniform int uFastHead, uSlowHead;      // layer of the newest slice
uniform int uFastFilled, uSlowFilled;  // slices recorded so far
uniform float uFastRate, uSlowRate;    // slices a second
uniform float uFastSince, uSlowSince;  // seconds since each ring's newest slice was taken
// The fast ring's newest step: the picture before the newest one lies uFastStep slices back (a
// frame may write its picture more than once; 0 until there are two pictures), and
// uFastStepSeconds is the real time between those two pictures.
uniform int uFastStep;
uniform float uFastStepSeconds;
uniform float uBarSeconds;  // one bar (four beats) at the tempo
uniform float uBarPhase;    // 0..1 through the bar, from the tempo
uniform float uBarCount;    // whole bars since the start, counting 0 to 15 and round again

uniform sampler2D uExtra;  // a second picture some effects need (Halation's glow)

// A keeping effect's own picture (EffectInfo::keepsPicture, docs/design/effect-keep.md), at half
// size: in its keep pass (effects/keep_main.glsl) last frame's, in its own pass this frame's.
uniform sampler2D uKeep;
uniform vec2 uKeepTexel;  // one texel of it, in picture coordinates (0..1)
uniform float uKeepDt;    // this frame's time, seconds (at most a tenth), for the keep step's rates
uniform float uKeepClock; // the seconds of uKeepDt added up, wrapping at 4096: a clock that moved by uKeepDt

// Veil's, Tilt's and Phosphor's blur (Engine::runBlur): the picture halved again and again into
// uBlur0 to uBlur4, and the smallest one it needed (uBlurTop) blurred across and down.
uniform sampler2D uBlur0, uBlur1, uBlur2, uBlur3, uBlur4;
uniform int uBlurTop;          // the level that was blurred, 0 (half size) to 4
uniform float uBlurSigma[5];   // how soft each level is just from halving, in pixels of this picture
uniform float uBlurWide;       // how soft the blurred level is, in pixels
uniform float uBlurWant;       // the blur the knob asked for, in pixels (at most uBlurWide)

// The Measures part (src/measures.h), for effects that read it: numbers about the picture arriving
// at the first such effect, a frame late. Positions are 0..1 picture coordinates, speeds screen
// heights a second.
uniform vec4 uMeasure;         // where the light sits (x, y), the mean lightness, how fast the picture moves
uniform vec2 uFlow;            // the picture's mean motion, across and up
uniform vec3 uMotionCentroid;  // where the change is (x, y), and the mean change in lightness a second
uniform vec2 uHueLight[24];    // each hue family's mean lightness and the share of the picture it covers (bin 0 red)
uniform vec3 uPeaks[4];        // the four brightest places (x, y) and their lightness, brightest first
uniform vec4 uFollow;          // this effect's own follower on the processor: where it is (x, y) and its speed
uniform vec4 uPegs[4];         // this effect's four followers: where (x, y), weight, speed up

// Preserve the original response through 75%, then smoothly extend its upper reach.
// Only opt-in effects use this; stored controls remain normalized and defaults unchanged.
float extendedReach(float value, float maximum) {
    float top = max((value - 0.75) * 4.0, 0.0);
    return value + (maximum - 1.0) * top * top;
}

// Brings an effect in from faint to plain: the effect's full result is mixed with the picture
// in OkLab, where equal steps look equal, so 10% looks like a tenth of the way.
vec3 fadeIn(vec3 base, vec3 full, float amount) {
    if (amount <= 0.0) return base;
    if (amount >= 1.0) return full;
    return labToLinear(mix(linearToLab(base), linearToLab(full), amount));
}

// A rack entry's picture laid over the picture arriving at it, by the entry's blend (the list in
// effects.h, CustomBlend): 0 mix (the entry's picture as it is), 1 add, 2 screen, 3 multiply,
// 4 difference, 5 lighten, 6 darken, 7 overlay, 8 soft light, 9 colour (the entry's colour on
// the arriving lightness), 10 luminosity (the entry's lightness under the arriving colour).
// Overlay and soft light work on 0..1, as they are made for; the rest keep light past white.
vec3 blendPictures(vec3 base, vec3 over, int mode) {
    mode = mode % 23;
    if (mode == 1) return base + over;
    if (mode == 2) return base + over - min(base, vec3(1.0)) * over;
    if (mode == 3) return base * over;
    if (mode == 4) return abs(base - over);
    if (mode == 5) return max(base, over);
    if (mode == 6) return min(base, over);
    if (mode == 7 || mode == 8) {
        vec3 b = clamp(base, 0.0, 1.0), o = clamp(over, 0.0, 1.0);
        if (mode == 7) return mix(2.0 * b * o, 1.0 - 2.0 * (1.0 - b) * (1.0 - o), step(0.5, b));
        return (1.0 - 2.0 * o) * b * b + 2.0 * o * b;
    }
    if (mode == 9 || mode == 10) {
        vec3 b = linearToLab(max(base, vec3(0.0))), o = linearToLab(max(over, vec3(0.0)));
        return mode == 9 ? labToLinear(vec3(b.x, o.yz)) : labToLinear(vec3(o.x, b.yz));
    }
    if (mode == 11) return max(base + clamp(over, 0.0, 1.0) - 2.0 * min(base, vec3(1.0)) * clamp(over, 0.0, 1.0), vec3(0.0));
    if (mode == 12) return max(base - over, vec3(0.0));
    if (mode == 13) return mix(base, over, smoothstep(0.35, 0.65, linearToLab(over).x));
    if (mode == 14) return base * clamp(linearToLab(over).x, 0.0, 1.0);
    if (mode == 16) return mix(base, over, clamp(linearToLab(over).x, 0.0, 1.0));
    if (mode == 17) {
        vec3 b = clamp(base, 0.0, 1.0), o = clamp(over, 0.0, 1.0);
        return mix(2.0 * b * o, 1.0 - 2.0 * (1.0 - b) * (1.0 - o), step(0.5, o));
    }
    if (mode == 18 || mode == 19) {
        vec3 b = clamp(base, 0.0, 1.0), o = clamp(over, 0.0, 1.0), r;
        for (int i = 0; i < 3; ++i)
            r[i] = mode == 18 ? (b[i] <= 0.0 ? 0.0 : (o[i] >= 1.0 ? 1.0 : min(1.0, b[i] / (1.0 - o[i]))))
                              : (b[i] >= 1.0 ? 1.0 : (o[i] <= 0.0 ? 0.0 : max(0.0, 1.0 - (1.0 - b[i]) / o[i])));
        return r;
    }
    if (mode == 20) {
        vec3 b = linearToLab(base), o = linearToLab(over);
        float chroma = length(o.yz);
        vec2 ab = chroma > 1e-6 ? o.yz * length(b.yz) / chroma : b.yz;
        return mix(base, labToLinear(vec3(b.x, ab)), smoothstep(0.02, 0.06, chroma));
    }
    if (mode == 21) return base * (1.0 + 2.0 * lum(min(over, vec3(1.0))));
    if (mode == 22) return mix(base, over, smoothstep(0.02, 0.25, lum(over)));
    return over;
}

// The original IDs are the unchanged "50" copies. The appended unsuffixed modes reach
// their classic result halfway, then return towards the clean incoming effect picture.
vec3 composeBlend(vec3 base, vec3 over, int mode, float amount) {
    vec3 classic = blendPictures(base, over, mode);
    if (mode < 23) return fadeIn(base, classic, amount);
    return amount <= 0.5 ? fadeIn(base, classic, 2.0 * amount) : fadeIn(classic, over, 2.0 * amount - 1.0);
}

// For effects whose strength is a quantity of their own (block size, glow): below `knee` the
// effect fades in as a mix (so 10% still looks like a tenth), above it the effect is fully there
// and the amount drives the quantity instead. The share of the mix:
float fadeShare(float amount, float knee) { return clamp(amount / knee, 0.0, 1.0); }

// How much of the effect's own range the amount gives: `least` at nothing, all of it at full.
float driven(float amount, float least) { return mix(least, 1.0, amount); }

float maxChannel(vec3 c) { return max(c.r, max(c.g, c.b)); }

// A fixed 4 by 4 pattern of thresholds (0..1, an ordered dither), fixed to the screen so a still
// picture never shimmers. Terrace's dither, Inkwash's dither and Shafts' steps share it.
float pattern4(vec2 pixel) {
    ivec2 i = ivec2(mod(pixel, 4.0));
    const float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
    return (m[i.y * 4 + i.x] + 0.5) / 16.0;
}

// The bright parts of a colour: what is past `level`, with a soft knee half as wide as the level,
// so light comes in smoothly as it brightens. Halation's, Lance's and Shafts' light.
vec3 brightPart(vec3 c, float level) {
    float knee = 0.5 * level;
    float bright = maxChannel(c);
    float over = clamp(bright - level + knee, 0.0, 2.0 * knee);
    float keep = max(over * over / (4.0 * knee + 1e-5), bright - level) / max(bright, 1e-5);
    return c * keep;
}

// Light laid over a picture, eased so the sum stays under 7.5 even on light far past white (a
// little under the guard checks' 8); ordinary light passes all but unchanged.
vec3 addLight(vec3 base, vec3 light) {
    vec3 room = max(vec3(7.5) - base, vec3(1e-3));
    return base + room * tanh(max(light, vec3(0.0)) / room);
}

// Reads the picture with the plane folded back at the edges, so mirrors and slices never run
// off into a smeared edge.
vec3 mirrored(vec2 uv) {
    vec2 m = 1.0 - abs(1.0 - mod(uv, 2.0));
    return texture(uPicture, m).rgb;
}

vec3 historySlice(sampler2DArray ring, int slices, int head, vec2 uv, int ago) {
    int layer = head - ago;
    layer -= slices * int(floor(float(layer) / float(slices)));
    return texture(ring, vec3(uv, float(layer))).rgb;
}

// ---- The keeping effects' shared steps (effects review repair 11, 12 Nov 2026) ----
// Placed here, beside the history reads they lean on; the end of this file belongs to other work.

// The lightness of the picture now and `seconds` ago, both read from the fast ring (its newest
// slice is this frame's picture, at the ring's size), so the two moments are averaged the same way
// and a still picture reads as still, fine detail or not, whatever another effect earlier in the
// rack did to it. Rust's, Moult's, Craze's, Bruise's, Sprout's, Rumour's and Silt's motion tests
// used to read 'now' from the blur's halved picture (a 4 by 4 average against the ring's 2 by 2),
// so still gratings, dither and hard edges read as moving for ever, and so did everything done to
// the picture between the ring's record and them (still-1, still-2, memory-second-3). Before the
// ring reaches that far back it gives the oldest slice it has; with no ring both are one read.
vec2 historyLumNowThen(vec2 uv, float seconds) {
    float at = clamp(seconds * uFastRate, 0.0, float(max(uFastFilled - 1, 0)));
    int i = int(floor(at));
    float f = at - float(i);
    float now = lum(historySlice(uFast, uFastSlices, uFastHead, uv, 0));
    float then = lum(historySlice(uFast, uFastSlices, uFastHead, uv, i));
    if (f > 0.0) then = mix(then, lum(historySlice(uFast, uFastSlices, uFastHead, uv, i + 1)), f);
    return vec2(now, then);
}

// A keeping effect's stored colour (Ledger's, Rumour's and Silt's kept pictures): the screen's
// curve under white, exactly as toScreen, so every picture at or under white is kept as it always
// was; light past white carried on above 1 along the curve's own slope at white, so a glow brighter
// than white is kept instead of cut down to white (clip-1). keepLight turns it back.
const float kKeepSlope = 1.055 / 2.4;  // the screen curve's slope at white
vec3 keepStore(vec3 light) {
    vec3 c = max(light, vec3(0.0));
    return mix(toScreen(c), 1.0 + (c - 1.0) * kKeepSlope, step(vec3(1.0), c));
}
vec3 keepLight(vec3 stored) {
    return mix(fromScreen(stored), 1.0 + (stored - 1.0) / kKeepSlope, step(vec3(1.0), stored));
}

// The kept picture read back up to the picture's size in linear light: the four texels round uv
// are turned back to light before they are blended. The plain read blends the stored values, and
// between two kept texels that always lands darker than the light between them, a thin dark rim
// on the dark side of every hard edge (memory-second-2). `root` reads a picture kept as the square
// root of its light (Quorum's); otherwise it is keepStore's (or toScreen's, the same under white).
vec3 keepLightAt(vec2 uv, bool root) {
    vec2 size = vec2(textureSize(uKeep, 0));
    vec2 p = uv * size - 0.5;
    vec2 i = floor(p);
    vec2 f = p - i;
    ivec2 c = ivec2(i), last = ivec2(size) - 1;
    vec3 k00 = texelFetch(uKeep, clamp(c, ivec2(0), last), 0).rgb;
    vec3 k10 = texelFetch(uKeep, clamp(c + ivec2(1, 0), ivec2(0), last), 0).rgb;
    vec3 k01 = texelFetch(uKeep, clamp(c + ivec2(0, 1), ivec2(0), last), 0).rgb;
    vec3 k11 = texelFetch(uKeep, clamp(c + ivec2(1, 1), ivec2(0), last), 0).rgb;
    if (root) {
        k00 *= k00, k10 *= k10, k01 *= k01, k11 *= k11;
    } else {
        k00 = keepLight(k00), k10 = keepLight(k10), k01 = keepLight(k01), k11 = keepLight(k11);
    }
    return mix(mix(k00, k10, f.x), mix(k01, k11, f.x), f.y);
}

// A keeping effect's shown light held under the guard checks' 8: exact to 4 (which no ordinary
// picture reaches), eased above it, so a sum of light past white can never run away.
vec3 keepHeld(vec3 c) {
    vec3 over = max(c - 4.0, vec3(0.0));
    return min(c, vec3(4.0)) + 3.5 * tanh(over / 3.5);
}

// The picture `seconds` ago from one ring, smoothly between slices. Before anything older has
// been recorded it gives the oldest there is, so nothing pops in. Slice 0 is this frame, so it
// is read at full size from the picture itself.
vec3 past(sampler2DArray ring, int slices, int head, int filled, float rate, vec2 uv, float seconds) {
    float newest = 0.0, oldest = float(max(filled - 1, 0));
    float at = clamp(seconds * rate, newest, oldest);
    int i = int(floor(at));
    float f = at - float(i);
    vec3 a = i == 0 ? texture(uPicture, uv).rgb : historySlice(ring, slices, head, uv, i);
    if (f <= 0.0) return a;
    return mix(a, historySlice(ring, slices, head, uv, i + 1), f);
}

vec3 pastFast(vec2 uv, float seconds) {
    return past(uFast, uFastSlices, uFastHead, uFastFilled, uFastRate, uv, seconds);
}

vec3 pastSlow(vec2 uv, float seconds) {
    return past(uSlow, uSlowSlices, uSlowHead, uSlowFilled, uSlowRate, uv, seconds);
}

// The picture `seconds` ago, counted from when each slice was really taken (not as if the newest
// slice were this frame), for echoes that must land on the beat. Newer than the newest slice it
// blends from the present picture; older than the oldest it gives the oldest there is.
vec3 pastExact(sampler2DArray ring, int slices, int head, int filled, float rate, float since, vec2 uv, float seconds) {
    if (filled <= 0) return texture(uPicture, uv).rgb;
    if (seconds <= since) {
        vec3 newest = historySlice(ring, slices, head, uv, 0);
        return since > 0.0 ? mix(texture(uPicture, uv).rgb, newest, seconds / since) : newest;
    }
    float at = clamp((seconds - since) * rate, 0.0, float(filled - 1));
    int i = int(floor(at));
    float f = at - float(i);
    vec3 a = historySlice(ring, slices, head, uv, i);
    if (f <= 0.0) return a;
    return mix(a, historySlice(ring, slices, head, uv, i + 1), f);
}

// Any moment of the last sixteen seconds: the sharp fast ring while it reaches, the slow ring
// beyond, crossfaded so a moment passing from one to the other does not jump.
vec3 pastAny(vec2 uv, float seconds) {
    float reach = float(uFastSlices - 1) / uFastRate;
    float slow = smoothstep(0.75 * reach, 0.95 * reach, seconds);
    vec3 f = slow < 1.0 ? pastExact(uFast, uFastSlices, uFastHead, uFastFilled, uFastRate, uFastSince, uv, min(seconds, reach)) : vec3(0.0);
    vec3 s = slow > 0.0 ? pastExact(uSlow, uSlowSlices, uSlowHead, uSlowFilled, uSlowRate, uSlowSince, uv, seconds) : vec3(0.0);
    return mix(f, s, slow);
}

// The present as the ring that pastAny(uv, seconds) reads holds it: as small and soft as that
// ring's pictures, so a still picture's past equals it exactly. Tide and Afterimage tell what has
// changed against this, not against the sharp live picture, whose fine detail the rings cannot
// hold (tide-1, afterimage-1, 12 Nov 2026).
vec3 nowAsAny(vec2 uv, float seconds) {
    float reach = float(uFastSlices - 1) / uFastRate;
    float slow = smoothstep(0.75 * reach, 0.95 * reach, seconds);
    vec3 live = texture(uPicture, uv).rgb;
    vec3 f = slow < 1.0 ? (uFastFilled > 0 ? historySlice(uFast, uFastSlices, uFastHead, uv, 0) : live) : vec3(0.0);
    vec3 s = slow > 0.0 ? (uSlowFilled > 0 ? historySlice(uSlow, uSlowSlices, uSlowHead, uv, 0) : live) : vec3(0.0);
    return mix(f, s, slow);
}

// Bars back the slow ring can hold at this tempo: `want` (1, 2 or 4), halved until it fits.
float barsThatFit(float want) {
    float reach = float(uSlowSlices - 1) / uSlowRate;
    float bars = want;
    if (bars * uBarSeconds > reach) bars = 2.0;
    if (bars * uBarSeconds > reach) bars = 1.0;
    return bars;
}

// ---- Veil's and Tilt's blur ----

// A smaller picture read back up without steps or creases: the cubic B-spline weights over four
// by four texels, gathered as four smooth reads.
vec3 smoothRead(sampler2D t, vec2 uv) {
    vec2 size = vec2(textureSize(t, 0));
    vec2 p = uv * size - 0.5;
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 f2 = f * f, f3 = f2 * f;
    vec2 w0 = (1.0 - 3.0 * f + 3.0 * f2 - f3) / 6.0;
    vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
    vec2 w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0;
    vec2 w3 = f3 / 6.0;
    vec2 g0 = w0 + w1, g1 = w2 + w3;
    vec2 a = (i - 0.5 + w1 / g0) / size;  // between texels i-1 and i
    vec2 b = (i + 1.5 + w3 / g1) / size;  // between texels i+1 and i+2
    return g0.y * (g0.x * texture(t, vec2(a.x, a.y)).rgb + g1.x * texture(t, vec2(b.x, a.y)).rgb) +
           g1.y * (g0.x * texture(t, vec2(a.x, b.y)).rgb + g1.x * texture(t, vec2(b.x, b.y)).rgb);
}

// One of the blur's pictures, 0 (half size) to 4, read back up to this picture's size.
vec3 blurPicture(int level, vec2 uv) {
    if (level <= 0) return smoothRead(uBlur0, uv);
    if (level == 1) return smoothRead(uBlur1, uv);
    if (level == 2) return smoothRead(uBlur2, uv);
    if (level == 3) return smoothRead(uBlur3, uv);
    return smoothRead(uBlur4, uv);
}

// The blurred picture itself (the blur's step uBlurTop, which the engine's blur left at the width
// asked for), a plain smooth read: for the gather steps (Smudge's and Pool's, effects review
// repair 6), which read it at many places.
vec3 blurTopRead(vec2 uv) {
    int l = clamp(uBlurTop, 0, 4);
    if (l == 0) return texture(uBlur0, uv).rgb;
    if (l == 1) return texture(uBlur1, uv).rgb;
    if (l == 2) return texture(uBlur2, uv).rgb;
    if (l == 3) return texture(uBlur3, uv).rgb;
    return texture(uBlur4, uv).rgb;
}

// The gather steps look at the whole picture in two passes: kGatherCells small cells each look at
// kGatherReads by kGatherReads places of their own part of it (the engine draws that into a small
// picture), then one texel looks at the cells.
const ivec2 kGatherCells = ivec2(32, 18);
const int kGatherReads = 4;

// The blur's steps from sharp to widest: 0 the picture itself, 1 to uBlurTop the halved pictures,
// uBlurTop + 1 the blurred one. How soft each step is, in pixels:
float blurStepSigma(int n) {
    if (n <= 0) return 0.0;
    if (n > uBlurTop) return uBlurWide;
    return uBlurSigma[n - 1];
}

vec3 blurStep(int n, vec2 uv, vec3 sharp) { return n <= 0 ? sharp : blurPicture(n - 1, uv); }

// The picture blurred by `sigma` pixels (0 up to uBlurWide), between the two nearest steps.
vec3 blurredBy(float sigma, vec2 uv, vec3 sharp) {
    if (sigma <= 0.0) return sharp;
    int n = 0;
    for (int k = 0; k < 6; ++k) {
        if (n > uBlurTop || sigma <= blurStepSigma(n + 1)) break;
        ++n;
    }
    if (n > uBlurTop) return blurStep(uBlurTop + 1, uv, sharp);
    float lo = blurStepSigma(n), hi = blurStepSigma(n + 1);
    float w = clamp((sigma - lo) / max(hi - lo, 1e-4), 0.0, 1.0);
    vec3 a = blurStep(n, uv, sharp);
    return w <= 0.0 ? a : mix(a, blurStep(n + 1, uv, sharp), w);
}

// Where a softness of `sigma` pixels of this picture falls among the halved pictures, as a level:
// -1 the picture itself, 0 to uBlurTop the halved ones, a fraction between the two nearest (by
// their softness). A size given in 1080-line pixels, times uPixelScale, so reads the same share of
// the screen at every picture size, where picking one halved picture by number made the softness
// a fixed count of pixels (effects review repair 10, soft copies, 12 Nov 2026). On a 1080-line
// picture a level's own softness gives that level exactly, so a look that read it is unchanged.
float halvedLevelOf(float sigma) {
    if (sigma <= uBlurSigma[0]) return max(sigma / uBlurSigma[0], 0.0) - 1.0;
    for (int k = 0; k < 4; ++k) {
        if (k >= uBlurTop) return float(k);
        if (sigma <= uBlurSigma[k + 1]) return float(k) + (sigma - uBlurSigma[k]) / (uBlurSigma[k + 1] - uBlurSigma[k]);
    }
    return 4.0;
}

// One halved picture read by number: a plain read, or the smooth read (blurPicture).
vec3 halvedRead(int n, vec2 uv, bool smooth_) {
    if (smooth_) return blurPicture(n, uv);
    if (n <= 0) return texture(uBlur0, uv).rgb;
    if (n == 1) return texture(uBlur1, uv).rgb;
    if (n == 2) return texture(uBlur2, uv).rgb;
    if (n == 3) return texture(uBlur3, uv).rgb;
    return texture(uBlur4, uv).rgb;
}

// The picture at a level from halvedLevelOf, between the two nearest (level -1 is the picture
// arriving, read only when needed: an effect that steps many times pays for no read it does not use).
vec3 halvedAt(float level, vec2 uv, bool smooth_) {
    int n = int(floor(level));
    float w = level - float(n);
    vec3 a = n < 0 ? texture(uPicture, uv).rgb : halvedRead(n, uv, smooth_);
    return w <= 0.0 ? a : mix(a, halvedRead(n + 1, uv, smooth_), w);
}

// ---- Nitrate's, Dropout's, Judder's and Scramble's clock ----

// Their clocks count film frames, tape fields and glitch steps and wrap at kDamageWrap
// (engine_effects.cpp), a whole number of every knot spacing they use, so the wrap never jumps.
const float kDamageWrap = 23040.0;

// A random number for whole step `n` of a clock whose steps repeat every `steps`.
float stepRandom(float n, float steps, int lane, uint salt) {
    return cellRandom(ivec2(int(mod(n, steps)), lane), salt);
}

// Smooth noise along a wrapping clock, 0..1: a knot each unit of `t`, the knot at `steps` being
// knot 0 again.
float clockNoise(float t, float steps, int lane, uint salt) {
    float i = floor(t);
    float f = t - i;
    float w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    return mix(stepRandom(i, steps, lane, salt), stepRandom(i + 1.0, steps, lane, salt), w);
}

// ---- Mire's key frames and blocks ----

// Mire's clock counts key frames: one in the middle of each step of uPhase, eased over `ease` of
// a step either side. How far the key frame of step floor(t) has come, 0 before it to 1 after it.
float mireKey(float t, float ease) { return smoothstep(0.5 - ease, 0.5 + ease, fract(t)); }

// Four random numbers for block `block` in step `n` of Mire's clock (whose steps repeat every 64).
vec4 mireBlockRandom(ivec2 block, float n, uint salt) {
    uint s = mixBits(uint(mod(n, 64.0)) + salt);
    return vec4(cellRandom(block, s), cellRandom(block, s + 1u), cellRandom(block, s + 2u), cellRandom(block, s + 3u));
}

// The slow ring's picture `seconds` ago, counted from when each slice was really taken, so an echo
// from the long memory moves every frame instead of hopping eight times a second (effect repair 17,
// slowecho-1). Revenant's and Cascade's long memories read it; pastSlow is left as it was.
vec3 pastSlowSmooth(vec2 uv, float seconds) {
    return pastExact(uSlow, uSlowSlices, uSlowHead, uSlowFilled, uSlowRate, uSlowSince, uv, seconds);
}

// A clock locked to the bar (effect upgrades train J, 13 Nov 2026): `free` is the effect's own clock
// (uPhase), kept when `tune` is 2, the middle of a five-way list; the other four lock the cycle to
// the bar: 0 four bars, 1 two bars, 3 one bar, 4 half a bar. The bar count wraps at sixteen, so every
// locked cycle is whole at the wrap and never jumps. Each side carries a fixed quarter-cycle offset
// (an eighth and five eighths), so the two ends of the list differ even with the tempo at rest.
float tunePhase(float free, int tune) {
    if (tune == 2) return free;
    float bars = tune == 0 ? 4.0 : (tune == 1 ? 2.0 : (tune == 3 ? 1.0 : 0.5));
    return (uBarCount + uBarPhase) / bars + (tune < 2 ? 0.125 : 0.625);
}

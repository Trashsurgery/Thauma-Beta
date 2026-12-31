// Mire's passes (Engine::runMire), chosen by uStep:
//   0 the picture shrunk to 270 lines (a quarter of a 1080-line picture), as lightness, for the
//     motion search,
//   1 the motion search, one texel a block: where each block's picture was a frame ago, and the
//     motion the block carries on with,
//   2 the stale picture: last frame's, carried along by each block's motion, slid, bled along the
//     motion and refreshed from the live picture at the key frames.
// Knobs as Mire's own: A block size, B drift, C bleed, D refresh (it paces uPhase, which counts
// key frames).
uniform int uStep;
uniform vec2 uSourceTexel;      // step 0: a quarter of a texel of the small picture (the four reads' spread)
uniform ivec2 uGrid;            // blocks across and down
uniform sampler2D uSmallNow;    // step 1: this frame's small picture
uniform sampler2D uSmallBefore; // step 1: last frame's
uniform sampler2D uMotionBefore;  // step 1: last frame's motion, picture widths and heights a second
uniform sampler2D uMotion;      // step 2: this frame's
uniform sampler2D uStale;       // step 2: last frame's stale picture
uniform int uFresh;             // 1: nothing kept from before (Mire has just started), a key frame
uniform float uDt;              // seconds since the last frame (0: no time passes)
uniform float uStepPhase;       // how far uPhase moved since the last frame
uniform float uKeyHalf;         // half a key frame's ease, in steps of uPhase
uniform float uDither;          // 0..1, new each frame: rounds a shift to whole pixels without losing slow motion
out vec4 fragColor;

const float kLean = 0.01;             // the mismatch each texel of motion must beat (ties go to the shorter)
const float kStay = 0.5;              // motion must do this much better than standing still, as a share of
const float kStayLeast = 0.02;        //   what is left over after it, and at least this: so grain never moves a block
const float kFastest = 2.0;           // the most motion kept, in picture sizes a second
const float kSlideMost = 0.06;        // how far bleed slides a block in a key frame's time, in screen heights

// ---- 0: the small picture ----

float smallLight(vec2 uv) {
    vec2 h = uSourceTexel;  // four smooth reads make a box the size of a texel (4 by 4 pixels at 1080 lines)
    vec3 c = 0.25 * (texture(uPicture, uv + vec2(-h.x, -h.y)).rgb + texture(uPicture, uv + vec2(h.x, -h.y)).rgb +
                     texture(uPicture, uv + vec2(-h.x, h.y)).rgb + texture(uPicture, uv + vec2(h.x, h.y)).rgb);
    return sqrt(min(lum(c), 4.0));  // closer to how light looks, so the dark parts count too
}

// ---- 1: the motion search ----

// How badly this frame's block (`now`, sixteen points from `origin` at `spread` apart) matches
// last frame's picture moved by `d` texels of the small picture, plus a lean against moving.
float mismatch(float now[16], vec2 origin, vec2 spread, vec2 texel, vec2 d) {
    float sum = 0.0;
    for (int i = 0; i < 16; ++i) sum += abs(now[i] - texture(uSmallBefore, origin + vec2(i % 4, i / 4) * spread - d * texel).r);
    return sum + kLean * length(d);
}

vec2 blockMotion() {
    ivec2 block = ivec2(gl_FragCoord.xy);
    vec2 carried = uFresh == 1 ? vec2(0.0) : texelFetch(uMotionBefore, block, 0).rg;
    if (uFresh == 1 || uDt <= 0.0) return carried;
    vec2 cells = vec2(textureSize(uSmallNow, 0));
    vec2 texel = 1.0 / cells;
    vec2 size = 1.0 / vec2(uGrid);
    vec2 centre = (vec2(block) + 0.5) * size;
    float now[16];

    // Coarse: the block (or two texels a point, if wider) read on texel corners, so each point is
    // the mean of four texels, tried at every even step up to four texels each way.
    vec2 wide = max(vec2(2.0), floor(0.25 * size * cells + 0.5)) * texel;
    vec2 origin = (floor((centre - 1.5 * wide) * cells + 0.5)) * texel;
    for (int i = 0; i < 16; ++i) now[i] = texture(uSmallNow, origin + vec2(i % 4, i / 4) * wide).r;
    vec2 coarse = vec2(0.0);
    float least = mismatch(now, origin, wide, texel, coarse);
    for (int j = -2; j <= 2; ++j)
        for (int i = -2; i <= 2; ++i) {
            vec2 d = 2.0 * vec2(i, j);
            float c = mismatch(now, origin, wide, texel, d);
            if (c < least) { least = c; coarse = d; }
        }

    // Fine: the block itself, at the texels round the coarse answer, standing still, and the
    // motion it carried from last frame.
    vec2 spread = 0.25 * size;
    origin = centre - 1.5 * spread;
    for (int i = 0; i < 16; ++i) now[i] = texture(uSmallNow, origin + vec2(i % 4, i / 4) * spread).r;
    vec2 best = vec2(0.0);
    least = mismatch(now, origin, spread, texel, best);
    float still = least;
    vec2 guess = carried * uDt * cells;
    float c = mismatch(now, origin, spread, texel, guess);
    if (c < least) { least = c; best = guess; }
    for (int j = -1; j <= 1; ++j)
        for (int i = -1; i <= 1; ++i) {
            vec2 d = coarse + vec2(i, j);
            c = mismatch(now, origin, spread, texel, d);
            if (c < least) { least = c; best = d; }
        }
    // Finer, between texels: a quarter and a half texel either way along each axis in turn, each
    // tried as it is (no curve is fitted, so lopsided detail cannot push a still block along).
    for (int a = 0; a < 2; ++a) {
        vec2 e = a == 0 ? vec2(0.25, 0.0) : vec2(0.0, 0.25);
        vec2 from = best;
        for (int k = -2; k <= 2; ++k) {
            if (k == 0) continue;
            vec2 d = from + float(k) * e;
            c = mismatch(now, origin, spread, texel, d);
            if (c < least) { least = c; best = d; }
        }
    }
    // Grain alone makes a block match a little better somewhere else; real motion matches much better.
    if (still - least < kStay * least + kStayLeast) best = vec2(0.0);
    vec2 found = best * texel / uDt;
    float fast = length(found);
    if (fast > kFastest) found *= kFastest / fast;

    // The old motion goes on: where the picture slows or stops, the block keeps the motion it had,
    // fading over a twentieth of a second (drift at the bottom) to a second (at the top).
    float keep = exp(-uDt / (0.05 * pow(20.0, uKnob.y)));
    float slower = length(found) / max(length(carried), 1e-6);
    return mix(found, carried, keep * (1.0 - smoothstep(0.3, 0.8, slower)));
}

// ---- 2: the stale picture ----

// The share of what is left of the stale picture that this frame's part of a key frame replaces
// (1: the key frame ends in this frame), and in `n` the step whose key frame it is.
float keyShare(out float n) {
    float t1 = uPhase, t0 = uPhase - uStepPhase;
    float n0 = floor(t0), n1 = floor(t1);
    float k0 = mireKey(t0, uKeyHalf), k1 = mireKey(t1, uKeyHalf);
    if (n1 == n0) {
        n = n1;
        return k1 > k0 ? (k1 - k0) / max(1.0 - k0, 1e-4) : 0.0;
    }
    if (k0 < 1.0 || n1 > n0 + 1.0) {  // a key frame ended between the two frames
        n = n1 > n0 + 1.0 ? n1 - 1.0 : n0;
        return 1.0;
    }
    n = n1;
    return k1;
}

// From KinoDatamosh (Datamosh.shader, frag_update and frag_mosh: the working picture read back
// moved by each block's motion vector times the velocity scale plus a small random displacement,
// diffusion), MIT, Copyright (C) 2016 Keijiro Takahashi. Changed for Thauma: the motion comes from
// Mire's own search, not a camera's motion vectors; the random displacement is a slide on Mire's
// clock that eases, not new each frame; the picture is refreshed by eased key frames that some
// blocks miss; the bleed smears it along the motion.
vec3 stalePicture() {
    ivec2 px = ivec2(gl_FragCoord.xy);
    ivec2 size = textureSize(uPicture, 0);
    ivec2 block = min(ivec2(vUV * vec2(uGrid)), uGrid - 1);
    vec3 live = texelFetch(uPicture, px, 0).rgb;
    float bleed = uKnob.z;

    // Carried by the block's motion, and slid by the bleed: a direction that wanders on Mire's
    // clock, a block's slide reaching kSlideMost x bleed screen heights in a step of it.
    vec2 move = texelFetch(uMotion, block, 0).rg * uDt * 2.0 * uKnob.y;
    int lane = block.y * 4096 + block.x;
    vec2 wander = vec2(clockNoise(uPhase * 2.0, 128.0, lane, 0x6d1u), clockNoise(uPhase * 2.0, 128.0, lane, 0x6d2u)) * 2.0 - 1.0;
    move += wander * kSlideMost * bleed * uStepPhase / vec2(uAspect, 1.0);
    // Whole pixels, so a still stale picture stays sharp; the rounding wanders from frame to frame
    // so slow motion is kept, not lost.
    vec2 shift = move * vec2(size);
    vec2 whole = floor(shift + fract(uDither + cellRandom(block, 0x6d3u)));
    ivec2 from = clamp(px - ivec2(whole), ivec2(0), size - 1);
    vec3 stale = uFresh == 1 ? texelFetch(uPicture, from, 0).rgb : texelFetch(uStale, from, 0).rgb;

    // Bleed: the colours behind smeared forward along the motion, a little more as time passes.
    // Its start and reach are in pixels of a 1080-line picture and it builds by the clock (as at
    // 60 frames a second), so the smear is the same share of the picture at every size and rate.
    float along = length(shift);
    if (bleed > 0.0 && along > 0.25 * uPixelScale && uFresh == 0) {
        vec2 back = shift / along * (1.0 + 3.0 * bleed) * uPixelScale;
        vec3 sum = stale;
        for (int k = 1; k <= 3; ++k) sum += texelFetch(uStale, clamp(from - ivec2(round(back * float(k))), ivec2(0), size - 1), 0).rgb;
        stale = mix(stale, 0.25 * sum, 1.0 - pow(1.0 - 0.6 * bleed, uDt * 60.0));
    }

    // Heal (knob 6, flagship lift): the stale picture recovers towards the live one, with a time
    // constant of 4 seconds at the knob's first step to a quarter of a second at the top.
    if (uKnob2.x > 0.0 && uFresh == 0) stale = mix(stale, live, 1.0 - exp(-uDt / mix(4.0, 0.25, uKnob2.x)));
    // Key frames: the live picture comes back, eased over a few frames. With bleed, some blocks
    // miss a key frame (up to six in ten) and stay stale until the next.
    float n;
    float share = keyShare(n);
    if (share > 0.0 && mireBlockRandom(block, n, 0x6d4u).x < 0.6 * bleed) share = 0.0;
    stale = mix(stale, live, share);
    return clamp(finiteOr(vec4(stale, 1.0), vec4(live, 1.0)).rgb, 0.0, 7.5);
}

void main() {
    if (uStep == 0) fragColor = vec4(smallLight(vUV), 0.0, 0.0, 1.0);
    else if (uStep == 1) fragColor = vec4(blockMotion(), 0.0, 1.0);
    else fragColor = vec4(stalePicture(), 1.0);
}

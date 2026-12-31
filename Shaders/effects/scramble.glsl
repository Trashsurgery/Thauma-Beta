// Scramble (digital glitch): the picture as a digital signal that has lost some of its data.
// Strips of blocks show another part of the picture, some show a stale picture from up to a
// second ago, and some have their colour channels shuffled. Knob A damage (how many blocks are
// moved and how many go stale, from none to all), knob B block size (a grid 256 blocks across to
// 16, even by ratio, half as many down; starts at 64), knob C colour (how many blocks have their
// channels shuffled, from none to all), knob D speed (new damage 0.2 to 6 times a second; it moves
// uPhase, which counts the layouts). Each layout of damage holds for half a step and then fades
// into the next over the other half, so a block never pops, and changes at most six times a second
// (three flashes, the limit). The grid is fixed to the screen. The stale pictures come from the
// fast picture history. The amount fades it all in.
#define kRunBreak (0.11 * exp2((uDetail - 0.5) * 4.0))  // the chance that a block starts a new strip
const int kLongestRun = 16;    // blocks in the longest strip

// From KinoGlitch (DigitalGlitch.cs, UpdateNoiseTexture: a 64 by 32 picture of random colours in
// strips, each texel starting a new colour with a chance of 0.11), MIT, Copyright (C) 2015 Keijiro
// Takahashi. Changed for Thauma: hashed in the shader for each layout instead of drawn on the
// processor; a strip ends at the end of its row and is at most 16 blocks long. Returns the strip's
// four random numbers, and in `age` a fifth.
vec4 scrambleNoise(ivec2 cell, uint salt, out float age) {
    int start = cell.x;
    for (int k = 1; k < kLongestRun; ++k) {
        if (start <= 0 || cellRandom(ivec2(start, cell.y), salt) < kRunBreak) break;
        --start;
    }
    ivec2 c = ivec2(start, cell.y);
    age = cellRandom(c, salt + 5u);
    return vec4(cellRandom(c, salt + 1u), cellRandom(c, salt + 2u), cellRandom(c, salt + 3u), cellRandom(c, salt + 4u));
}

// How much of a block a knob at `level` hits, for one of its random numbers raised to a power: none
// at 0, every block at 1. From KinoGlitch (DigitalGlitch.shader, its threshold 1.001 - intensity *
// 1.001), MIT, Copyright (C) 2015 Keijiro Takahashi. Changed for Thauma: the edge is soft, so a
// block slides into place as the knob turns.
float scrambleHit(float level, float x) {
    float threshold = 1.001 - level * 1.051;
    return smoothstep(threshold, threshold + 0.05, x);
}

// One layout of damage, for clock step `n`.
vec3 scrambleLayout(vec2 uv, float n, vec2 grid) {
    uint salt = mixBits(uint(mod(n, kDamageWrap)) + 0x5c4u);
    float age;
    vec4 g = scrambleNoise(ivec2(floor(uv * grid)), salt, age);
    float moved = scrambleHit(uKnob.x, pow(g.z, 2.5));
    float stale = scrambleHit(uKnob.x, pow(g.w, 2.5));
    float shuffled = scrambleHit(uKnob.z, pow(g.z, 3.5));

    // From Kino (Glitch.hlsl, its block damage: a damaged block shows another whole block), Unlicense,
    // Keijiro Takahashi. Changed for Thauma: the block is moved by KinoGlitch's random offset across
    // and down, rounded to whole blocks.
    vec2 at = fract(uv + moved * floor(g.xy * grid) / grid);
    vec3 c = texture(uPicture, at).rgb;
    // KinoGlitch's trash frames: here the picture 0.2 or 0.9 seconds ago, from the fast history.
    if (stale > 0.0) c = mix(c, pastFast(at, age < 0.5 ? 0.2 : 0.9), stale);
    if (shuffled > 0.0) {
        // From KinoGlitch (DigitalGlitch.shader, its colour shuffle), MIT, Copyright (C) 2015
        // Keijiro Takahashi. Changed for Thauma: worked in screen values and back.
        vec3 s = toScreen(c);
        vec3 swapped = clamp(s.grb + (1.0 - (s.r + s.g + s.b)) * 0.5, 0.0, 1.0);
        c = mix(c, fromScreen(swapped), shuffled);
    }
    return c;
}

// The damage on a grid `across` blocks wide (half as many down), faded from one layout to the next.
vec3 scrambleOnGrid(vec2 uv, float across) {
    vec2 grid = vec2(across, max(1.0, floor(across / 2.0 + 0.5)));
    float n = floor(uPhase);
    float into = smoothstep(0.5, 1.0, uPhase - n);
    vec3 c = scrambleLayout(uv, n, grid);
    if (into > 0.0) c = mix(c, scrambleLayout(uv, n + 1.0, grid), into);
    return c;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // The grid snaps to 256, 128, 64, 32 or 16 blocks across, and between two of them the two
    // layouts are crossfaded, so turning block size never re-deals all the damage at once
    // (scramble-1). The start (64 across) is one of the five.
    float s = clamp(uKnob.y, 0.0, 1.0) * 4.0;
    float i = min(floor(s), 3.0);
    float f = s - i;
    float across = 256.0 / exp2(i);
    vec3 c = f < 1.0 ? scrambleOnGrid(uv, across) : vec3(0.0);
    if (f > 0.0) c = mix(c, scrambleOnGrid(uv, across * 0.5), f);
    return fadeIn(base, c, uAmount);
}

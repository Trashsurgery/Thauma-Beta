// Smudge (dirty lens): bright lights in the picture light up smudges, dust and fingerprints on an
// imaginary lens, the way a camera shows its grime when it points at stage lights. Where the
// picture is dark the dirt cannot be seen. The dirt is fixed to the screen: blotches of value
// noise at three sizes, raised to a power so most of the lens is clean and a few patches are
// strong, long streaks at 35 degrees, and two fingerprint whorls. The light reaching each part of
// the lens is the picture blurred wide (the blur Veil reads), and only what is brighter than the
// threshold, measured against the brightest part of the picture, lights it (eased in, whole from
// halfway up to the brightest); it is added in linear light with a warm tint, so the dirt glows rather than greys. Knob A strength, knob B threshold
// (every lit part, to only the brightest tenth), knob C dirt size (fine dust, to broad smears),
// knob D wipe (its own clock: the dirt circles slowly, as a lens being wiped, from still to 3% of
// the screen a second). The amount fades it in. Thauma's own maths (value noise) from the
// project's own written description; no other code read.
const float kSmudgeSpread = 86.0;          // the light's blur, in pixels of a 1080-line picture (8% of its height)
#define kSmudgeWipe (0.25 * exp2((uDetail - 0.5) * 2.0))            // the wipe's circle, in screen heights across
const vec3 kSmudgeTint = vec3(1.0, 0.93, 0.82);

// A random number for a lattice point from one round of mixing (the shared cellRandom takes three,
// and value noise takes four of them, so the dirt's twenty-odd noise reads cost a third as much).
float smudgeHash(ivec2 c, uint salt) {
    return float(mixBits(uint(c.x) * 0x9E3779B1u + uint(c.y) * 0x85EBCA77u + salt * 0xC2B2AE3Du) >> 8) / 16777216.0;
}

// Smooth value noise, 0..1, as softNoise but on smudgeHash.
float smudgeNoise(vec2 p, uint salt) {
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec2 c = ivec2(i);
    float a = smudgeHash(c, salt), b = smudgeHash(c + ivec2(1, 0), salt);
    float d = smudgeHash(c + ivec2(0, 1), salt), e = smudgeHash(c + ivec2(1, 1), salt);
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}

float smudgeLayers(vec2 q, uint salt) {
    return 0.5 * smudgeNoise(q, salt) + 0.3 * smudgeNoise(q * 2.3, salt + 1u) + 0.2 * smudgeNoise(q * 5.1, salt + 2u);
}

float smudgeDirt(vec2 p) {
    float size = mix(0.5, 4.0, uKnob.z * uKnob.z);
    vec2 q = p * 6.0 / size;
    float blot = pow(clamp((smudgeLayers(q, 21u) - 0.3) / 0.45, 0.0, 1.0), 3.0);
    // Streaks: the same noise stretched six to one along 35 degrees.
    vec2 s = turn(q, -0.6109);
    float streak = pow(clamp((smudgeLayers(vec2(s.x / 6.0, s.y) * 0.8, 31u) - 0.3) / 0.45, 0.0, 1.0), 3.0);
    // Two fingerprints, each a whorl of ridges in a soft disc 8% of the screen's height round, at
    // fixed places on the lens.
    float prints = 0.0;
    for (int k = 0; k < 2; ++k) {
        vec2 at = (vec2(smudgeHash(ivec2(k, 0), 41u), smudgeHash(ivec2(k, 1), 41u)) - 0.5) * vec2(1.2, 0.6);
        vec2 d = turn(p - at, smudgeHash(ivec2(k, 2), 41u) * kTurn) * vec2(1.0, 1.3);
        float r = length(d) / 0.08;
        if (r >= 1.0) continue;  // outside the print: no ridges to work out
        float ridge = 0.5 + 0.5 * sin(r * 45.0 + 3.0 * smudgeNoise(d * 30.0, 43u));
        prints += (1.0 - smoothstep(0.55, 1.0, r)) * ridge;
    }
    // Knob 6 Streaks (effect upgrades train F, 13 Nov 2026): no streaks at the left, the old 0.4 in
    // the middle; to the right the streaks grow to five times and wipe the blots away (a lens
    // wiped with a cloth), so the dirt is streaks.
    float streaks = uKnob2.x < 0.5 ? 0.4 * uKnob2.x * 2.0 : mix(0.4, 2.0, (uKnob2.x - 0.5) * 2.0);
    blot *= 1.0 - 0.7 * max(uKnob2.x - 0.5, 0.0) * 2.0;
    return blot + streaks * streak + 0.5 * prints;
}

// The threshold is held against this share of the true brightest part. The old 16 reads found
// about two thirds of it on a picture of a light or two, so the starting look stays close to today's
// (a whole brightest part would put it nearly out) and the knob keeps its reach.
const float kSmudgePeakShare = 0.75;

uniform int uGatherStep;  // 1 and 2 in the engine's two gather passes, 0 when the effect itself is drawn

// The gather step: the brightest part of the soft light the threshold is held against, looked for
// over the whole picture (effects review, finding smudge-1, 11 Nov 2026). It was the largest of 16
// single reads, so a light between two of them was missed and the threshold rose and fell as a
// light crossed the screen; and they read the blur's smallest picture, which on a small picture is
// far softer for its size than the light itself. Pass 1: each cell finds its brightest read of the
// blurred picture; pass 2 (one texel): the brightest cell, held at kSmudgePeakShare of it.
vec3 smudgeGather() {
    if (uGatherStep == 1) {
        ivec2 cell = ivec2(int(vUV.x * float(2 * kGatherCells.x)) / 2, int(vUV.y * float(kGatherCells.y)));  // each cell is two texels wide
        float peak = 0.0;
        for (int j = 0; j < kGatherReads; ++j)
            for (int i = 0; i < kGatherReads; ++i) {
                vec2 at = (vec2(cell) + (vec2(i, j) + 0.5) / float(kGatherReads)) / vec2(kGatherCells);
                peak = max(peak, maxChannel(blurTopRead(at)));
            }
        return vec3(peak);
    }
    float peak = 0.0;
    for (int j = 0; j < kGatherCells.y; ++j)
        for (int i = 0; i < kGatherCells.x; ++i) peak = max(peak, texelFetch(uExtra, ivec2(2 * i, j), 0).r);
    return vec3(peak * kSmudgePeakShare);
}

vec3 runEffect(vec2 uv) {
    if (uGatherStep > 0) return smudgeGather();
    vec3 base = texture(uPicture, uv).rgb;
    float a = uPhase * kTurn;
    vec2 wipe = 0.5 * kSmudgeWipe * vec2(cos(a) - 1.0, sin(a));
    float dirt = smudgeDirt(toPlane(uv) + wipe);
    // The brightest part of the soft light, as the gather step left it.
    float peak = texelFetch(uExtra, ivec2(0), 0).r;
    float cut = 0.9 * uKnob.y;
    vec3 wide = blurredBy(kSmudgeSpread * uPixelScale, uv, base);
    // Light under the threshold is held back, eased in to pass whole halfway up to the brightest.
    float over = (maxChannel(wide) - cut * peak) / max(0.5 * (1.0 - cut) * peak, 1e-3);
    vec3 light = wide * smoothstep(0.0, 1.0, over);
    vec3 full = addLight(base, dirt * light * (4.0 * uKnob.x) * kSmudgeTint);
    return fadeIn(base, full, uAmount);
}

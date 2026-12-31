// Rhyme (the picture's own repeats): parts of the picture that repeat each other, the same small
// patch found again a little way off, glow and reach towards their twin; parts that rhyme with
// nothing go flat and dim. Stripes, tiles, crowds and grids light up; a lone object fades. Each
// pixel's patch (four reads of a softened picture in a diamond round it, its own average taken
// away so only its pattern counts) is compared with the patches at eight places round it, every
// other one 1.7 times as far; the best match is its rhyme. Flat parts have no pattern and never
// rhyme. Hive makes repeats by moving cells; Rhyme moves nothing and finds the repeats already
// there. Knob A search distance (3% to 25% of the screen's height; every other place 1.7 times as
// far), knob B strictness (anything matches, to only close matches), knob C glow, knob D reach (how far a rhyming part
// reaches towards its twin). The amount fades it in. Thauma's own maths (local self-similarity by
// block matching against offset copies of the same picture).
const float kRhymeSoft = 3.0;     // the patches' softness, in pixels of a 1080-line picture
#define kRhymeCell (0.012 * exp2((uDetail - 0.5) * 2.0))   // the patch's read spacing, in screen heights

// The halved picture whose softness is nearest `sigma` pixels of this picture (by ratio), found
// once; the search then runs with that picture handed in whole, so its reads never choose among
// the five pictures one by one.
// The top picture counts at the softness the engine blurred it to (uBlurWide), not its halving
// alone: it is blurred on to 48 pixels or more (effects review repair 9, sundog-1, lowsun-1, 12 Nov 2026).
int rhymeLevelFor(float sigma) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && (k == uBlurTop ? uBlurWide : uBlurSigma[k]) * uBlurSigma[k - 1] <= sigma * sigma) n = k;
    return n;
}

// A patch's pattern: four reads in a diamond round the point, square-rooted (so dark parts count
// fairly), their average taken away; and how much pattern there is.
void rhymePatch(sampler2D level, vec2 uv, vec2 cell, out vec3 pat[4], out float energy) {
    pat[0] = sqrt(clamp(texture(level, uv + vec2(cell.x, 0.0)).rgb, 0.0, 4.0));
    pat[1] = sqrt(clamp(texture(level, uv + vec2(0.0, cell.y)).rgb, 0.0, 4.0));
    pat[2] = sqrt(clamp(texture(level, uv - vec2(cell.x, 0.0)).rgb, 0.0, 4.0));
    pat[3] = sqrt(clamp(texture(level, uv - vec2(0.0, cell.y)).rgb, 0.0, 4.0));
    vec3 mean = 0.25 * (pat[0] + pat[1] + pat[2] + pat[3]);
    energy = 0.0;
    for (int k = 0; k < 4; ++k) {
        pat[k] -= mean;
        energy += 0.25 * length(pat[k]);
    }
}

// The search: the pixel's patch against the patches at eight places round it, every other one
// reaching 1.7 times as far, so near and far rhymes are both found for 36 reads. Gives how well the best one matches
// (0..1), where it is, and how much pattern the pixel's patch has.
float rhymeSearch(sampler2D level, vec2 uv, vec2 cell, float reach, float strict, out vec2 bestAt, out float energy) {
    vec3 here[4];
    rhymePatch(level, uv, cell, here, energy);
    float best = 0.0;
    bestAt = vec2(0.0);
    for (int k = 0; k < 8; ++k) {
        float a = float(k) * kTurn / 8.0;
        vec2 o = reach * ((k & 1) == 1 ? 1.7 : 1.0) * vec2(cos(a), sin(a)) / vec2(uAspect, 1.0);
        vec3 there[4];
        float e;
        rhymePatch(level, uv + o, cell, there, e);
        float apart = 0.25 * (length(here[0] - there[0]) + length(here[1] - there[1]) + length(here[2] - there[2]) + length(here[3] - there[3]));
        float m = clamp(1.0 - apart / (strict * max(energy, 0.02) * 4.0), 0.0, 1.0);
        // A twin must have a pattern of its own, about as strong as the pixel's: against a flat
        // patch the distance is only the pixel's own pattern, which at a loose strictness passed
        // as a match and kept a lone shape's edge lit (synthesis-time-second-3, 12 Nov 2026).
        m *= smoothstep(0.25, 0.75, e / max(energy, 0.02)) * smoothstep(0.01, 0.05, e);
        if (m > best) {
            best = m;
            bestAt = o;
        }
    }
    return best;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int lv = rhymeLevelFor(kRhymeSoft * uPixelScale);
    vec2 cell = kRhymeCell / vec2(uAspect, 1.0);
    float reach = mix(0.03, 0.25, uKnob.x);
    float strict = mix(0.6, 0.05, uKnob.y);  // the pattern distance that counts as no match
    vec2 bestAt;
    float energy, best;
    if (lv == 0) best = rhymeSearch(uBlur0, uv, cell, reach, strict, bestAt, energy);
    else if (lv == 1) best = rhymeSearch(uBlur1, uv, cell, reach, strict, bestAt, energy);
    else if (lv == 2) best = rhymeSearch(uBlur2, uv, cell, reach, strict, bestAt, energy);
    else if (lv == 3) best = rhymeSearch(uBlur3, uv, cell, reach, strict, bestAt, energy);
    else best = rhymeSearch(uBlur4, uv, cell, reach, strict, bestAt, energy);
    // Flat parts have no pattern to rhyme with.
    float b = best * smoothstep(0.01, 0.05, energy);
    vec3 twin = texture(uPicture, clamp(uv + bestAt * uKnob.w * b * 0.5, 0.0, 1.0)).rgb;
    // Knob 6 Loners (effect upgrades train F, 13 Nov 2026): the light left to the parts that rhyme
    // with nothing: half (the old) in the middle, black at the left, lit to 1.6 times at the right.
    float lone = uKnob2.x < 0.5 ? uKnob2.x : mix(0.5, 1.6, (uKnob2.x - 0.5) * 2.0);
    vec3 full = base * mix(lone, 1.0, b) + uKnob.z * b * base + 0.4 * b * uKnob.w * twin;
    // Knob 7 Show: the search painted. To the left a plain map, white where the picture rhymes and
    // black where it does not; to the right the rhyming parts coloured by which way their twin lies.
    if (uKnob2.y < 0.5 - 1e-4) full = mix(full, vec3(1.2 * b), (0.5 - uKnob2.y) * 2.0);
    else if (uKnob2.y > 0.5 + 1e-4) {
        float ang = atan(bestAt.y, bestAt.x);
        vec3 hue = 0.5 + 0.5 * cos(ang + vec3(0.0, 2.0944, 4.1888));
        full = mix(full, hue * 1.5 * b, (uKnob2.y - 0.5) * 2.0);
    }
    return fadeIn(base, min(full, vec3(max(7.5, maxChannel(base)))), uAmount);
}

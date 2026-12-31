// Custom shader slots, Thauma's side. Two steps, chosen by uStep:
//   0 hands the picture to the custom shader in the screen values ISF shaders expect;
//   1 lays the custom shader's picture (uExtra, screen values) over the picture arriving at
//     the slot, with the slot's blend and amount.
// Steps 2 and 3 are the transition blend (a look fade picture as an entry's blend, Engine::drawTransitionBlend;
// docs/design/transition-blends.md). uThird is the old picture (the one arriving at the entry) and uFourth
// the new one (the entry's own), both in linear light; uExtra is the fade's result, in linear light too:
//   2 measures the mean lightness (as screen values) of the old picture, the new one, the result and the
//     plain mix of the two pictures into one texel;
//   3 limits the result so its mean lightness stays within a narrow band of the two pictures' own mixes
//     (a fade that adds light, dips to black or pulses, such as Overexposure, cannot flash through
//     the Depth knob), then mixes the arriving picture back in by uDry.
// The transition blend hands its pictures over with uFadeLight at 1 (step 0 then passes linear light, not
// screen values), so a fade that mixes the two pictures mixes light, as Thauma's own blends do, and does not
// darken at halfway (Athron, 17 Nov 2026). Look fades and custom slots leave it at 0.
uniform sampler2D uThird;
uniform sampler2D uFourth;
uniform sampler2D uMeans;
uniform float uFadeProgress;  // step 3: the progress the fade was drawn at
uniform float uDry;           // step 3: how much of the arriving picture is mixed back in
uniform int uStep;
uniform int uFadeLight;  // step 0: 1 hands the picture over in linear light (the transition blend), 0 in screen values
uniform int uBlend;  // the slot's blend (blendPictures)
out vec4 fragColor;

// How far a transition blend's mean lightness (0..1, screen values) may stray from the plain mix of the two
// pictures. Set against the strobe check's sweeps of the Depth knob over every look fade
// (check_strobe.cpp, strobe-transition-blend-*) and check_blend_range.cpp's transition-blend-*.
const float kTransitionBand = 0.05;

// The mean lightness of a picture in screen values, from a grid of 32 by 32 soft reads (one texel is drawn).
// The pictures are in linear light; each read is taken to screen values (which also cuts it at white).
float meanLightness(sampler2D picture) {
    float sum = 0.0;
    for (int y = 0; y < 32; ++y)
        for (int x = 0; x < 32; ++x) sum += dot(toScreen(texture(picture, (vec2(float(x), float(y)) + 0.5) / 32.0).rgb), kLuma);
    return sum / 1024.0;
}
// The same for the plain mix of the old picture and the new one at uFadeProgress.
float plainMixLightness() {
    float sum = 0.0;
    for (int y = 0; y < 32; ++y)
        for (int x = 0; x < 32; ++x) {
            vec2 at = (vec2(float(x), float(y)) + 0.5) / 32.0;
            sum += dot(toScreen(mix(texture(uThird, at).rgb, texture(uFourth, at).rgb, uFadeProgress)), kLuma);
        }
    return sum / 1024.0;
}

void main() {
    vec3 base = texture(uPicture, vUV).rgb;
    if (uStep == 0) {
        fragColor = vec4(uFadeLight == 1 ? clamp(base, 0.0, 1.0) : toScreen(base), 1.0);
        return;
    }
    if (uStep == 2) {
        fragColor = vec4(meanLightness(uThird), meanLightness(uFourth), meanLightness(uExtra), plainMixLightness());
        return;
    }
    if (uStep == 3) {
        vec4 means = texture(uMeans, vec2(0.5));
        vec3 plain = mix(texture(uThird, vUV).rgb, texture(uFourth, vUV).rgb, uFadeProgress);
        vec3 shown = texture(uExtra, vUV).rgb;
        // A pixel the fade gave up on (a number that is not a number, which some cards give where a fade
        // takes the arccosine of more than one) shows the plain mix there, not black; light past white
        // is cut here, as the measuring cuts it, so the limiter's arithmetic holds.
        if (any(isnan(shown)) || any(isinf(shown))) shown = plain;
        shown = clamp(shown, 0.0, 1.0);
        // The ends belong to the two pictures whatever the fade does there (some give garbage where they
        // are already all one picture): within the first and last fiftieth it eases into the plain mix.
        shown = mix(plain, shown, smoothstep(0.0, 0.02, min(uFadeProgress, 1.0 - uFadeProgress)));
        // The fade's mean lightness may stray by kTransitionBand and no more from the two pictures' own mixes:
        // a cut (a wipe that is half one picture, half the other: the mix of the two means) and the plain mix
        // of light (means.w). The plain mix always reads at or above a cut, so the band only reaches up to the
        // brightness an ordinary blend shows at this Depth. Past it the picture slides towards the plain mix
        // just far enough to bring its mean back to the band's edge; the slide is made in screen values, where
        // the means were measured, so it lands on that edge. Within it (every plain mix, and every fade that
        // only moves or recolours) it is untouched.
        float cutMean = mix(means.x, means.y, uFadeProgress);
        float plainMean = means.w;
        float most = max(cutMean, plainMean) + kTransitionBand;
        float least = max(min(cutMean, plainMean) - kTransitionBand, 0.0);
        float slide = 0.0;
        if (means.z > most) slide = (means.z - most) / max(means.z - plainMean, 1e-4);
        else if (means.z < least) slide = (least - means.z) / max(plainMean - means.z, 1e-4);
        if (slide > 0.0) shown = fromScreen(mix(toScreen(shown), toScreen(plain), clamp(slide, 0.0, 1.0)));
        fragColor = vec4(max(mix(shown, base, clamp(uDry, 0.0, 1.0)), vec3(0.0)), 1.0);
        return;
    }
    vec4 source = texture(uExtra, vUV);
    vec3 c = source.rgb;
    if (any(isnan(c)) || any(isinf(c))) c = vec3(0.0);  // a shader's mistake must not spread
    vec3 over = fromScreen(c);
    vec3 result = composeBlend(base, over, uBlend, uAmount);
    // The "50" copies keep the older slots' opaque output; new modes respect source alpha.
    if (uBlend >= 23) {
        float alpha = isnan(source.a) || isinf(source.a) ? 0.0 : clamp(source.a, 0.0, 1.0);
        result = mix(base, result, alpha);
    }
    fragColor = vec4(max(result, vec3(0.0)), 1.0);
}

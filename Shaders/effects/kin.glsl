// Kin (light shared by family): light spreads between pixels by hue, not by distance. All the reds
// in the picture share one pool of light, all the blues another: a bright red lamp in one corner
// makes every red thing in the frame a little brighter, however far away, and a lone bright blue
// among dark blues dims toward them. The Measures part counts how much light each of 24 hue
// families carries (eased over half a second); each pixel's lightness moves toward its family's,
// the brightest family's members glow a little (and a family carrying nearly as much light glows
// nearly as much, so the glow slides from one to the other as they change places and never hops),
// and greys, having no family, stay as they are.
// Nothing moves and nothing blurs: hue and saturation are kept, only the lightness changes, by no
// less than 0.3 times and no more than 2.5. Knob A share (how far a pixel moves toward its family),
// knob B glow (the brightest family's lift, up to 30%), knob C width (a family spans 1 to 6 hue
// families of 15 degrees), knob D reach (families also lend to their neighbours on the colour
// wheel, at half weight), the fifth control rivalry. The amount fades it in. Thauma's own maths (a hue histogram as a budget
// of light).
const int kKinBins = 24;
const float kKinLeast = 0.3, kKinMost = 2.5;
const float kKinGlowLeast = 1.75;  // bins: the narrowest family the glow lifts (Width at 15%)

// Where a colour sits round the wheel, in bins (0 red, bin k centred on k), and how much it counts
// as coloured (as the Measures part counts it: none below 20% saturation, all from 40%).
vec2 kinHue(vec3 c) {
    c = max(c, vec3(0.0));
    float hi = maxChannel(c), lo = min(c.r, min(c.g, c.b));
    if (hi <= 0.02) return vec2(0.0);
    float span = hi - lo;
    float s = smoothstep(0.2, 0.4, span / hi);
    if (s <= 0.0) return vec2(0.0);
    float hue;
    if (hi == c.r) hue = mod((c.g - c.b) / span + 6.0, 6.0);
    else if (hi == c.g) hue = (c.b - c.r) / span + 2.0;
    else hue = (c.r - c.g) / span + 4.0;
    return vec2(hue / 6.0 * float(kKinBins), s);
}

// How far bin k is round the wheel from `at`, either way.
float kinApart(int k, float at) { return abs(mod(float(k) - at + 12.0, 24.0) - 12.0); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 hs = kinHue(base);
    float s = hs.y;
    float l = lum(base);
    if (s <= 0.0 || l <= 1e-4) return base;  // greys have no family
    float width = mix(1.0, 6.0, uKnob.z);  // in bins
    float wide = 2.5 * width;  // the neighbours reach (the fifth control's middle before 12 Nov 2026)
    // The family's light: the families within the width, each by the share of the picture it covers.
    float light = 0.0, weight = 0.0;
    // The brightest family: the one carrying the most light over the picture (its lightness times
    // the share it covers), so a lone bright speck is not a family.
    float best = 0.0;
    for (int k = 0; k < kKinBins; ++k) {
        float d = kinApart(k, hs.x);
        float t = max(0.0, 1.0 - d / (0.5 * width + 0.5)) + 0.5 * uKnob.w * max(0.0, 1.0 - d / (0.5 * wide + 0.5));
        float w = t * uHueLight[k].y;
        light += w * uHueLight[k].x;
        weight += w;
        best = max(best, uHueLight[k].x * uHueLight[k].y);
    }
    float family = weight > 1e-6 ? light / weight : l;
    float given = mix(l, family, uKnob.x * s);  // (not "shared", a word GLSL keeps for itself: a strict driver refuses it)
    // The brightest family's members glow, up to 30% brighter. Every family glows by its light
    // against the leader's to the eighth power: the leader in full, one carrying nine tenths as
    // much about four tenths, one carrying half next to nothing. So when two families carry nearly
    // the same light and change places, the glow slides from one to the other; picking the one
    // leader made every member of one family drop and of the other rise in a single frame
    // (effects review, 10 Nov 2026). A pixel's glow is the sum over the families it belongs to,
    // never more than the whole. For the glow a family is never narrower than kKinGlowLeast bins
    // (what Width gives at 15%): with one narrow family, a single colour whose hue turned fast
    // stepped from bin to bin and the glow blinked with it (3.33 flashes a second at 60 degrees a
    // second; 0.67 with this floor. Athron's pick 5a, 11 Nov 2026). Share and Reach keep the
    // width the knob gives.
    float member = 0.0;
    if (best > 0.0) {
        for (int k = 0; k < kKinBins; ++k) {
            float near = uHueLight[k].x * uHueLight[k].y / best;
            near *= near;
            near *= near;
            member += near * near * max(0.0, 1.0 - kinApart(k, hs.x) / (0.5 * max(width, kKinGlowLeast) + 0.5));
        }
        member = min(member, 1.0);
    }
    given *= 1.0 + 0.3 * uKnob.y * s * member;
    // Rivalry (the fifth control since 12 Nov 2026, kin-2; as Neighbour Reach it barely showed):
    // none at its middle. To the right the leading family's rivals lose light, up to 60% darker,
    // so the winning colour stands alone; to the left the leader gives way, up to 40% darker, so
    // the other colours come forward.
    float rivalry = (uDetail - 0.5) * 2.0;
    given *= rivalry > 0.0 ? 1.0 - 0.6 * rivalry * s * (1.0 - member) : 1.0 + 0.4 * rivalry * s * member;
    float scale = clamp(given / l, kKinLeast, kKinMost);
    return fadeIn(base, base * scale, uAmount);
}

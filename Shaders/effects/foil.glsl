// Foil (holographic foil): the picture pressed into rainbow foil, like the sticker on a bank card.
// The picture's lightness is the foil's relief; at each point the colour comes from the angle
// between the relief's slope and a light that circles slowly, as a diffraction grating throws a
// colour by angle, so rainbow bands run along every edge and curve and slide round as the light
// moves. Flat parts keep the picture's own colour turned towards cool silver, with a glint where a
// slope faces the light. Relief lights the picture's bumps (brightness changes); Foil keeps the
// light flat and changes the colour. Knob A orbit (still, to a turn every 4 seconds), knob B bands
// (one to eight rainbow bands across a slope), knob C emboss (how deep the relief is pressed),
// knob D metal (the picture's own colours, to silver). The amount fades it in. Thauma's own maths
// (a diffraction grating's colour by angle, laid on the picture's own slopes).
// The softness, in pixels of a 1080-line picture: at the fifth knob's middle the halved picture
// 1's own (what every older look read; it was 3.0 pixels, which read that picture), a third
// to three times that at its ends (effects review repair 10, 12 Nov 2026).
#define kFoilSoft (uBlurSigma[1] * exp2((uDetail - 0.5) * 3.0))

// The relief's height: the picture softened between the two nearest halved pictures, so the fifth
// knob glides and the softness is the same share of the screen at every size (it picked one
// picture by number: a two- or three-place switch, dead on small pictures; foil-1).
float foilHeight(vec2 uv, float level) { return sqrt(clamp(lum(halvedAt(level, uv, false)), 0.0, 1.0)); }

// A smooth rainbow round the wheel, 0..1.
vec3 foilRainbow(float h) {
    vec3 c = 0.5 + 0.5 * cos(kTurn * (h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
    return c * c;
}

// Crinkle (knob 9, set B, 15 Nov 2026): the foil creased. To the right it breaks into flat facets
// (the nearest of a jittered grid of points, about 14 to the screen's height, each facet tilted its
// own way), so the rainbow jumps facet by facet like crumpled foil; to the left it is dented in soft
// hammered hollows (a smooth noise's slope). Each tilt is added to the picture's own slope, so the
// picture still shows through. Nothing at the middle.
vec2 foilCrinkle(vec2 p, float side) {
    const float cells = 14.0;
    vec2 q = p * cells;
    vec2 i = floor(q), f = q - i;
    if (side > 0.0) {
        float best = 1e9;
        vec2 tilt = vec2(0.0);
        for (int y = -1; y <= 1; ++y)
            for (int x = -1; x <= 1; ++x) {
                ivec2 c = ivec2(i) + ivec2(x, y);
                vec2 at = vec2(x, y) + vec2(cellRandom(c, 0xf011u), cellRandom(c, 0xf012u));
                float d = dot(at - f, at - f);
                if (d < best) {
                    best = d;
                    float a = kTurn * cellRandom(c, 0xf013u);
                    tilt = (0.4 + 0.6 * cellRandom(c, 0xf014u)) * vec2(cos(a), sin(a));
                }
            }
        return tilt;
    }
    // Smooth dents: the slope of value noise (corners hashed), eased between corners.
    vec2 w = f * f * (3.0 - 2.0 * f), dw = 6.0 * f * (1.0 - f);
    ivec2 c = ivec2(i);
    float a = cellRandom(c, 0xf015u), b = cellRandom(c + ivec2(1, 0), 0xf015u);
    float d = cellRandom(c + ivec2(0, 1), 0xf015u), e = cellRandom(c + ivec2(1, 1), 0xf015u);
    float k = a - b - d + e;
    return 0.6 * vec2(dw.x * (b - a + k * w.y), dw.y * (d - a + k * w.x));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float sigma = halvedLevelOf(kFoilSoft * uPixelScale);
    // The slope over two pixels of a 1080-line picture either side (a Sobel cross of four reads).
    vec2 d = 2.0 * uPixelScale / vec2(textureSize(uPicture, 0));
    vec2 slope = vec2(foilHeight(uv + vec2(d.x, 0.0), sigma) - foilHeight(uv - vec2(d.x, 0.0), sigma),
                      foilHeight(uv + vec2(0.0, d.y), sigma) - foilHeight(uv - vec2(0.0, d.y), sigma));
    slope *= mix(2.0, 24.0, uKnob.z);
    float crinkle = (uKnob2.w - 0.5) * 2.0;
    // Only where there is picture to crease: over black the foil stays dark (first built creasing
    // the black too, which lit it with loud patches of rainbow; 15 Nov gallery).
    if (crinkle != 0.0) slope += 2.5 * abs(crinkle) * foilCrinkle(toPlane(uv), crinkle) * smoothstep(0.03, 0.3, lum(base));
    float steep = length(slope);
    float a = uPhase * kTurn;
    vec2 light = vec2(cos(a), sin(a));
    vec2 n = steep > 1e-5 ? slope / steep : vec2(0.0);
    float facing = dot(n, light);
    // The grating's colour: by the slope's angle to the light and its steepness.
    float bands = mix(1.0, 8.0, uKnob.y);
    float hue = fract((0.5 + 0.5 * facing) * min(steep, 2.0) * bands + 0.25 * facing);
    float weight = smoothstep(0.02, 0.15, steep);
    float l = lum(base);
    vec3 metal = mix(base, l * vec3(0.9, 0.92, 1.0), uKnob.w);
    metal += 0.25 * pow(max(0.0, facing), 8.0) * weight * max(l, 0.1) * vec3(1.0);
    vec3 colours = foilRainbow(hue);
    // Foil Colours (knob 6, effect upgrades train E, 13 Nov 2026): which rainbow. To the left the
    // full rainbow narrows to a two-tone foil, gold and violet by turns; to the right it pales to a
    // pastel sheen. The full rainbow at the middle, as before.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float t = abs(uKnob2.x - 0.5) * 2.0;
        if (uKnob2.x < 0.5) colours = mix(colours, mix(vec3(1.0, 0.7, 0.15), vec3(0.4, 0.15, 0.9), 0.5 + 0.5 * cos(kTurn * hue)), t);
        else colours = mix(colours, sqrt(colours) * 0.9, t);
    }
    vec3 full = metal + colours * weight * 0.8 * (0.25 + 0.75 * min(l, 1.0));
    // Sheen (knob 8, set B, 15 Nov 2026): a band of light (to the right) or of shadow (to the left)
    // across the foil, square to the orbiting light and swinging across the picture and back once
    // each turn of the orbit, as the light's reflection slides over a tilted card. Still while the
    // orbit is still. Nothing at the middle.
    float sheen = (uKnob2.z - 0.5) * 2.0;
    if (sheen != 0.0) {
        float across = dot(toPlane(uv), light) - 1.1 * sin(a);
        float band = exp(-across * across / 0.018);
        if (sheen > 0.0) full += sheen * band * (0.25 + 0.9 * min(l, 1.0)) * vec3(1.0, 0.98, 0.94);
        else full *= 1.0 + 0.7 * sheen * band;
    }
    // Contrast (knob 7, set B): flat (four tenths the contrast) at the left, punchy (twice and more)
    // at the right, turned round middle grey so blacks and lights both move. As before at the middle.
    float contrast = (uKnob2.y - 0.5) * 2.0;
    if (contrast != 0.0) full = limitBrightness(0.18 * pow(max(full, vec3(0.0)) / 0.18, vec3(exp2(1.2 * contrast))), 6.0);
    return fadeIn(base, full, uAmount);
}

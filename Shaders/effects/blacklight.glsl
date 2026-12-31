// Blacklight (a UV lamp in a dark room): most colours sink to a violet black, while whites and
// strong pigments fluoresce, each glowing a step toward red from where it was, as fluorescent paint
// gives back its light at a longer wavelength: blue glows green, green glows yellow, pink glows hot
// orange; red can go no further and stays red. Whites glow a cold blue-white. Each glow has a soft
// halo, worked out the same way from the blur's softer picture. Hue and lightness are told on the
// screen's scale (the picture to the power 1/2.2), how vivid a colour is in light; the glow is
// added back in light. Knob A lamp (a dim room to near black violet), knob B glow (the halo),
// knob C shift (none to 0.15 of a turn toward red), knob D pigments (only the most vivid colours
// glow, to most colours). The amount fades it in. Thauma's own maths (fluorescence and its Stokes shift toward longer waves).

// Hue (0..1, red 0, yellow 1/6, green 1/3, blue 2/3), saturation and value of a colour on the
// screen's scale.
vec3 blacklightHsv(vec3 c) {
    float hi = maxChannel(c), lo = min(c.r, min(c.g, c.b));
    float span = hi - lo;
    float h = 0.0;
    if (span > 1e-5) {
        if (hi == c.r) h = mod((c.g - c.b) / span, 6.0);
        else if (hi == c.g) h = (c.b - c.r) / span + 2.0;
        else h = (c.r - c.g) / span + 4.0;
        h /= 6.0;
    }
    return vec3(h, hi > 1e-5 ? span / hi : 0.0, hi);
}

// A hue at full saturation and value, in light.
vec3 blacklightHue(float h) {
    vec3 c = clamp(abs(mod(h * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
    return pow(c, vec3(2.2));
}

// The light a colour gives back under the lamp: pigments glow in their shifted hue, whites
// blue-white. Hues up to violet move down the wheel toward red and stop there; purples and pinks
// past violet move up through red into orange. Around violet the two ways are blended, so a
// colour near it never jumps between blue and pink.
vec3 blacklightGlow(vec3 c, float shift, float pigments) {
    vec3 hsv = blacklightHsv(pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)));
    // How vivid it is, told in light, where a strong pastel still counts as a pigment (on the
    // screen's scale its saturation reads half as much).
    float vivid = blacklightHsv(max(c, vec3(0.0))).y;
    float thresholdShift = (uDetail - 0.5) * 0.4;
    float lit = smoothstep(0.45 + thresholdShift, 0.9 + thresholdShift, hsv.z);
    float f = lit * smoothstep(mix(0.8, 0.2, pigments), 1.0, vivid);
    // Whites (knob 6, effect upgrades train D, 13 Nov 2026): how hard whites glow, and what counts
    // as white. At the middle as before: colours under 0.35 vivid glow blue-white, at the old
    // strength. To the right the glow grows to three times and reaches into colour, until at the
    // end every lit colour, however pure, takes the cold white glow on top of its own (a bleached
    // lamp); to the left it shrinks to a third and only the purest whites (under 0.12 vivid) glow.
    float whiteTop = 0.35, whiteGain = 1.0;
    if (uKnob2.x > 0.5 + 1e-4) {
        float t = (uKnob2.x - 0.5) * 2.0;
        whiteTop = mix(0.35, 2.4, t);
        whiteGain = mix(1.0, 3.0, t);
    } else if (uKnob2.x < 0.5 - 1e-4) {
        float t = (0.5 - uKnob2.x) * 2.0;
        whiteTop = mix(0.35, 0.12, t);
        whiteGain = mix(1.0, 0.33, t);
    }
    float w = lit * smoothstep(whiteTop, 0.05, vivid);
    vec3 down = blacklightHue(max(hsv.x - shift, 0.0));
    vec3 up = blacklightHue(fract(hsv.x + shift));
    // A pink within 25 degrees of red takes its glow back toward red as it nears it, so a red
    // leaning to pink and a red leaning to orange glow alike, not orange and red.
    up = mix(up, blacklightHue(0.0), smoothstep(0.93, 1.0, hsv.x));
    vec3 hue = mix(down, up, smoothstep(0.72, 0.8, hsv.x));
    return hue * f * 1.6 + vec3(0.45, 0.6, 1.4) * w * whiteGain;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float lamp = uKnob.x;
    float shift = 0.15 * uKnob.z;
    vec3 room = base * mix(vec3(0.6, 0.5, 0.7), vec3(0.10, 0.03, 0.22), lamp) + vec3(0.012, 0.0, 0.03) * lamp;
    vec3 glow = blacklightGlow(base, shift, uKnob.w);
    vec3 halo = blacklightGlow(smoothRead(uBlur2, uv), shift, uKnob.w) * uKnob.y * 0.9;
    return fadeIn(base, addLight(room, glow + halo), uAmount);
}

// Inkwash: the picture printed in a few inks. Its lightness runs along a ramp from a deep ink
// through two middle inks to a pale paper, and dark ink lines are drawn where it changes. Knob A
// ink (the ramp's hue, round the colour wheel), knob B spread (one ink from dark to pale, to the
// shadows and the lights turning apart, up to half a turn each way, so they can be opposite
// colours; a quarter before 1.1, look format 19 halves an older look's place), knob C lines (none, to
// lines at every faint edge), knob D dither (a smooth ramp, to four flat inks mixed by a fixed 4 by
// 4 dither). The amount fades the inked picture in.
const vec4 kInkLight = vec4(0.16, 0.43, 0.71, 0.96);   // the four inks' lightness, dark to paper
const vec4 kInkColour = vec4(0.06, 0.13, 0.11, 0.025);  // and how much colour each has

vec3 inkKey(int i) {
    float hue = kTurn * (uKnob.x + uKnob.y * 0.5 * (float(i) / 1.5 - 1.0));
    return vec3(kInkLight[i], kInkColour[i] * cos(hue), kInkColour[i] * sin(hue));
}

vec3 inkScreen(vec2 uv) { return toScreen(texture(uPicture, uv).rgb); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // From Kino (Recolor.hlsl: the fill gradient with its dither, and the Roberts cross edge),
    // Unlicense, Keijiro Takahashi. Changed for Thauma: four inks made from one hue and a spread
    // instead of a gradient of keys, the steps between them sharpening as the dither grows, the
    // edge measured on screen values a pixel and a half of a 1080-line picture apart, the line in
    // the darkest ink.
    float dither = uKnob.w;
    float t = toScreen(vec3(lum(base))).r;
    float pos = clamp(3.0 * t + (pattern4(gl_FragCoord.xy) - 0.5) * dither, 0.0, 3.0);
    int i = min(int(pos), 2);
    float soft = 1.0 - 0.97 * dither;
    float f = smoothstep(0.5 - 0.5 * soft, 0.5 + 0.5 * soft, pos - float(i));
    vec3 lab = mix(inkKey(i), inkKey(i + 1), f);

    vec2 h = 1.5 * uPixelScale / vec2(textureSize(uPicture, 0));
    vec3 c0 = toScreen(base), c1 = inkScreen(uv + h);
    vec3 c2 = inkScreen(uv + vec2(h.x, 0.0)), c3 = inkScreen(uv + vec2(0.0, h.y));
    vec3 g1 = c1 - c0, g2 = c3 - c2;
    float g = sqrt(dot(g1, g1) + dot(g2, g2)) * 10.0;
    float start = 4.0 * pow(0.06, uKnob.z) * exp2((uDetail - 0.5) * 3.0);
    float line = smoothstep(start, 2.0 * start, g) * smoothstep(0.0, 0.1, uKnob.z);
    vec3 ink = vec3(0.07, inkKey(0).yz * 0.6);
    lab = mix(lab, ink, line);
    return fadeIn(base, labToLinear(lab), uAmount);
}

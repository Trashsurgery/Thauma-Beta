// Sprout (Surface): dark areas that stay still grow pale branching tendrils, like frost ferns or
// mould threads, from their edges inward; light and motion stop the growth, and a moving thing
// clears what it touches. The kept picture holds the growth at each pixel (red, 0..1) and how long
// it has stood (green, in units of two seconds). Growth needs soil (dark and still), a ridge of a
// fixed ridged noise to run along, and growth beside it: so it starts as seeds at the edges of dark
// still parts and creeps along the ridges, branching where they fork. Motion scrubs it, and it fades
// by a thirtieth a second, the leak, so a scene that changes keeps the tendrils fresh. Shown as
// filaments (the ridges' crests at full size, where the growth has reached), brightest at the
// growing front, in the tint, paler at the young tips, laid on as light; the fifth knob sets their
// thickness, from hairs through today's threads in the middle to roots, and no line is ever drawn
// thinner than a real pixel and a bit (fainter instead), so small pictures get lines and not
// specks (sprout-1). Knob
// A rate (0.5 to 3 a second, so the bottom still creeps: sprout-2), knob B grain (fine to coarse
// ridges), knob C density, knob D tint: frost, moss, bone. Thauma's own (invented 25 Oct 2026): growth from seeds along a fixed noise's ridges,
// a cheap look of branching growth.
// Flagship lift (12 Nov 2026). Knob 6 branch (rests at the middle): how far from a main ridge a twig
// may fork off it and how far off a main line it is drawn, so how often the tendrils branch: to the
// left only twigs hard by a main ridge grow and show (bare stems), to the right twigs fork off and
// run well away from it (a thicket); the kept growth follows, so turning it changes what grows from
// here on, and what is drawn of it changes at once. Knob 7 bloom (rests at 0): the young tips
// take the picture's own colour where they grow (the softened picture's colour, lifted to full
// light), instead of the pale tint, so a garden blooms in the picture's colours.

// The fixed ridge fields, at the grain's scale (14 to 40 pixels of a 1080-line picture): the main
// ridges (a softly bent value noise, its middle the ridge) and finer twigs (a second noise). Worked
// out in the keep pass at half size and carried in the kept picture's blue and alpha, so the full
// size pass only reads them.
float sproutScale() { return mix(14.0, 40.0, uKnob.y); }
vec2 sproutFields(vec2 uv) {
    vec2 p = uv * vec2(textureSize(uPicture, 0)) / uPixelScale / sproutScale();
    vec2 bend = vec2(softNoise(p * 0.5, 0x62656e64u), softNoise(p * 0.5 + 9.3, 0x6f75740au)) - 0.5;
    return vec2(softNoise(p + 1.2 * bend, 0x73707275u), softNoise(p * 2.0 + 5.1, 0x74776967u));
}

// Where the tendrils may grow, 0..1: near the main ridges, or near a twig beside one.
float sproutRidges(vec2 f) {
    float a = 1.0 - abs(2.0 * f.x - 1.0), b = 1.0 - abs(2.0 * f.y - 1.0);
    // Branch: the twigs' gate, 0.75 to 0.95 of the way to a main ridge at the knob's middle; to
    // the left it closes (0.95 to 0.99, twigs only on the ridge), to the right it opens (0.3 to 0.6).
    float branch = uKnob2.x - 0.5;
    float lo = branch >= 0.0 ? mix(0.75, 0.3, 2.0 * branch) : mix(0.75, 0.95, -2.0 * branch);
    float hi = branch >= 0.0 ? mix(0.95, 0.6, 2.0 * branch) : mix(0.95, 0.99, -2.0 * branch);
    return max(a, b * smoothstep(lo, hi, a));
}

// The tendrils' lines, 0..1: each field's middle drawn a constant width (two pixels of a 1080-line
// picture for the main ridges, one for the twigs, at the thickness knob's middle), from its
// distance to the middle over its slope, so a flat stretch of noise never fills in as a blob. The
// slope comes from the kept fields a kept pixel across and up. No line is drawn thinner than 1.2
// real pixels: a line that would be thinner is drawn that wide and fainter by the same share, so
// on a small picture the lines stay lines and do not break into specks, and weigh the same.
float sproutLines(vec2 uv, vec2 f) {
    vec2 t = uKeepTexel;
    vec2 fx = texture(uKeep, uv + vec2(t.x, 0.0)).ba - f, fy = texture(uKeep, uv + vec2(0.0, t.y)).ba - f;
    float px = float(textureSize(uPicture, 0).y) * t.y / uPixelScale;  // 1080p pixels a kept pixel
    float da = abs(f.x - 0.5) / max(length(vec2(fx.x, fy.x)), 1e-4) * px;
    float db = abs(f.y - 0.5) / max(length(vec2(fx.y, fy.y)), 1e-4) * px;
    float thick = exp2((uDetail - 0.5) * 3.0);        // the thickness (the fifth knob): hairs to roots
    float least = 1.2 / uPixelScale;                   // 1.2 real pixels, in 1080p pixels
    float wide = max(2.0 * thick, least), twigWide = max(thick, least);
    float main = (1.0 - smoothstep(0.4 * wide, wide, da)) * min(2.0 * thick / least, 1.0);
    // Branch: how far off a main line a twig is drawn, 2 to 5 line widths at the knob's middle (as
    // always), next to nothing at the left (bare stems) and four times as far at the right (a thicket).
    float branch = uKnob2.x - 0.5;
    float reach = branch >= 0.0 ? mix(1.0, 4.0, 2.0 * branch) : mix(1.0, 0.2, -2.0 * branch);
    float twig = (1.0 - smoothstep(0.3 * twigWide, twigWide, db)) * (1.0 - smoothstep(2.0 * reach * wide, 5.0 * reach * wide, da)) * min(thick / least, 1.0);  // only off a main line
    return max(main, 0.8 * twig);
}

// How much this pixel moved in the last tenth of a second (0..1), both moments from the fast
// history (historyLumNowThen), so a still edge is still.
float sproutMotion(vec2 uv) {
    vec2 lt = historyLumNowThen(uv, 0.1);
    return smoothstep(0.02, 0.08, abs(lt.x - lt.y));
}

vec4 keepStart(vec2 uv) { return vec4(0.0, 0.0, sproutFields(uv)); }

vec4 keepStep(vec2 uv) {
    vec2 k = texture(uKeep, uv).rg;
    vec2 t = uKeepTexel;
    vec2 fields = sproutFields(uv);
    float m = sproutMotion(uv);
    float soil = smoothstep(0.5, 0.2, lum(texture(uBlur2, uv).rgb)) * (1.0 - m);
    // Seeds where dark still soil meets an edge.
    vec2 e = 1.0 / vec2(textureSize(uBlur2, 0));
    float dx = lum(texture(uBlur2, uv + vec2(e.x, 0.0)).rgb) - lum(texture(uBlur2, uv - vec2(e.x, 0.0)).rgb);
    float dy = lum(texture(uBlur2, uv + vec2(0.0, e.y)).rgb) - lum(texture(uBlur2, uv - vec2(0.0, e.y)).rgb);
    float g = k.r;
    if (soil > 0.8 && length(vec2(dx, dy)) > 0.06) g = max(g, 0.02);
    float near = max(max(texture(uKeep, uv + vec2(t.x, 0.0)).r, texture(uKeep, uv - vec2(t.x, 0.0)).r),
                     max(texture(uKeep, uv + vec2(0.0, t.y)).r, texture(uKeep, uv - vec2(0.0, t.y)).r));
    // Growth feeds itself; a neighbour's only starts it, more slowly the fewer pixels the picture has,
    // so a front creeps across the screen at the same pace at any size.
    float ridge = smoothstep(0.55, 0.8, sproutRidges(fields)) * max(min(1.0, 4.0 * g), min(1.0, 4.0 * near) * uPixelScale);
    g += mix(0.5, 3.0, uKnob.x) * uKeepDt * soil * ridge;  // from 0.5: below about 0.42 a seed could never outgrow the fade (sprout-2)
    g = g * (1.0 - m) - uKeepDt / 30.0;  // motion scrubs; the leak: it fades
    g = clamp(g, 0.0, 1.0);
    float age = g > 0.1 ? k.g + uKeepDt / 2.0 : 0.0;
    return vec4(g, min(age, 1.0), fields);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec4 k = texture(uKeep, uv);
    if (k.r <= 0.1) return base;
    float f = smoothstep(0.1, 0.35, k.r) * (1.0 - smoothstep(0.6, 1.0, k.r)) + 0.4 * smoothstep(0.6, 1.0, k.r);
    f *= sproutLines(uv, k.ba);
    // The tint all along, the young tips paler (a third of the way to white).
    const vec3 tints[3] = vec3[3](vec3(0.5, 0.75, 1.0), vec3(0.35, 0.65, 0.25), vec3(1.0, 0.78, 0.45));
    vec3 tint = tints[clamp(uChoice.w, 0, 2)];
    vec3 colour = mix(mix(tint, vec3(1.0), 0.33), tint, smoothstep(0.0, 1.0, k.g));
    if (uKnob2.y > 0.0) {
        // Bloom: the young tips in the picture's own colour here, lifted to full light.
        vec3 here = texture(uBlur2, uv).rgb;
        vec3 ink = here / max(maxChannel(here), 0.02);
        // Bolder (round three, 13 Nov 2026; it read 0.004 of change at the top on the PC): the dye
        // pushed to a full colour and lit to 1.6, the whole tendril takes it at the top (not the
        // young tips alone), and the lines carry half again as much light, so a bloom reads on its
        // own ground instead of sinking into it.
        ink = pow(ink, vec3(2.2)) * 1.6;
        vec3 bloomed = mix(ink, mix(ink, tint, smoothstep(0.0, 1.0, k.g)), 1.0 - uKnob2.y);
        colour = mix(colour, bloomed, uKnob2.y);
        f *= 1.0 + 0.5 * uKnob2.y;
    }
    vec3 s = f * colour * uKnob.z;
    vec3 c = base + s * (1.0 - min(base, vec3(1.0)));
    return fadeIn(base, c, uAmount);
}

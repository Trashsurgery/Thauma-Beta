// Halation (glow): the bright parts bloom into a soft light that spreads past their edges.
// The glow itself is made by effects/bloom.glsl over several smaller pictures and arrives in
// uExtra; this lays it over the picture. Knob A size, knob B threshold (used by the bloom passes);
// knobs 6 bleed and 7 tint (set B, below).
// The amount drives the glow's strength: the glow is laid on in full at 4 times its gathered
// light (the brightest parts blow out, as a real halation does), a middle amount lays on 1.8
// times, and the bottom of the range is a touch gentler than straight (the picture answers added
// light a little more than evenly in its dark parts), so a middle amount is a plain glow and 10%
// a tenth of one.
// Warmth (the fifth knob, once Bloom Spread, which slid the glow off its lights): the glow in its
// lights' own colour at the middle, warmer (towards amber) to the right and cooler (towards blue)
// to the left. The glow keeps its brightness either way, so only its colour moves.
// The glow is as wide against the picture at every picture size (the engine weighs its levels by
// the picture's lines, halation-2), and uGlowScale evens out how much light the levels gather.
uniform float uGlowScale;

vec3 warmed(vec3 glow) {
    float t = clamp((uDetail - 0.5) * 2.0, -1.0, 1.0);
    vec3 tint = t >= 0.0 ? mix(vec3(1.0), vec3(1.35, 1.0, 0.6), t) : mix(vec3(1.0), vec3(0.7, 0.95, 1.4), -t);
    vec3 tinted = glow * tint;
    return tinted * (lum(glow) / max(lum(tinted), 1e-5));
}

// Bleed (knob 6, set B, 15 Nov 2026): the glow gathered again over two rings of six reads round each
// point, out to a tenth of the screen's height at the right (more with a larger size), and laid on
// wider and stronger, so it reaches about three times as far; to the left the wide part is taken
// back out, so the glow hugs its lights, crisp. As before at the middle.
vec3 halationBleed(vec2 uv, vec3 glow, float b) {
    float reach = abs(b) * 0.1 * mix(0.6, 1.4, uKnob.x);
    if (b < 0.0) reach = 0.04 * mix(0.6, 1.4, uKnob.x);
    vec3 sum = glow;
    for (int i = 0; i < 12; ++i) {
        float a = kTurn * (float(i) + (i < 6 ? 0.0 : 0.5)) / 6.0;
        float r = reach * (i < 6 ? 0.45 : 1.0);
        sum += warmed(uGlowScale * texture(uExtra, uv + r * vec2(cos(a) / uAspect, sin(a))).rgb);
    }
    vec3 wide = sum / 13.0;
    if (b < 0.0) return max(glow + 0.9 * (-b) * (glow - wide), 0.5 * glow);
    return mix(glow, wide, 0.6 * b) + 1.4 * b * wide;
}

// Tint (knob 7, set B): the glow takes one colour, keeping its brightness. In its lights' own colours
// at the middle, as before; the colour comes in over a fifth of the knob either way and runs round the
// wheel, the warm half to the left (cyan, green, yellow to red at the end), the cool half to the right
// (cyan, blue, violet to red at the end).
vec3 halationTint(vec3 glow, float t) {
    vec3 c = 0.5 + 0.5 * cos(kTurn * (0.5 + 0.5 * t + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
    c *= c;
    vec3 tinted = c * (lum(glow) / max(lum(c), 1e-4));
    return mix(glow, tinted, smoothstep(0.0, 0.4, abs(t)));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 glow = warmed(uGlowScale * texture(uExtra, uv).rgb);
    float bleed = (uKnob2.x - 0.5) * 2.0, tint = (uKnob2.y - 0.5) * 2.0;
    if (bleed != 0.0) glow = halationBleed(uv, glow, bleed);
    if (tint != 0.0) glow = halationTint(glow, tint);
    float gain = 4.0 * uAmount * mix(0.8, 1.0, uAmount);
    // Glow Strength (knob 8, 1.1, set B ranges; his note asked for the amount's top to lay the glow
    // on twice as hard, done as a knob so the amount keeps fading in as it always did): half as hard
    // at the left, twice at the right, as before in the middle.
    if (uKnob2.z != 0.5) gain *= exp2((uKnob2.z - 0.5) * 2.0);
    return base + gain * glow;
}

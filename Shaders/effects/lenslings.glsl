// Lenslings (lens creatures): little lenses with wobbling rims wander over the picture, each
// bulging what is under it. Knob A size, knob B speed (the speed moves uPhase). Knob 6 count (1 to
// 13; 7 at its middle, as it always was) and knob 7 rim (effect upgrades, 12 Nov 2026;
// docs/design/effects-upgrades.md): nothing at its middle; to the right each lens catches the light
// along the top of its rim and shades along the bottom, as a glass bead does, so a lens shows on a
// soft picture too; to the left each rim is drawn as a dark ring.
// Paths use whole numbers of turns per 64 units of phase, so the clock can wrap without a jump.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float size = mix(0.06, 0.3, uKnob.x);
    float t = kTurn * uPhase / 64.0;
    int count = uChoice2.x + 1;
    vec2 shift = vec2(0.0);
    float lit = 0.0, shaded = 0.0, ring = 0.0;
    for (int i = 0; i < 13; ++i) {
        if (i >= count) break;
        float fi = float(i);
        vec2 centre = vec2(0.45 * uAspect * sin(t * float(3 + i) + 1.7 * fi),
                           0.42 * sin(t * float(5 + (i * 3) % 7) + 0.9 * fi + 0.4));
        vec2 d = p - centre;
        float r = length(d);
        float a = atan(d.y, d.x);
        float rim = size * (0.75 + 0.06 * fi) *
                    (1.0 + 0.12 * sin(3.0 * a + t * float(7 + i)) + 0.07 * sin(5.0 * a - t * float(11 - i)));
        if (r < rim) {
            float k = 1.0 - (r / rim) * (r / rim);
            shift -= d * uDetail * k * k;  // read nearer the middle of the lens: a bulge
            // The rim's band: the outer fifth of the lens, soft on its inner side.
            float band = smoothstep(0.62, 0.9, r / rim) * (1.0 - smoothstep(0.95, 1.0, r / rim));
            float up = d.y / max(r, 1e-5);
            lit += band * max(up, 0.0) * max(up, 0.0);
            shaded += band * max(-up, 0.0);
            ring += band;
        }
    }
    vec3 lensed = texture(uPicture, toUV(p + shift)).rgb;
    float rimKnob = (uKnob2.y - 0.5) * 2.0;
    if (rimKnob > 1e-4) {
        // Light along the top of the rim, never past twice what is there plus a little; shade below.
        lensed = lensed * (1.0 - 0.6 * rimKnob * min(shaded, 1.0)) + rimKnob * min(lit, 1.0) * (0.12 + 0.8 * lensed);
    } else if (rimKnob < -1e-4) {
        lensed *= 1.0 - 0.85 * -rimKnob * min(ring, 1.0);
    }
    return fadeIn(base, lensed, uAmount);
}

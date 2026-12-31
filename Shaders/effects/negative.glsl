// Negative (invert, darks first): light becomes dark and colours turn to their opposites. As the
// amount rises the dark parts turn first and the bright parts follow; at full everything is
// turned. Knob A how far the darks lead, knob B keep hue (only lightness turns over). Knobs 6 to 8:
// iris, iris shape, ghost.
// Iris Shape (knob 7, knobs set A, 15 Nov 2026): the iris's outline, morphing from a square at the
// left through a diamond to the circle in the middle (as before), then a five-pointed star and a
// cat's-eye slit at the right; each a distance from the middle that equals the circle's on its
// widest line, so Iris opens them alike.
float negativeIrisAt(vec2 p, int shape) {
    if (shape == 0) return max(abs(p.x), abs(p.y));
    if (shape == 1) return 0.75 * (abs(p.x) + abs(p.y));
    if (shape == 2) return length(p);
    if (shape == 3) {
        float a = atan(p.y, p.x) - 0.5 * kHalfTurn;
        return length(p) * (1.0 - 0.32 * cos(5.0 * a)) / 0.68;
    }
    return length(vec2(3.2 * p.x, p.y));
}
float negativeIris(vec2 p, float knob) {
    float m = clamp(knob, 0.0, 1.0) * 4.0;
    int i = int(min(floor(m), 3.0));
    return mix(negativeIrisAt(p, i), negativeIrisAt(p, i + 1), m - float(i));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 lab = linearToLab(base);
    float light = clamp(lab.x, 0.0, 1.0);
    vec3 turned = vec3(clamp(2.0 * uDetail - light, 0.0, 1.0), mix(-lab.yz, lab.yz, uKnob.y));
    float lead = uKnob.x;
    float bend = mix(mix(1.0, 0.55, lead), mix(1.0, 2.4, lead), light);
    float w = pow(clamp(uAmount, 0.0, 1.0), bend);
    // Iris (knob 6, effect upgrades train E, 13 Nov 2026): the turn held inside a soft circle at
    // the left (the circle closing toward the middle as the knob goes left), outside one at the
    // right (a plain disc opening from the middle); the whole picture at the knob's middle, as before.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float dist = abs(uKnob2.y - 0.5) > 1e-4 ? negativeIris(toPlane(uv), uKnob2.y) : length(toPlane(uv));
        if (uKnob2.x < 0.5) {
            float r = mix(1.2, 0.0, (0.5 - uKnob2.x) * 2.0);
            w *= 1.0 - smoothstep(r - 0.08, r + 0.08, dist);
        } else {
            float r = mix(0.0, 1.1, (uKnob2.x - 0.5) * 2.0);
            w *= smoothstep(r - 0.08, r + 0.08, dist);
        }
    }
    vec3 result = labToLinear(mix(lab, turned, w));
    // Ghost (knob 8, knobs set A, 15 Nov 2026): the picture from a moment ago, turned, laid over the
    // live one, so whatever has not changed cancels and only movement shows. Toward the right the
    // past's negative: still parts go to flat grey, moving things outlined in negative light; toward
    // the left only the past's colours are turned: still parts go grey in colour but keep their
    // light, movement leaves coloured fringes. The ghost comes in over the first quarter of the
    // knob's way, and its moment reaches back from a tenth of a second to two seconds over the rest
    // (the history, which Negative then records: Engine's effectReadsPast). None in the middle.
    if (abs(uKnob2.z - 0.5) > 1e-4) {
        float t = abs(uKnob2.z - 0.5) * 2.0;
        float strength = smoothstep(0.0, 0.25, t) * clamp(uAmount, 0.0, 1.0);
        float back = mix(0.1, 2.0, smoothstep(0.2, 1.0, t));
        vec3 then = pastAny(uv, back);
        // The live picture as the history holds it (half or quarter size), so a still picture
        // cancels to flat grey, fine detail too (reader's look; as Tide and Afterimage do).
        vec3 now = nowAsAny(uv, back);
        vec3 ghost;
        if (uKnob2.z > 0.5) {
            ghost = fromScreen(clamp(0.5 * (toScreen(now) + 1.0 - toScreen(then)), 0.0, 1.0));
        } else {
            vec3 past = linearToLab(then);
            ghost = labToLinear(vec3(lab.x, 0.5 * (linearToLab(now).yz - past.yz)));
        }
        result = mix(result, ghost, strength);
    }
    return result;
}

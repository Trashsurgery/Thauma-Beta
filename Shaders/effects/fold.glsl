// Fold (mirror): one side of a fold line is laid over the other: left-right, top-bottom or
// four ways. Knob A the way, knob B where the fold line sits. Over the lower half of the amount points
// slide from where they are to where the fold puts them, and the folded picture fades in.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float angle = (uKnob.z - 0.5) * 6.2831853;
    float side = uChoice.w == 0 ? -1.0 : 1.0;  // a two-way pick (fold-1); stored knobs cut at the middle as before
    vec2 p = turn(toPlane(uv), angle);
    float at = (uKnob.y - 0.5) * 2.0;
    // Knob 6 Slide (effect upgrades train J, 13 Nov 2026): the fold line travels. Still in the
    // middle; to either side it sweeps back and forth on the effect's clock (a whole-turn sine, so
    // the clock's wrap never jumps), up to 60% of the way across, one way at the left and the other
    // at the right; the mirror becomes a motion effect.
    if (abs(uKnob2.x - 0.5) > 1e-4) at += (uKnob2.x - 0.5) * 1.2 * (0.5 + 0.5 * sin(kTurn * uPhase));
    vec2 line = vec2(at * 0.5 * uAspect, at * 0.5);
    vec2 q = p;
    if (uChoice.x != 1) q.x = line.x + side * abs(p.x - line.x);  // left-right: the right side shows on both
    if (uChoice.x != 0) q.y = line.y + side * abs(p.y - line.y);  // top-bottom: the top shows on both
    // The slide finishes half way up the amount, so from there the fold is whole and the amount
    // only fades it in (Athron's pick "a", 12 Nov 2026, as Rosette).
    vec2 s = mix(p, q, smoothstep(0.0, 0.5, uAmount));
    return fadeIn(base, mirrored(toUV(turn(s, -angle))), uAmount);
}

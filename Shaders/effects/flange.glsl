// Flange (Pattern): the picture mixed with a copy of itself shifted a small distance that sweeps
// slowly back and forth through nothing, with the mix fed back into itself, as a flanger does to a
// sound. At the ends of the sweep the copy sits clearly apart; through the middle it falls into the
// picture and the fed-back echoes interfere, so edges comb into fine ripples that sweep across with
// the sweep. Flat areas are unchanged. The kept picture holds the fed-back picture (screen values,
// red to blue): the picture plus the feedback times last frame's kept picture read back along the
// shift, over 1 + feedback so a flat area keeps its own value; then 3% of the way back to the
// picture, the leak, so with the feedback at most 0.9 the loop always dies away. Shown as the picture and the kept picture read forward along
// the shift, mixed equally, with the live picture's fine detail, under a soft shoulder. Knob A rate
// (still to half a sweep a second, after Yin-Yang's pace), knob B width (0 to 6% of the screen's
// height), knob C feedback (0 to 0.9), knob D angle (half way round, from across). Thauma's own
// (invented 25 Oct 2026): a flanger, a signal mixed with a short swept delay of itself with
// feedback, carried over to a swept shift of the picture.

// This moment's shift, in picture coordinates: sweeping through nothing once each turn of the clock.
vec2 flangeShift() {
    float a = uKnob.w * kHalfTurn;
    return mix(0.0, 0.06, uKnob.y) * cos(kTurn * uPhase) * vec2(cos(a) / uAspect, sin(a));
}

vec3 flangeWant(vec2 uv) { return toScreen(texture(uBlur0, uv).rgb); }

vec4 keepStart(vec2 uv) { return vec4(flangeWant(uv), 0.0); }

vec4 keepStep(vec2 uv) {
    vec3 p = flangeWant(uv);
    float fb = 0.9 * uKnob.z;
    vec3 echo = texture(uKeep, uv - flangeShift()).rgb;
    vec3 k = (p + fb * echo) / (1.0 + fb);
    k = mix(k, p, 0.03);  // the leak
    return vec4(clamp(k, 0.0, 1.5), 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 at = uv + flangeShift();
    // The kept picture forward along the shift, with that place's fine detail from the live picture.
    // The kept picture read in linear light (keepLightAt), so no dark rim sits on the dark side of
    // its edges (effects review repair 11).
    vec3 copy = max(keepLightAt(at, false) + texture(uPicture, at).rgb - texture(uBlur0, at).rgb, vec3(0.0));
    vec3 c = toScreen(mix(base, copy, uDetail));
    // Knob 6 Invert (effect upgrades train I, 13 Nov 2026): how the copy meets the picture. Mixed in,
    // as before, in the middle; to the right the copy is subtracted (the picture lifted by the copy's
    // share, less the copy), so the flange hollows where the copy is brighter and flat areas keep
    // their value; to the left the copy only lightens (the brighter of the two), a solid ghost.
    if (uKnob2.x > 0.5 + 1e-4) c = mix(c, toScreen(max(base * (1.0 + uDetail) - uDetail * copy, vec3(0.0))), (uKnob2.x - 0.5) * 2.0);
    else if (uKnob2.x < 0.5 - 1e-4) c = mix(c, toScreen(mix(base, max(base, copy), uDetail)), (0.5 - uKnob2.x) * 2.0);
    c = mix(c, 0.9 + 0.1 * tanh((c - 0.9) / 0.1), step(0.9, c));  // a soft shoulder above 0.9
    return fadeIn(base, fromScreen(c), uAmount);
}

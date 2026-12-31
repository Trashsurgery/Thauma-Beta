// Afterimage (the eye's negative): where a bright or coloured thing was a moment ago and is no
// longer, its opposite colour appears and fades, as the eye's afterimage does after staring at a
// lamp. A red shape that moved leaves a cyan ghost; a white flash a dim violet shadow. The past is
// read from the picture history twice (hold seconds ago, and twice that for the fading tail); only
// where the past was lighter than now does a ghost appear, in the past colour's opposite (its OkLab
// colour axes turned round) at the past's lightness, and the tired spot darkens the live picture a
// little, as fatigue does. A neutral light leaves a dimmer ghost tinted violet. Nothing of the
// past's own colours ever shows. Knob A hold (0.1 to 1.5 seconds), knob B opposite colour (0 a grey
// ghost, 1 the full opposite hue), knob C strength, knob D threshold (how big a departure makes a
// ghost, so noise makes none). A still picture is untouched. The amount fades it in.
// Thauma's own maths (opponent-colour fatigue, modelled as the past minus the present).
vec3 afterGhost(vec3 past, float opposite) {
    vec3 lab = linearToLab(past);
    float chroma = length(lab.yz);
    float neutral = 1.0 - smoothstep(0.02, 0.08, chroma);
    vec2 ab = -lab.yz * opposite * 1.2 + neutral * vec2(0.025, -0.05) * opposite;
    // The ghost's lightness is the past's: a neutral one at a third of it.
    return labToLinear(vec3(lab.x * mix(1.0, 0.6, neutral), ab));
}

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float hold = mix(0.1, 1.5, uKnob.x);
    vec3 p1 = pastAny(uv, hold), p2 = pastAny(uv, 2.0 * hold);
    // The past is told against the present as the rings hold it (as soft as the past is): told
    // against the sharp live picture, every hard edge and fine line of a still picture looked
    // lighter in the past on its dark side and grew a violet fringe (afterimage-1).
    float th = 0.4 * uKnob.w;
    // Knob 6 Both Ways (effect upgrades train H, 13 Nov 2026): which departures leave a ghost. In
    // the middle only where the past was lighter than now (the old rule); to the right where it
    // was lighter or darker, both ways; to the left only where it was darker (the rule reversed).
    float lighter1 = linearToLab(p1).x - linearToLab(nowAsAny(uv, hold)).x;
    float lighter2 = linearToLab(p2).x - linearToLab(nowAsAny(uv, 2.0 * hold)).x;
    if (uKnob2.x > 0.5 + 1e-4) {
        float t = (uKnob2.x - 0.5) * 2.0;
        lighter1 = mix(lighter1, abs(lighter1), t);
        lighter2 = mix(lighter2, abs(lighter2), t);
    } else if (uKnob2.x < 0.5 - 1e-4) {
        float t = (0.5 - uKnob2.x) * 2.0;
        lighter1 = mix(lighter1, -lighter1, t);
        lighter2 = mix(lighter2, -lighter2, t);
    }
    float d1 = smoothstep(th, th + 0.2, lighter1);
    float d2 = uDetail * smoothstep(th, th + 0.2, lighter2);
    float strength = uKnob.z;
    vec3 ghost = (afterGhost(p1, uKnob.y) * d1 + afterGhost(p2, uKnob.y) * d2) * strength;
    vec3 c = addLight(live * max(1.0 - (d1 + d2) * strength * 0.3, 0.0), ghost);
    return fadeIn(live, c, uAmount);
}

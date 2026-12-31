// Warble (tape warble): lines sway sideways as if the tape stretched: a slow wow down the
// screen and a quicker ripple along the lines, with the colours a touch apart. Knob A speed (it
// moves uPhase), knob B ripple. The amount sets how far lines move. Waves use whole numbers of
// turns per 64 units of phase, so the clock can wrap without a jump. Knob 6 wave length (effect
// upgrades, train 4, 12 Nov 2026): nothing at its middle; to the right the waves down the screen
// stretch to four times their length (one long wow), to the left they shorten to a quarter (a
// flutter). The waves' time terms are untouched, so the clock still wraps without a jump.
vec3 runEffect(vec2 uv) {
    float t = kTurn * uPhase / 64.0;
    float y = uv.y * exp2((0.5 - uKnob2.x) * 4.0);
    float wow = 0.6 * sin(t * 23.0 + kTurn * 0.8 * y) + 0.4 * sin(t * 38.0 - kTurn * 1.7 * y);
    float ripple = 0.5 * sin(t * 211.0 + kTurn * 37.0 * y) + 0.3 * sin(t * 157.0 - kTurn * 61.0 * y) +
                   0.2 * sin(t * 293.0 + kTurn * 97.0 * y);
    float dx = uAmount * (0.03 * wow + 0.012 * uKnob.y * ripple) / uAspect;
    // Read folded back at the sides, so the edges never smear inwards as the lines sway (warble-1).
    return vec3(mirrored(vec2(uv.x + (1.0 + 0.5 * uDetail) * dx, uv.y)).r, mirrored(vec2(uv.x + dx, uv.y)).g,
                mirrored(vec2(uv.x + (1.0 - 0.5 * uDetail) * dx, uv.y)).b);
}

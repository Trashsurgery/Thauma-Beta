// Revenant (memory echo): a double exposure of the picture as it was a while ago, from the
// picture history. Knob A how long ago (0.05 to 1 second from the fast history, 0.5 to 8 seconds
// from the slow one), knob B tint (turns the echo's hue), knob C the source: fast or slow history.
// Knob D locks it to the bar: then knob A picks 1, 2 or 4 bars back at the tempo (halved when the
// history cannot reach that far), so the echo returns exactly on the beat.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 echoUV = 0.5 + (uv - 0.5) / exp2((uDetail - 0.5) * 2.0);
    vec3 echo;
    if (uChoice.w == 1) {
        float bars = barsThatFit(uKnob.x < 1.0 / 3.0 ? 1.0 : (uKnob.x < 2.0 / 3.0 ? 2.0 : 4.0));
        echo = pastExact(uSlow, uSlowSlices, uSlowHead, uSlowFilled, uSlowRate, uSlowSince, echoUV, bars * uBarSeconds);
    } else {
        echo = uChoice.z == 0 ? pastFast(echoUV, mix(0.05, 1.0, uKnob.x)) : pastSlowSmooth(echoUV, mix(0.5, 8.0, uKnob.x));
    }
    // A shrunken echo (Echo Zoom below the middle) ends at its own edge: past it there is no echo,
    // not the edge's colour dragged out to the frame as straight bars.
    echo *= all(greaterThanEqual(echoUV, vec2(0.0))) && all(lessThanEqual(echoUV, vec2(1.0))) ? 1.0 : 0.0;
    // Knob 6 Moved Only (effect upgrades train H, 13 Nov 2026): where the echo shows. Everywhere in
    // the middle; to the right only where the picture has changed since the echo's moment (so the
    // echo reads on a busy feed); to the left only where it has not, a glow on what stayed. Judged
    // before the tint turns the echo's hue.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        vec3 now = texture(uPicture, echoUV).rgb;
        float moved = smoothstep(0.03, 0.15, length(echo - now) / (0.3 + lum(now) + lum(echo)));
        echo *= uKnob2.x > 0.5 ? mix(1.0, moved, (uKnob2.x - 0.5) * 2.0) : mix(1.0, 1.0 - moved, (0.5 - uKnob2.x) * 2.0);
    }
    echo = turnHue(echo, uKnob.y * kTurn);
    vec3 exposed = base + echo * max(vec3(1.0) - base, vec3(0.0));
    return fadeIn(base, exposed, uAmount);
}

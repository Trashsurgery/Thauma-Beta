// Dry: the picture as it arrived at the effects rack, mixed back in at this place in the run, so
// the effects before it are faded back towards the untouched picture and the ones after it act on
// that mix. The amount is the depth: at full the picture leaves Dry as it entered the rack. It
// mixes in OkLab like every amount (fadeIn). The engine binds the rack's arriving picture as
// uExtra. The same pass mixes the whole rack back by the FX mix (Engine::runRack).
// Light over 7.4 eased so it stays under 7.9, under the guard checks' 8; anything at or under 7.4
// passes untouched, so ordinary and bright light is as it was.
vec3 dryUnderLimit(vec3 c) {
    float peak = maxChannel(c);
    if (peak <= 7.4) return c;
    return c * ((7.4 + 0.5 * tanh((peak - 7.4) / 0.5)) / peak);
}

vec3 runEffect(vec2 uv) {
    vec3 wet = texture(uPicture, uv).rgb;
    vec3 dry = texture(uExtra, uv).rgb;
    vec3 w = linearToLab(wet), d = linearToLab(dry);
    d.yz = mix(w.yz, d.yz, 2.0 * uDetail);
    vec3 restored = labToLinear(d);
    // Chroma Restore above the middle pushes colour past the plain picture's; on bright colours
    // that ran far over the limit the later stages expect. Held under it there.
    if (uDetail > 0.5) restored = dryUnderLimit(restored);
    // Knob 6 Wipe (effect upgrades train J, 13 Nov 2026): the dry picture on one side of the screen
    // only, the effects' picture on the other, split down the middle with a soft edge: dry on the
    // right at the right end, on the left at the left end, the whole picture in the middle. The FX
    // mix pass, which draws with this shader, holds this knob at its middle (Engine::runRack).
    float depth = uAmount;
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float side = smoothstep(-0.05, 0.05, (uv.x - 0.5) * sign(uKnob2.x - 0.5));
        depth *= mix(1.0, side, abs(uKnob2.x - 0.5) * 2.0);
    }
    return fadeIn(wet, restored, depth);
}

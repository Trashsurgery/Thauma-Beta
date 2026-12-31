// Silver (film grain): grain that changes every frame, strongest in the mid-tones, still there in
// the brights and none at black. Knob A grain size (1 to 5 pixels at 1080p), knob B colour (grey
// grain to coloured grain). The amount drives the grain itself: its strength, and its size (fine
// at a low amount, coarser towards full, like a pushed film), so a middle amount is plainly grain.
// The grain averages out over any patch of the screen, so it never flickers as a whole.
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float size = mix(1.0, 5.0, uKnob.x) * mix(0.7, 1.3, uAmount) * uPixelScale;
    vec2 at = gl_FragCoord.xy / size;
    uint frame = uint(uFrame) * 3u;
    // Hold (knob 6, effect upgrades train E, 13 Nov 2026): to the right the grain is held for a
    // run of frames (two to thirty) before it changes, a pushed stop-motion grain; to the left it
    // stops changing and the one pattern slides down the picture instead, as a scratched print's
    // does, faster the further left. New every frame at the middle, as before.
    if (uKnob2.x > 0.5 + 1e-4) {
        float hold = floor(mix(2.0, 31.0, (uKnob2.x - 0.5) * 2.0));
        frame = uint(floor(float(uFrame) / hold)) * 3u;
    } else if (uKnob2.x < 0.5 - 1e-4) {
        frame = 7u;
        at.y += float(uFrame) * mix(0.5, 6.0, (0.5 - uKnob2.x) * 2.0);
    }
    float grey = softNoise(at, frame) - 0.5;
    vec3 coloured = vec3(softNoise(at + 17.0, frame + 1u), softNoise(at + 41.0, frame + 2u), softNoise(at + 73.0, frame + 3u)) - 0.5;
    vec3 grain = mix(vec3(grey), coloured, uKnob.y);
    vec3 s = toScreen(base);
    vec3 weight = 4.0 * s * (1.0 - s) + 0.9 * uDetail * s;
    // Light past white is put back after the grain (toScreen and fromScreen stop at white), so a
    // hot light keeps its brightness and colour; below white the picture is as before.
    return fromScreen(s + 0.65 * uAmount * grain * weight) + max(base - 1.0, vec3(0.0));
}

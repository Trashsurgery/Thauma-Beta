// Mire (datamosh): the picture as a broken video stream that has lost its key frames. A stale
// picture is carried along by the live picture's motion (Mire's own motion search, block by block)
// while its detail stays old: blocks keep sliding, colours bleed along the motion, and now and
// then a key frame brings the live picture back, eased over a few frames. Knob A block size (8 to
// 64 pixels of a 1080-line picture, even by ratio; starts at 16), knob B drift (how far the motion
// carries the stale picture, none to twice as far, and how long a block keeps its old motion when
// the picture stops), knob C bleed (blocks sliding on their own, colours smeared along the motion,
// stripes of the live picture showing through, blocks that miss a key frame), knob D refresh (key
// frames from one every 8 seconds to 2.5 a second; it moves uPhase, which counts them). The stale
// picture is drawn by motion.glsl's passes and arrives in uExtra. The blocks are fixed to the
// screen. The amount fades it in.
// Flagship lift (12 Nov 2026), in motion.glsl and the engine's clock. Knob 6 heal (rests at 0): the
// stale picture recovers towards the live one between key frames, slowly at the left to within a
// quarter of a second at the right, so the glitch keeps healing itself and the key frames become
// a snap back from a near-clean picture. Knob 7 beat key (a choice: off, each beat, each bar; rests
// off): the key frames land on the music instead of the refresh knob's clock, so the picture snaps
// back clean on the beat or the downbeat (the refresh knob then sets nothing).
uniform ivec2 uGrid;     // blocks across and down
uniform float uKeyHalf;  // half a key frame's ease, in steps of uPhase

// From KinoDatamosh (Datamosh.shader, frag_mosh: noise that looks like the bases of a block
// transform, through which the original picture shows into the worked one), MIT, Copyright (C)
// 2016 Keijiro Takahashi. Changed for Thauma: true two-way bases of the block (the lowest four
// along each side, the higher the fainter), not stripes of any frequency; chosen afresh at each
// key frame and eased into; how many blocks and how strongly is the bleed; drawn over the stale
// picture, never kept in it, so it cannot build up.
float mireStripes(vec2 uv, float n) {
    ivec2 block = ivec2(uv * vec2(uGrid));
    vec4 r = mireBlockRandom(block, n, 0x6d5u);
    if (r.w >= uKnob.z) return 0.0;
    vec2 wave = floor(r.xy * 4.0);
    if (wave.x + wave.y < 0.5) wave.x = 1.0;
    vec2 at = fract(uv * vec2(uGrid));
    float basis = cos(kHalfTurn * wave.x * at.x) * cos(kHalfTurn * wave.y * at.y);
    return basis * uKnob.z * (0.5 + r.z) * (1.0 - 0.15 * max(wave.x, wave.y));
}

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    vec3 stale = texture(uExtra, uv).rgb;
    float n = floor(uPhase);
    float stripes = mix(mireStripes(uv, n), mireStripes(uv, n + 1.0), mireKey(uPhase, uKeyHalf));
    vec3 c = clamp(stale + (live - stale) * stripes * (2.0 * uDetail), 0.0, 7.5);
    return fadeIn(live, c, uAmount);
}

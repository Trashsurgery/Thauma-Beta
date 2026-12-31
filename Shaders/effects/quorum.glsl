// Quorum (Time): a pixel may change only when enough of its neighbours want to change too. Lone
// changes (noise, thin lines, small movements) are vetoed and the old picture stays; big coherent
// changes carry the vote and sweep through, and because each pixel waits for its neighbours the
// change spreads as a front from where the vote first carried. The kept picture holds the shown
// picture (the square root of its light, red to blue) and how recently the vote carried there
// (alpha). A pixel wishes to change where the live picture is far from what it shows; its
// neighbours' wishes on two rings (and, at 0.8 weight, where the vote carried last frame, so the
// front spreads) are counted against the quorum, raised patch by patch so a cut arrives as fronts.
// The leak, the seep: 1% of the way to the live picture every frame (at 60 a second) regardless,
// so a vetoed change still arrives in a few seconds and the picture never sticks on an old frame;
// the fifth knob sets it, from none at the left (a lone change waits for the vote) to eight times
// as fast at the right. Shown with the live picture's fine detail; where the vote carries this
// frame, the front glows faintly. Knob A quorum (0.2 to 0.8 of the neighbours), knob B reach (2 to
// 12 kept pixels of a 1080-line picture), knob C speed (0.2 to 1 of the way a frame), knob D front
// glow. Thauma's own (invented 25 Oct 2026): a majority-vote cellular update.

// The kept picture is held as the square root of the light, near enough the screen's values and far
// cheaper to reach, since every pixel works out thirteen wishes a frame.
vec3 quorumWant(vec2 uv) { return sqrt(max(texture(uBlur0, uv).rgb, vec3(0.0))); }

// Does the pixel at uv wish to change (0..1), and how recently did its vote carry.
vec2 quorumWish(vec2 uv) {
    vec4 k = texture(uKeep, uv);
    return vec2(smoothstep(0.03, 0.15, dot(abs(quorumWant(uv) - k.rgb), vec3(1.0 / 3.0))), k.a);
}

vec4 keepStart(vec2 uv) { return vec4(quorumWant(uv), 0.0); }

vec4 keepStep(vec2 uv) {
    vec4 k = texture(uKeep, uv);
    vec3 want = quorumWant(uv);
    float reach = mix(2.0, 12.0, uKnob.y) * uPixelScale;  // in a 1080-line picture's kept pixels
    vec2 here = quorumWish(uv);
    float wishes = here.x, carried = 0.0;
    // Two rings, an inner one at half the reach, each turned by its own fixed amount per pixel so the
    // vote has no grain of its own to print as a pattern.
    float spin = kTurn * cellRandom(ivec2(uv / uKeepTexel), 0x51756f72u);
    vec2 dir = vec2(cos(spin), sin(spin));
    const mat2 kEighth = mat2(0.707106781, 0.707106781, -0.707106781, 0.707106781);
    for (int i = 0; i < 8; ++i) {
        vec2 w = quorumWish(uv + reach * uKeepTexel * dir);
        if ((i & 1) == 0) w += quorumWish(uv + 0.5 * reach * uKeepTexel * dir);
        wishes += w.x;
        carried += w.y;
        dir = kEighth * dir;
    }
    float n = wishes / 13.0 + 0.8 * carried / 12.0;
    // Each patch of the screen asks a little more than the quorum, by a fixed soft noise, and the
    // most demanding more than all its neighbours' wishes can give: those wait for the vote to
    // carry beside them. So even a change everywhere at once, a cut, arrives from the easy patches
    // outward as fronts instead of on one frame.
    float quorum = mix(0.2, 0.8, uKnob.x) + 0.6 * softNoise(toPlane(uv) * 3.0, 0x766f7465u);
    float carry = smoothstep(quorum, quorum + 0.3, n) * here.x;
    vec3 shown = mix(k.rgb, want, carry * mix(0.2, 1.0, uKnob.z));
    // The leak, the seep (the fifth knob): a share a second, so it is the same at any frame rate.
    float seep = 0.6 * uKeepDt * (uDetail <= 0.5 ? 2.0 * uDetail : exp2((uDetail - 0.5) * 6.0));
    shown += (want - k.rgb) * min(seep, 1.0);
    return vec4(shown, max(carry, k.a * 0.9));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec4 k = texture(uKeep, uv);
    // The kept picture read in linear light (keepLightAt), so a still picture comes back exactly
    // and no dark rim sits on the dark side of its edges (effects review repair 11).
    vec3 c = max(base + keepLightAt(uv, true) - texture(uBlur0, uv).rgb, vec3(0.0));
    c += 0.16 * clamp(k.a, 0.0, 1.0) * uKnob.w * vec3(0.9, 0.95, 1.0);
    return fadeIn(base, keepHeld(c), uAmount);
}

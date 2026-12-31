// Rumour (Colour): every pixel keeps repeating what a random neighbour said, and gets it slightly
// wrong. Colours spread by hearsay: a colour is picked up by its neighbours, passed on, and drifts
// in hue and brightness as it travels, so patches of the picture are slowly taken over by rumours of
// nearby colours that are no longer quite true. Nothing moves: only colours are copied. The kept
// picture holds the rumoured picture (keepStore's values, red to blue: the screen's curve, carried
// on past white). Each frame a pixel may (by the rate) copy one neighbour at the reach in a random
// direction, leaning upwind when the wind blows, nudged in hue and brightness by the drift; then the
// live picture pulls it back by the truth, and much harder where things move, the leak: the rumour
// can never wander far from the picture or stay after it has changed. Shown with the live picture's
// fine detail; the colour comes from the rumour. Knob A rate (0.02 to 0.5 of the pixels a frame),
// knob B reach (1 to 8 kept pixels), knob C drift (0 to 10 degrees of hue a copy through three
// quarters of its turn, then up to 40, and up to a fifth of the brightness), knob D truth (0.5% to
// 10% of the way back a frame), the fifth knob wind (none in the middle; above it the rumours blow
// to the right, below it to the left). Thauma's own (invented 25 Oct 2026): a voter model with
// mutation, each cell copying a random neighbour a little wrongly, run on colour.

vec3 rumourWant(vec2 uv) { return keepStore(texture(uBlur0, uv).rgb); }

vec4 keepStart(vec2 uv) { return vec4(rumourWant(uv), 0.0); }

vec4 keepStep(vec2 uv) {
    ivec2 cell = ivec2(uv / uKeepTexel);
    uint frame = uint(uFrame);
    vec3 r = texture(uKeep, uv).rgb;
    vec3 want = rumourWant(uv);
    // Knob 6 Loud Colours (effect upgrades train H, 13 Nov 2026): to the right the vivid colours
    // spread faster and the grey ones hardly at all (the rate scaled by colourfulness); to the left
    // the other way round, the quiet colours spread and the loud ones stay. Even in the middle.
    float rate = mix(0.02, 0.5, uKnob.x);
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float loud = clamp(length(linearToLab(keepLight(r)).yz) / 0.12, 0.0, 1.0);
        float lean = uKnob2.x > 0.5 ? mix(1.0, 0.1 + 1.8 * loud, (uKnob2.x - 0.5) * 2.0) : mix(1.0, 1.9 - 1.8 * loud, (0.5 - uKnob2.x) * 2.0);
        rate = min(rate * lean, 1.0);
    }
    if (cellRandom(cell, frame * 3u + 0x52756d6fu) < rate) {
        float a = kTurn * cellRandom(cell, frame * 3u + 0x75720a01u);
        // The wind (the fifth knob): the neighbour heard leans upwind, so rumours travel downwind
        // in streaks. In the middle every direction is as likely, as it always was.
        float wind = (uDetail - 0.5) * 2.0;
        vec2 dir = normalize(vec2(cos(a), sin(a)) - vec2(2.0 * wind, 0.0));
        vec2 from = uv + mix(1.0, 8.0, uKnob.y) * uPixelScale * dir * uKeepTexel;
        vec3 heard = texture(uKeep, from).rgb;
        float wrong = cellRandom(cell, frame * 3u + 0x68656172u) * 2.0 - 1.0;
        // Drift: 10 degrees of hue at three quarters of the knob, as before, then up to 40 at the
        // top (rumour-1); the brightness goes wrong by up to a fifth at the top.
        float drift = extendedReach(uKnob.z, 4.0);
        heard = keepStore(turnHue(keepLight(heard), wrong * drift * radians(10.0)));
        heard *= 1.0 + 0.2 * uKnob.z * (cellRandom(cell, frame * 3u + 0x7361790au) * 2.0 - 1.0);
        r = heard;
    }
    vec2 lt = historyLumNowThen(uv, 0.1);
    float moved = smoothstep(0.03, 0.1, abs(lt.x - lt.y));
    r = mix(r, want, min(1.0, mix(0.005, 0.1, uKnob.w) + 0.3 * moved));  // the leak: the truth
    return vec4(max(r, vec3(0.0)), 0.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 c = max(base + keepLightAt(uv, false) - texture(uBlur0, uv).rgb, vec3(0.0));
    return fadeIn(base, keepHeld(c), uAmount);
}

// Moult (Time): things that have stayed still for a while shed their outline: the edges of a still
// shape lift off as a pale, translucent shell that drifts away (up, by default, like a shed skin
// rising) and fades as it goes, while the shape stays where it is. Movement slows the moult.
// The kept picture holds the drifting shells (red to blue) and how long each pixel has been still
// (alpha, a share of the still time). When a pixel has been still for the still time it sheds: its
// outline (the edges of the blur's quarter-size picture, tinted pale) joins the shells, adding less
// where shells already lie so they never pile up to white, and its count starts again so the next
// shed comes a whole still time later (it was a third, so three sheds overlapped along every drift
// path and a still detailed picture went to white haze: moult-2). Fresh, each patch of the screen
// starts at its own point of the count, so sheds come patch by patch, never all at once. The
// shells drift by the fifth knob (hanging at the left, 0.04 screen heights a second in the middle,
// streaming at the right) and fade over their life, the leak: they always fade, and faster where
// shells lie thick around them (a detailed picture's outline is a whole field of shells, and the
// field would stand as haze where a lone outline's shell is a line: moult-2 again), so a lone
// shell keeps its full life and haze clears. Past the picture's border there is
// nothing to read, so no bar grows in from the edge (moult-1). Laid over the picture as light
// (screen blend), so they read as pale and never clip. Knob A still time (2 to 20 s), knob B
// density, knob C shell life (1 to 6 s), knob D direction (all the way round, from up). Thauma's
// own (invented 25 Oct 2026): edges of a still mask, carried away as a drifting layer that decays.

// How much this pixel moved in the last tenth of a second (0..1), both moments from the fast
// history (historyLumNowThen), so a still edge is still.
float moultMotion(vec2 uv) {
    vec2 lt = historyLumNowThen(uv, 0.1);
    return smoothstep(0.02, 0.1, abs(lt.x - lt.y) / (0.25 + 0.75 * max(lt.x, lt.y)));
}

// The picture's outline at the blur's quarter size, 0..1, measured across a quarter-size texel of a
// 1080-line picture whatever the size, so the outline is as strong at any size.
float moultEdge(vec2 uv) {
    vec2 e = vec2(1.0 / uAspect, 1.0) / 270.0;
    float dx = lum(texture(uBlur1, uv + vec2(e.x, 0.0)).rgb) - lum(texture(uBlur1, uv - vec2(e.x, 0.0)).rgb);
    float dy = lum(texture(uBlur1, uv + vec2(0.0, e.y)).rgb) - lum(texture(uBlur1, uv - vec2(0.0, e.y)).rgb);
    return smoothstep(0.2, 0.6, 4.0 * length(vec2(dx, dy)) / (0.1 + lum(texture(uBlur1, uv).rgb)));
}

vec4 keepStart(vec2 uv) {
    vec2 p = toPlane(uv) * 6.0;
    return vec4(0.0, 0.0, 0.0, 0.2 + 0.7 * softNoise(p, 0x4d6f756cu));
}

vec4 keepStep(vec2 uv) {
    float stillTime = mix(2.0, 20.0, uKnob.x);
    float life = mix(1.0, 6.0, uKnob.z);
    float a = uKnob.w * kTurn;
    // The drift speed (the fifth knob): hanging at the left, 0.04 screen heights a second in the
    // middle (as it always was), eight times that at the right.
    float pace = 0.04 * 2.0 * uDetail * exp2(max(uDetail - 0.5, 0.0) * 4.0);
    // The shells move by whole texels, as many as their drift has gone past since last frame on the
    // keep's clock, so they stay sharp instead of softening a little every frame.
    vec2 speed = pace * vec2(-sin(a) / uAspect, cos(a)) / uKeepTexel;  // texels a second
    ivec2 shift = clamp(ivec2(floor(uKeepClock * speed) - floor((uKeepClock - uKeepDt) * speed)), ivec2(-8), ivec2(8));  // the clock's wrap: a step at most
    ivec2 size = textureSize(uKeep, 0);
    ivec2 from = ivec2(uv * vec2(size)) - shift;
    // Past the border there is no shell to read (reading the border texel again and again grew a
    // solid bar in from the edge).
    bool inside = all(greaterThanEqual(from, ivec2(0))) && all(lessThan(from, size));
    // How thick the shells lie around this one (0..1), read at four points a fortieth of the
    // screen's height away whatever the size: a field of shells reads thick, a lone line (its
    // shell a few pixels wide, the four points past it) reads thin and keeps its whole life.
    vec2 o = vec2(1.0 / uAspect, 1.0) / 40.0;
    float thick = lum(max(texture(uKeep, uv + o).rgb + texture(uKeep, uv - o).rgb +
                          texture(uKeep, uv + vec2(o.x, -o.y)).rgb + texture(uKeep, uv - vec2(o.x, -o.y)).rgb, vec3(0.0))) * 0.25;
    float leak = exp(-uKeepDt / life * (1.0 + 6.0 * smoothstep(0.02, 0.12, thick)));
    vec3 shell = inside ? max(texelFetch(uKeep, from, 0).rgb, vec3(0.0)) * leak : vec3(0.0);
    // Movement holds the count back to a quarter of its pace instead of starting it again, so a
    // picture that never stops still moults, more slowly and in its steadier parts.
    float age = texture(uKeep, uv).a + uKeepDt / stillTime * (1.0 - 0.75 * moultMotion(uv));
    if (age >= 1.0) {
        vec3 c = texture(uBlur0, uv).rgb;
        vec3 pale = mix(min(c / max(maxChannel(c), 0.05), vec3(1.0)), vec3(1.0), 0.6);
        // A shed adds less where shells already lie, so a detailed still picture keeps showing
        // through instead of going to white haze (moult-2).
        shell = min(shell + 0.7 * moultEdge(uv) * pale * (1.0 - shell), vec3(1.0));
        age = 0.0;
    }
    return vec4(shell, clamp(age, 0.0, 1.0));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec3 s = clamp(smoothRead(uKeep, uv), 0.0, 1.0) * uKnob.y;
    // Knob 6 Shell Colour (effect upgrades train H, 13 Nov 2026): the shed shells' tint, pale as
    // they are in the middle, cold blue at the left, warm gold at the right.
    if (uKnob2.x < 0.5 - 1e-4) s *= mix(vec3(1.0), vec3(0.55, 0.75, 1.3), (0.5 - uKnob2.x) * 2.0);
    else if (uKnob2.x > 0.5 + 1e-4) s *= mix(vec3(1.0), vec3(1.3, 0.95, 0.45), (uKnob2.x - 0.5) * 2.0);
    vec3 c = base + s * (1.0 - min(base, vec3(1.0)));
    return fadeIn(base, c, uAmount);
}

// Loom (woven time): the live picture is cut into upright threads (the warp) and the picture from a
// moment ago into crossing threads (the weft), woven over one, under one, so each crossing shows
// one time or the other. The threads are rounded, with dark gaps between them, a shadow where one
// dips under the other and a sheen along their tops, so it reads as cloth with two times woven in,
// never as flat stripes. A warp thread shows the live picture down its own centre line; a weft
// thread the past picture along its own. Knob A pitch (6 to 60 threads across), knob B lag (how
// long ago the weft is, 0.1 to 3 seconds), knob C slack (the weft wanders gently up and down, fixed
// in place, so nothing shimmers; at 0 a straight grid), knob D sheen, the fifth control the weave's angle. The amount fades it in.
// Thauma's own maths (plain weave drawn as two sets of strips with shading at the crossings).
// Flagship lift, round two (13 Nov 2026). Knob 6 weave (a choice, rests on plain): plain is over one,
// under one; twill lets each warp thread float over two wefts and step a thread each row, so
// diagonal lines run through the cloth; satin lets the weft float over four of five, so the past
// nearly covers the live picture, stitched down by single live points; basket weaves threads in
// pairs. Knob 7 shuttle (rests at 0): the weft's age runs across the cloth and the shuttle crosses
// once a bar on the bar clock, so where it has just passed the weft is new and ahead of it the
// weft is as old as the lag knob says, a wipe of time crossing the cloth with the music. Knob 8
// dye (rests at 0): the weft is dyed a colour from round the wheel (red first), keeping its light,
// so the two times are told apart at a glance. Knob 9 tension (rests at the middle): the threads
// pulled thin with wide dark gaps between them to the left, packed so tight the gaps close to the
// right.
const vec3 kLoomGap = vec3(0.008);  // the dark between the threads (about 8% on screen)

// Across a thread, 0..1 from one edge to the other: how round it is there (1 on its top).
float loomRound(float t) {
    float x = 2.0 * t - 1.0;
    return sqrt(max(1.0 - x * x, 0.0));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // The fifth control turns the whole weave, upright at its middle, up to an eighth of a turn
    // either way (12 Nov 2026; it doubled the sheen before). The weave is worked out on the turned
    // cloth and each thread's colour read back on the picture.
    float angle = (uDetail - 0.5) * 1.5707963;
    vec2 p = turn(toPlane(uv), angle);
    float across = 6.0 * pow(10.0, uKnob.x);  // threads across the width
    float pitch = uAspect / across;           // in screen heights
    float lag = mix(0.1, 3.0, uKnob.y);
    // Shuttle: the weft's age ramps across the cloth behind the shuttle, which crosses once a bar.
    if (uKnob2.y > 0.0) {
        float across01 = p.x / uAspect + 0.5;
        float behind = fract(uBarCount + uBarPhase - across01);  // 0 just behind the shuttle, 1 just ahead
        lag *= mix(1.0, behind, uKnob2.y);
    }
    float i = floor(p.x / pitch);
    // The weft's rows wander by the slack, fixed in time: a smooth wave of place, gentle enough
    // that every row stays whole and close to one height (loom-1, 12 Nov 2026: the wander used to
    // take its phase from the row before the wander, so it jumped at every row line).
    float wander = uKnob.z * 0.3 * pitch * sin(p.x / (4.0 * pitch) + 0.55 * p.y / pitch);
    float yy = p.y - wander;
    float j = floor(yy / pitch);
    float u = p.x / pitch - i, v = yy / pitch - j;
    bool warpOver;
    if (uChoice2.x == 1) warpOver = mod(i - j, 3.0) < 1.5;                        // twill: over two, under one, stepping a thread each row
    else if (uChoice2.x == 2) warpOver = mod(i + 2.0 * j, 5.0) < 0.5;              // satin: the weft floats over four of five
    else if (uChoice2.x == 3) warpOver = mod(floor(i * 0.5) + floor(j * 0.5), 2.0) < 0.5;  // basket: threads in pairs
    else warpOver = mod(i + j, 2.0) < 0.5;                                          // plain, as it always was
    // Each thread's colour along its own centre line.
    vec3 warp = texture(uPicture, clamp(toUV(turn(vec2((i + 0.5) * pitch, p.y), -angle)), 0.0, 1.0)).rgb;
    vec3 weft = pastAny(clamp(toUV(turn(vec2(p.x, (j + 0.5) * pitch + wander), -angle)), 0.0, 1.0), lag);
    if (uKnob2.z > 0.0) {
        // Dye: the weft dyed a colour from round the wheel, keeping its light.
        float hue = clamp((uKnob2.z - 0.1) / 0.9, 0.0, 1.0);
        vec3 wheel = 0.5 + 0.5 * cos(kTurn * (hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
        weft = mix(weft, wheel * mix(0.25, 1.1, clamp(lum(weft), 0.0, 1.0)), min(uKnob2.z * 10.0, 1.0));
    }
    float rw = loomRound(u), rf = loomRound(v);
    // The top thread is full width; the one passing under shows narrower, in its gaps.
    float tu = warpOver ? u : v, bu = warpOver ? v : u;
    // Tension: the threads' width, thin at the left (0.7 of today's), today's at the middle, packed
    // past the gaps at the right.
    float tension = uKnob2.w < 0.5 ? mix(0.7, 1.0, 2.0 * uKnob2.w) : mix(1.0, 1.12, 2.0 * uKnob2.w - 1.0);
    float topBody = 1.0 - smoothstep(0.40 * tension, 0.48 * tension, abs(tu - 0.5));
    float underBody = 1.0 - smoothstep(0.34 * tension, 0.42 * tension, abs(bu - 0.5));
    vec3 top = warpOver ? warp * (0.6 + 0.4 * rw) : weft * (0.6 + 0.4 * rf);
    vec3 under = warpOver ? weft * (0.6 + 0.4 * rf) : warp * (0.6 + 0.4 * rw);
    float topRound = warpOver ? rw : rf, underRound = warpOver ? rf : rw;
    // The top thread's shadow on the one beneath, darkest at its edge.
    under *= 0.5 + 0.5 * smoothstep(0.42, 0.62, abs(tu - 0.5));
    float sheen = uKnob.w * 0.2;  // what the fifth control gave at its middle
    top = addLight(top, vec3(sheen * pow(topRound, 4.0) * (0.3 + lum(top))));
    under = addLight(under, vec3(0.5 * sheen * pow(underRound, 4.0) * (0.3 + lum(under))));
    vec3 cloth = mix(kLoomGap, under, underBody);
    cloth = mix(cloth, top, topBody);
    return fadeIn(base, cloth, uAmount);
}

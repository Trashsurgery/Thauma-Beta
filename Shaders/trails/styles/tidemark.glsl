// Tidemark, loop style 18 (src/styles/tidemark.inc): the trails drawn as lines, one for each
// moment. The memory fades and joins as Wake's, so its lightness falls by a set share each
// second and the log of it counts time: for a white shape, lines a second (knob A: 2 to 10) lines
// mark where it was a line's time ago, two lines' time ago and so on, nested outlines that close in
// as the trails fade. Each line is the colour of the trail it marks at an even lightness, its
// width set by line width (knob B: about 1 to 6 pixels by 60% of its travel), measured in the
// screen's own pixels so it stays crisp. Lines are drawn only where at least four would fit in a
// quarter of the screen's height: a flat trail fading evenly would otherwise cross a line all at
// once and blink. Lines begin a twentieth of a second behind the shape and end after about three
// seconds. A dim shape starts "older", so it shows fewer lines.
// The four further knobs rest at 0, where Tidemark is just that (13 Nov 2026, Athron: "tame and
// boring ... ways to get intensely weird"):
// - terraces (C) fills the bands between the lines, each band its own hue (a golden turn of the
//   OkLab wheel on from the last, at an even lightness);
// - flow (D): over its first fifth the lines close in as above; then they freeze into a still
//   map of when each place was crossed (OkLab lightness goes as the cube root of light, so the
//   trail's age above runs at a third of the clock); then the map ripples outward at 0.8, 1.6 or
//   2.4 bands a second (steps, never a slide: a clock term scaled by a knob would sweep thousands
//   of bands past while the knob turns; all under the flash limit);
// - warp (E) bends the live picture along the bands like heat haze (up to twelve pixels across
//   them, the way the bands rise);
// - relief (F) shades the bands as if lit from the upper left, so the map stands up as terraced
//   hills and the lines as ridges.
// Three more knobs (slots 7 to 9, 15 Nov 2026, Athron's pick on the carrier rework) rest at 0,
// where Tidemark is exactly the six-knob picture above:
// - time colour (G) inks each line by its age, newest red through yellow, green and blue to
//   violet three lines back, at an even OkLab lightness: a rainbow of time. A line keeps its colour
//   as it closes in, so nothing blinks;
// - hand drawn (H) lets the lines wander a few pixels and swell and thin, like pen on paper. Smooth
//   sums of slow waves (under a cycle a second), never a jitter;
// - beat lines (I) pins each line to the moment of a beat (a bar, two beats or one beat between
//   lines, by thirds of the knob), so a new line is left where things were on every beat and stays
//   there as the trail fades. Kept at ten lines an age unit or fewer (the old top) by halving the
//   beats a line at fast tempos. Note: `age` above runs at a third of the clock (OkLab), so a
//   age unit is three real seconds.
// Written for Thauma.
void styleTidemark(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    vec3 kept = mask * survivor(0, m, n);  // fades as Wake's (0), so a later number change needs no edit here
    memory = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);

    float colour = uStyleKnob.z, haze = uStyleKnobEF.x, relief = uStyleKnobEF.y;
    float timeColour = uStyleKnobGHI.x, pen = uStyleKnobGHI.y, onBeat = uStyleKnobGHI.z;
    float lines = mix(2.0, 10.0, uStyleKnob.x);
    float light = linearToLab(max(kept, vec3(0.0))).x;
    float perPass = log(clamp(uKeep, 1e-6, 0.9999));  // the log of the share kept this pass
    // Seconds since a white shape passed: its lightness's log against the log kept a second.
    float age = log(max(light, 1e-4)) / (perPass / max(uFrames, 1e-3) * 60.0);
    // The bands: closing in, frozen, then rippling outward at one of three speeds (flow).
    float frozen = step(0.2, uStyleKnob.w), speed = 0.8 * floor(clamp((uStyleKnob.w - 0.2) / 0.8, 0.0, 1.0) * 3.0 + 0.5);
    float pinned = frozen * lines * uTime / 3.0;
    if (onBeat > 0.0) {
        // Beat lines: one line a bar, two beats or a beat (thirds of the knob); age runs at a
        // third of the clock, so a beat is 3 * beats-a-second lines an age unit. Halved while
        // that is over ten, so the beats a line stay a power of two and 64 beats hold whole lines.
        float perBeat = exp2(floor(min(onBeat, 0.999) * 3.0) - 2.0);
        float rate = 3.0 * max(uBeat.x, 0.25) * perBeat;
        float halve = clamp(ceil(log2(rate / 10.0)), 0.0, 4.0);
        perBeat *= exp2(-halve);
        lines = rate * exp2(-halve);
        pinned = fract(uBeat.y * perBeat);  // each line stays on the moment of its beat
    }
    float u = lines * age;
    float across = fwidth(u);
    float v = u - pinned + speed * uTime;
    float halfWidth = mix(0.5, 3.0, uStyleKnob.y);
    if (pen > 0.0) {
        // Hand drawn: the line wanders up to about seven pixels and swells and thins, slowly.
        vec2 p = vUV * vec2(uAspect, 1.0) * 27.0;  // about one wave every 40 rows
        float t = 0.6 * uTime;
        float wander = sin(dot(p, vec2(0.91, 0.42)) + t) + 0.6 * sin(dot(p, vec2(-0.62, 1.94)) - 0.8 * t)
                     + 0.3 * sin(dot(p, vec2(4.03, -2.79)) + 1.3 * t);
        v += pen * 3.6 * across * wander;
        halfWidth *= 1.0 + 0.6 * pen * sin(dot(p, vec2(1.15, 1.84)) + 0.4 * t);
    }
    float f = fract(v);
    float dist = min(f, 1.0 - f) / max(across, 1e-5);  // pixels to the nearest line
    float line = 1.0 - smoothstep(halfWidth - 0.75, halfWidth + 0.75, dist);
    float quarter = 0.25 * float(textureSize(uMemory, 0).y);
    float dense = smoothstep(3.0, 5.0, quarter * length(vec2(dFdx(u), dFdy(u))));
    float alive = smoothstep(0.03, 0.08, age) * (1.0 - smoothstep(2.0, 3.0, age));
    float lift = pow(0.85 / max(light, 0.05), 3.0);  // OkLab lightness goes as the cube root of light
    vec3 ink = min(kept * lift, vec3(uLimit));
    if (timeColour > 0.0) {
        // Counted in lines, not seconds (a quick fade shows only the first few): red at the
        // newest line through yellow, green and blue to violet three lines back. Smooth in u, so a
        // line pinned to a beat changes colour slowly as it ages, never in a step.
        float hue = mix(0.5, 5.3, clamp(u / 3.0, 0.0, 1.0));  // OkLab red to violet
        ink = mix(ink, min(max(labToLinear(vec3(0.75, 0.13 * cos(hue), 0.13 * sin(hue))), vec3(0.0)), vec3(uLimit)), timeColour);
    }
    vec3 trails = line * dense * alive * ink;
    if (colour > 0.0) {
        float hue = floor(v) * 2.39996;
        vec3 band = max(labToLinear(vec3(0.72, 0.12 * cos(hue), 0.12 * sin(hue))), vec3(0.0));
        float present = smoothstep(0.02, 0.1, light) * alive;
        vec3 terraces = present * (1.0 - 0.85 * line) * min(band, vec3(uLimit));
        trails = mix(trails, terraces, colour);
    }
    if (relief > 0.0) {
        vec2 rise = vec2(dFdx(v), dFdy(v));
        float lit = dot(rise / max(length(rise), 1e-5), normalize(vec2(-1.0, 1.0))) * (0.5 + 0.5 * cos(kTurn * f));
        trails *= max(1.0 + relief * 0.9 * lit, 0.0);
    }
    vec3 picture = n;
    if (haze > 0.0) {
        vec2 rise = vec2(dFdx(v), dFdy(v));
        vec2 way = rise / max(length(rise), 1e-5);
        float push = haze * alive * (12.0 / 1080.0) * sin(kTurn * f);
        picture = newPicture(vUV + way * push / vec2(uAspect, 1.0), uSpinIn);
    }
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], trails, picture);
}

// Bough, loop style 13 (src/styles/bough.inc): the trails grow into a branching tree of smaller,
// turned copies of themselves. Each pass copies of the memory, shrunk by the branch size (knob B)
// and turned either way by the branch angle (knob A) about a fork a quarter of a screen above the
// loop's centre, are laid over it inside a round crown, so each copy branches again: a tower, a
// tree or an umbrella of trails. The four further knobs rest at 0, where Bough is just that tree
// (13 Nov 2026, Athron: "tame and boring ... ways to get intensely weird"):
// - coral (C) feeds the trails back through the square-and-add map of the plane (each point read
//   from where squaring it and adding an offset lands), so every shape sprouts two copies, then
//   four, then eight, and the tree gives way to coral, rows of curling spirals, then dust that never
//   joins up, as the knob walks the offset along a path chosen by eye;
// - mutate (D) makes the angle, size and offset wander slowly on the loop's own clock, so the
//   growth breathes and writhes, and turns each new generation further round the colour wheel
//   (OkLab, at its own lightness), so the depth shows as rainbow bands;
// - stretch (E) moves the fork up to 0.4 of a screen above the centre, so the copies part into
//   separate pictures strung out along the branches (with fold, a ring of them);
// - fold (F) turns the plane into six copies of the wedge above the loop's centre before anything
//   branches, so tree and coral grow into six-armed snowflakes and mandalas.
// Three more (15 Nov 2026, carrier rework, slots 7 to 9), resting at 0 where Bough is as before:
// - sway (G) leans both branches the same way, rocking between upright and up to 35 degrees on a
//   slow gust of the loop's clock; each generation leans on its parent's lean, so the tips swing
//   furthest. A link from the kick to it makes each kick a gust;
// - tip colour (H) tints each branch generation a little further (0.4 of the way a generation at
//   the top) towards one colour, keeping its OkLab lightness, so the trunk keeps the picture's colours
//   and the tips turn; tip hue (I) picks the colour along most of the OkLab wheel (0 a blossom pink,
//   through gold, green and blue, to violet at 1), and on its own tints at half strength (reached at
//   a tenth of the knob), so it never does nothing; tip colour above that sets the strength.
// The grown copies keep the brighter of themselves and the memory, so nothing piles into white.
// Written for Thauma.
vec2 boughSquare(vec2 z) { return vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y); }

vec3 boughHueTurn(vec3 c, float by) {
    vec3 lab = linearToLab(max(c, vec3(0.0)));
    float s = sin(by), k = cos(by);
    lab.yz = vec2(k * lab.y - s * lab.z, s * lab.y + k * lab.z);
    return max(labToLinear(lab), vec3(0.0));
}

void styleBough(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float coral = uStyleKnob.z, mutate = uStyleKnob.w, stretch = uStyleKnobEF.x, fold = uStyleKnobEF.y;
    float sway = uStyleKnobGHI.x, tip = uStyleKnobGHI.y;
    float angle = radians(150.0) * uStyleKnob.x + 0.35 * mutate * sin(uTime * 0.41);
    // The gust: two slow waves (whole turns per 1024 s, so the clock's wrap is seamless), 0 (upright)
    // to 1 (full lean), not still at the clock's start.
    float lean = sway > 0.0 ? sway * radians(35.0) * (0.5 + 0.3 * sin(kTurn * uTime * (86.0 / 1024.0) + 1.0) + 0.2 * sin(kTurn * uTime * (214.0 / 1024.0) + 2.0)) : 0.0;
    float size = mix(0.42, 0.72, uStyleKnob.y) * (1.0 + 0.12 * mutate * sin(uTime * 0.29 + 1.0));
    vec2 fork = vec2(0.0, 0.25 + 0.15 * stretch);
    vec2 q = toPlane(vUV) - uCentre;
    if (fold > 0.0) {  // six turned copies of the wedge above the fork, slid in as fold turns up
        const float wedge = kTurn / 6.0;
        float a = mod(atan(q.y, q.x) + 0.5 * wedge, wedge) - 0.5 * wedge;
        q = mix(q, length(q) * vec2(sin(a), cos(a)), fold);
    }
    vec3 branches = vec3(0.0);
    for (int i = 0; i < 2; ++i) {
        vec2 from = turn(q - fork, (i == 0 ? -angle : angle) + lean) / size;
        float crown = 1.0 - smoothstep(0.3, 0.45, length(from));
        branches = max(branches, crown * fetch(uMemory, toUV(from + uCentre)).rgb);
    }
    if (coral > 0.0) {
        // The offset's path: a branching tree, a knotted bloom, rows of spirals, dust.
        const vec2 path[4] = vec2[4](vec2(0.0, 1.0), vec2(-0.123, 0.745), vec2(-0.75, 0.11), vec2(0.30, 0.50));
        float t = coral * 3.0;
        int i = int(min(floor(t), 2.0));
        vec2 offset = mix(path[i], path[i + 1], smoothstep(0.0, 1.0, t - float(i)));
        offset += (0.01 + 0.1 * mutate) * vec2(sin(uTime * 0.31) + 0.5 * sin(uTime * 0.83), cos(uTime * 0.23) + 0.5 * cos(uTime * 0.67));
        const float scale = 3.0;  // a screen height spans three units of the plane
        vec2 from = (boughSquare(q * scale) + offset) / scale + uCentre;
        vec3 grown = fetch(uMemory, toUV(from)).rgb;  // black once it lands outside the frame
        branches = max(branches * (1.0 - coral), smoothstep(0.0, 0.3, coral) * grown);
    }
    branches = boughHueTurn(branches, 0.07 * mutate * max(uFrames, 0.0));
    tip = max(tip, 0.5 * min(10.0 * uStyleKnobGHI.z, 1.0));  // tip hue alone tints at half strength; tip colour sets it
    if (tip > 0.0) {  // towards the tip hue at the colour's own strength, greys at a fifth of their lightness
        vec3 lab = linearToLab(max(branches, vec3(0.0)));
        float hue = 0.8 * kTurn * uStyleKnobGHI.z;  // pink, through gold, green and blue, to violet
        vec2 toward = max(length(lab.yz), 0.2 * lab.x) * vec2(cos(hue), sin(hue));
        lab.yz = mix(lab.yz, toward, 0.4 * tip);
        branches = max(labToLinear(lab), vec3(0.0));
    }
    vec3 kept = mask * uLevel * max(uKeep * (1.0 - 0.8 * coral) * m, 0.92 * pow(max(uKeep, 0.0), 0.25) * branches);
    memory = vec3(0.0);
    shown = vec3(0.0);
    for (int b = 0; b < uBlendCount; ++b) {
        memory += uBlendW[b] * loopBlend(uBlend[b], kept, n);
        shown += uBlendW[b] * shownBlend(uBlend[b], kept, n);
    }
}

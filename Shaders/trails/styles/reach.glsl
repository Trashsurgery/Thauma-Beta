// Reach, loop style 14 (src/styles/reach.inc): the memory is the area everywhere the picture has
// reached lately. Each pass it shrinks by the pull back (knob A: about 0.3 to 4 pixels of a 1080
// line per 1/60 s), taking the darkest of itself and its four neighbours that far away (whole
// colours, never channel by channel), fades five times slower than Wake would, and keeps the
// brighter of that and the new picture, so it never piles up and grows only as fast as the
// shapes move. What is shown is its outline, two pixels wide, in the memory's own colour lifted to
// an even lightness, with a wash of the area inside (wash, knob B, up to 30%). A tide line round
// everywhere the shapes went, closing back in to hug them. The four further knobs rest at 0, where
// Reach is just that (13 Nov 2026, Athron: "tame and boring ... ways to get intensely weird"):
// - rings (C) draws more tide lines inside the reach, one at each of six steps of its fading
//   lightness, so the swept area reads as nested contours of where the shapes were and when;
// - halo (D) widens the line up to four times and colours it, and the wash inside, by the way
//   each part faces and its step of lightness: a rainbow halo round the shapes, at their own
//   lightness;
// - melt (E) lets the reach run downward like hot wax, each thin column of the screen at its own
//   pace, so the swept area drips;
// - flood (F) turns the pull back round: the reach floods outward from the shapes instead of
//   closing in, until the fade takes it.
// Three more in the slots 7 to 9 (15 Nov 2026, carrier rework), also resting at 0:
// - dash (G) breaks the line, and the rings, into dashes, then slightly brighter dots, laid along
//   whichever of across or up the line runs most; the line grows bolder with it (read up to 3
//   pixels further out, the same four reads), so the dots stay plain to see;
// - crawl (H) sets the dashes marching round the line and ripples running in through the reach
//   toward the shapes (faint rings of their own while rings is down). Its pace goes in four steps,
//   about a tenth to four tenths of a dash or ring a second (once a second with Yin-Yang at its
//   fastest), so turning the knob only ever hops the pattern once, never races it;
// - two-tone (I) fills the reach with the line's opposite colour at its own lightness (a cool hue
//   where the trails have none), up to 40% and never past the limit, so each shape reads as two
//   colours.
// Written for Thauma.
float reachLight(vec3 c) { return linearToLab(max(c, vec3(0.0))).x; }
// The memory at a point, the picture's edge row repeated beyond it, so the frame's own border is never
// read as the edge of the reach.
vec3 reachAt(vec2 uv) { return texture(uMemory, clamp(uv, vec2(0.0), vec2(1.0))).rgb; }

void styleReach(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    const vec2 dirs[4] = vec2[4](vec2(1.0, 0.0), vec2(-1.0, 0.0), vec2(0.0, 1.0), vec2(0.0, -1.0));
    vec2 toUVScale = 1.0 / vec2(uAspect, 1.0);
    // The shrink this pass, screen heights (a 1080 line's pixel is 1/1080).
    float shrink = min(mix(0.3, 4.0, uStyleKnob.x * uStyleKnob.x) * max(uFrames, 0.0), 12.0) / 1080.0;
    float rings = uStyleKnob.z, halo = uStyleKnob.w, melt = uStyleKnobEF.x, flood = uStyleKnobEF.y;
    float dash = uStyleKnobGHI.x, crawl = uStyleKnobGHI.y, twoTone = uStyleKnobGHI.z;
    // Crawl's pace: four steps of 102 passings every 1024 s of the clock (a whole number, so its wrap
    // never shows), the top about 0.4 a second, so even with Yin-Yang at its fastest (the clock at 2.5
    // times) a spot sees a dash or a ring pass at most about once a second.
    float travel = fract(ceil(4.0 * crawl) * (102.0 / 1024.0) * uTime);
    vec2 at = vUV;
    if (melt > 0.0) {  // read from above, each column of six pixels at its own pace
        float column = floor(vUV.x * float(textureSize(uMemory, 0).x) / 6.0);
        float pace = 0.4 + 1.2 * fract(sin(column * 12.9898) * 43758.5453);
        at.y += min(melt * pace * 5.0 * max(uFrames, 0.0), 12.0) / 1080.0;
    }
    vec3 from = melt > 0.0 ? reachAt(at) : m;
    vec3 shrunk = from, grown = from;
    float darkest = reachLight(from), brightest = darkest;
    for (int i = 0; i < 4; ++i) {
        vec3 c = reachAt(at + dirs[i] * shrink * toUVScale);
        float l = reachLight(c);
        if (l < darkest) { darkest = l; shrunk = c; }
        if (l > brightest) { brightest = l; grown = c; }
    }
    if (flood > 0.0) shrunk = mix(shrunk, grown, flood);
    vec3 kept = mask * uLevel * shrunk * pow(max(uKeep, 1e-6), 0.2);
    memory = max(kept, n);  // the brighter wins: the reach grows with the shapes, never by adding

    // The outline of the reach as it was carried here: its lightness against the darkest of its
    // neighbours 1.5 pixels away.
    float here = reachLight(m), lowest = here;
    for (int i = 0; i < 4; ++i)
        lowest = min(lowest, reachLight(reachAt(vUV + dirs[i] * ((1.5 + 4.5 * halo + 3.0 * dash) / 1080.0) * toUVScale)));  // dash: bolder
    float line = mask * smoothstep(0.03, 0.15, here - lowest);
    float lift = pow(0.8 / max(here, 0.08), 3.0);  // OkLab lightness goes as the cube root of light
    vec2 rise = vec2(dFdx(here), dFdy(here));  // across the line, toward the shapes
    float ringing = max(rings, 0.6 * smoothstep(0.0, 0.25, crawl));
    if (ringing > 0.0) {  // six more lines at steps of the fading lightness, crawling in toward the shapes
        float level = 6.0 * here - travel;
        float f = fract(level);
        float apart = min(f, 1.0 - f) / max(fwidth(level), 1e-5);  // pixels to the nearest step
        line = max(line, ringing * mask * smoothstep(0.03, 0.08, here) * (1.0 - smoothstep(0.5, 1.5, apart)));
    }
    if (dash > 0.0) {  // dashes along the line, a period of 28 down to 8 pixels of a 1080 line
        vec2 along = vec2(-rise.y, rise.x);
        bool runsAcross = abs(along.x) >= abs(along.y);
        float s = (runsAcross ? vUV.x * uAspect : vUV.y) * 1080.0;
        float period = mix(28.0, 8.0, dash);
        float f = fract(s / period - sign(runsAcross ? along.x : along.y) * travel);
        float gap = mix(0.25, 0.4, dash) * period;  // half the gap: the dashes thin to dots as it turns up
        float on = smoothstep(gap - 0.75, gap + 0.75, abs(f - 0.5) * period);
        line *= mix(1.0, on * (1.0 + 0.6 * dash), min(1.0, 2.0 * dash));  // what is left glows a little brighter
    }
    vec3 trails = min(line * m * lift, vec3(uLimit)) + 0.3 * uStyleKnob.y * kept;
    if (twoTone > 0.0) {  // the reach filled with the line's opposite colour, at its own lightness
        vec3 lab = linearToLab(max(kept, vec3(0.0)));
        vec2 ab = -lab.yz + vec2(-0.08, -0.04) * (1.0 - smoothstep(0.0, 0.08, length(lab.yz)));
        float most = 0.22 * clamp(min(3.0 * lab.x, 2.5 * (1.0 - lab.x)), 0.0, 1.0);
        ab *= min(1.0, most / max(length(ab), 1e-5));
        vec3 tone = 0.4 * twoTone * max(labToLinear(vec3(lab.x, ab)), vec3(0.0));
        trails = max(trails, min(trails + tone, vec3(uLimit)));  // never past the limit, never below today
    }
    if (halo > 0.0) {  // the way the line faces, and its step of lightness, set its hue; lightness stays
        float hue = atan(rise.y, rise.x) + kTurn * floor(6.0 * here) * 0.381966;
        vec3 lab = linearToLab(max(trails, vec3(0.0)));
        float most = 0.22 * clamp(min(3.0 * lab.x, 2.5 * (1.0 - lab.x)), 0.0, 1.0);
        lab.yz = mix(lab.yz, most * vec2(cos(hue), sin(hue)), halo);
        trails = min(max(labToLinear(lab), vec3(0.0)), vec3(uLimit));
    }
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], trails, n);
}

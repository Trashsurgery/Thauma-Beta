// Dotscreen (halftone): the picture as printed dots on a turned grid. A dot's size carries the
// lightness, its colour the hue. Knob A the grid's angle (0 to 90 degrees), knob B lines per
// screen height (30 to 220), knob C print (from those dots on black to a four-ink print on white
// paper: cyan, magenta, yellow and black dots on their own grids, turned 15, 75, 0 and 45 degrees
// from the angle, overlapping into the rosette of a printed page; between, the two are mixed).
// The four inks are Thauma's own maths from print practice (study note dotscreen-print-mode.md):
// black is what the three colour inks share, each dot's area is its ink.

// How much of a pixel a dot of this radius covers at this distance from its centre. The edge is
// softened over a pixel and a half; a dot smaller than that covers only its true share, so no ink
// prints nothing (no specks on near-black, no grey on white paper).
float dotCover(float radius, float dist) {
    float aa = 0.75 / (1080.0 * uPixelScale);
    float small = min(1.0, radius / aa);
    return (1.0 - smoothstep(radius - aa, radius + aa, dist)) * small * small;
}

// Dot Shape (knob 6, effect upgrades train D, 13 Nov 2026): a line screen at the left, round dots
// in the middle (the old cover, to the bit) and diamonds at the right. A line's half width and a
// diamond's half diagonal are sized so each covers the same share of the cell as the round dot.
float dotShapeCover(float radius, vec2 local, float cell) {
    if (uChoice2.x == 1) return dotCover(radius, length(local));
    if (uChoice2.x == 0) return dotCover(min(kHalfTurn * radius * radius / (2.0 * cell), 0.5 * cell), abs(local.y));
    return dotCover(radius, (abs(local.x) + abs(local.y)) * 0.7979);
}

// A screen's cell, never under about 4 real pixels: smaller cells cannot form a dot.
float dotCell() { return max(1.0 / mix(30.0, 220.0, uKnob.y), 4.0 / (1080.0 * uPixelScale)); }

// One ink's dot on its own grid, turned `angle` from upright: how much of the pixel it covers,
// 0..1. `which` picks the ink from the colour under the dot's centre: 0 cyan, 1 magenta,
// 2 yellow, 3 black.
float printDot(vec2 uv, float angle, float cell, int which) {
    vec2 r = turn(toPlane(uv), -angle);
    vec2 centre = (floor(r / cell) + 0.5) * cell;
    vec3 c = vec3(0.0);
    for (int j = 0; j < 2; ++j)
        for (int i = 0; i < 2; ++i) c += texture(uPicture, toUV(turn(centre + (vec2(i, j) - 0.5) * 0.5 * cell, angle))).rgb;
    vec3 inks = 1.0 - toScreen(0.25 * c);
    float black = min(inks.r, min(inks.g, inks.b));
    float ink = which == 3 ? black : (inks[which] - black) / max(1.0 - black, 1e-4);
    // Dot Coverage sizes the print's dots as it does the dots on black.
    float radius = min(cell * sqrt(ink / kHalfTurn) * 1.15 * exp2((uDetail - 0.5) * 2.0), 0.72 * cell);
    return dotShapeCover(radius, r - centre, cell);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float angle = uKnob.x * 0.5 * kHalfTurn;
    // Spin (knob 7, knobs set A, 15 Nov 2026): the grid turns, one way left of the middle and the
    // other right of it, up to an eighth of a turn a second at the ends (Engine::stepClocksPass
    // keeps the turn in uPhase, in whole turns, and glides it home to a rest when the knob comes back
    // to the middle). Turning the knob off the middle also sets the grid a little round, up to a
    // sixteenth of a turn at the ends, so the knob shows even with the clock at rest. As before in the middle.
    angle += kTurn * uPhase + (uKnob2.y - 0.5) * 0.25 * kHalfTurn;
    float cell = dotCell();
    vec3 dots = vec3(0.0);
    if (uKnob.z < 1.0) {
        vec2 r = turn(toPlane(uv), -angle);
        vec2 centre = (floor(r / cell) + 0.5) * cell;
        vec2 local = r - centre;
        vec3 c = vec3(0.0);
        for (int j = 0; j < 2; ++j)
            for (int i = 0; i < 2; ++i) c += texture(uPicture, toUV(turn(centre + (vec2(i, j) - 0.5) * 0.5 * cell, angle))).rgb;
        c *= 0.25;
        // A small black point, so a near-black that is not quite zero draws no dots.
        float light = max(0.0, (toScreen(vec3(lum(c))).x - 0.02) / 0.98);
        float radius = min(cell * sqrt(light / kHalfTurn) * 1.15 * exp2((uDetail - 0.5) * 2.0), 0.72 * cell);
        float cover = dotShapeCover(radius, local, cell);
        vec3 ink = min(c / max(maxChannel(c), 1e-4), vec3(1.0));
        dots = ink * cover;
    }
    if (uKnob.z > 0.0) {
        // White paper; each ink takes away the light it absorbs where its dot lies.
        const float degree = kHalfTurn / 180.0;
        float cyan = printDot(uv, angle + 15.0 * degree, cell, 0);
        float magenta = printDot(uv, angle + 75.0 * degree, cell, 1);
        float yellow = printDot(uv, angle, cell, 2);
        float black = printDot(uv, angle + 45.0 * degree, cell, 3);
        vec3 paper = vec3(1.0 - cyan, 1.0 - magenta, 1.0 - yellow) * (1.0 - black);
        dots = uKnob.z >= 1.0 ? fromScreen(paper) : labToLinear(mix(linearToLab(dots), linearToLab(fromScreen(paper)), uKnob.z));
    }
    return fadeIn(base, dots, uAmount);
}

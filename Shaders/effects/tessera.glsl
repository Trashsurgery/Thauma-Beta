// Tessera (breathing grid): the picture is cut into cells that swell and shrink in a slow wave
// from the middle, with seams where they shrink. Knob A cell size, knob B speed (the speed moves
// uPhase, in cycles). Knobs 6 to 8 (effect upgrades, 12 Nov 2026; docs/design/effects-upgrades.md),
// each nothing at its middle, where the picture is exactly the one the effect drew before it had
// them: tiling (hex, square, brick), cell twist (each cell turned by its lightness, dark cells one
// way and light cells the other), grout (the seams: grey mortar to the left, black at the middle as
// always, the picture's own colour to the right).
vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float cell = mix(0.04, 0.4, uKnob.x * uKnob.x);
    vec2 centre;
    if (uChoice2.x == 0) {
        // Hexagons a cell across (flat sides left and right): their centres are two rectangular
        // lattices, one offset by half a cell each way; the nearer centre is this pixel's cell.
        float rowH = cell * 0.8660254;
        vec2 a = vec2(floor(p.x / cell + 0.5) * cell, floor(p.y / (2.0 * rowH) + 0.5) * 2.0 * rowH);
        vec2 b = vec2((floor((p.x - 0.5 * cell) / cell + 0.5) + 0.5) * cell, (floor((p.y - rowH) / (2.0 * rowH) + 0.5) + 0.5) * 2.0 * rowH);
        centre = dot(p - a, p - a) <= dot(p - b, p - b) ? a : b;
    } else if (uChoice2.x == 2) {
        // Bricks: every other row slides half a cell along.
        float row = floor(p.y / cell);
        float slide = 0.5 * cell * mod(row, 2.0);
        centre = vec2((floor((p.x - slide) / cell) + 0.5) * cell + slide, (row + 0.5) * cell);
    } else {
        centre = (floor(p / cell) + 0.5) * cell;
    }
    vec2 local = p - centre;
    float wave = 0.5 + 0.5 * sin(kTurn * (uPhase - 1.5 * length(centre)));
    float contraction = 0.56 * uDetail;
    float size = 1.0 - contraction + contraction * wave;  // the cell's picture shrinks to 72% and swells back
    float edge = 0.5 * cell * size;
    float aa = 1.5 / (1080.0 * uPixelScale);
    float twist = (uKnob2.y - 0.5) * 2.0;
    float grout = (uKnob2.z - 0.5) * 2.0;
    vec3 mortar = vec3(0.0);
    if (abs(twist) > 1e-4 || grout > 1e-4) {
        // The cell's own colour, read once at its middle: its lightness turns it, and it colours the grout.
        vec3 own = texture(uPicture, clamp(toUV(centre), 0.0, 1.0)).rgb;
        if (abs(twist) > 1e-4) local = turn(local, twist * (2.0 * clamp(sqrt(lum(own)), 0.0, 1.0) - 1.0) * 0.25 * kHalfTurn);
        if (grout > 1e-4) mortar = own * (0.7 * grout);
    }
    if (grout < -1e-4) mortar = vec3(0.3 * -grout);  // grey mortar, on the screen's scale about half light
    float inside;
    if (uChoice2.x == 0) {
        // Inside a hexagon of this size: within the flat sides and the four slanted ones.
        float hex = max(abs(local.x), 0.5 * abs(local.x) + 0.8660254 * abs(local.y));
        inside = 1.0 - smoothstep(edge - aa, edge, hex);
    } else {
        inside = (1.0 - smoothstep(edge - aa, edge, abs(local.x))) * (1.0 - smoothstep(edge - aa, edge, abs(local.y)));
    }
    // An edge cell reads the picture folded back past the frame, not the edge smeared (warble-1).
    vec3 cellPicture = mirrored(toUV(centre + local / size)) * inside + mortar * (1.0 - inside);
    return fadeIn(base, cellPicture, uAmount);
}

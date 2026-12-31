// Leadlight (stained glass): the picture cut into irregular panes of glass, each pane one colour
// of the picture under it, with dark lead between them. The panes are the cells round scattered
// points, one point jittered inside each square of a grid fixed to the screen, every pixel
// belonging to the nearest point (Voronoi cells, found by searching the nine nearest squares as in
// Worley 1996); the lead runs where a pixel is nearly as close to a second point as to its own.
// Each pane is a little lighter or darker than its neighbours, as old glass is. Knob A pane size
// (2% to 40% of the screen's height across), knob B lead (from hairlines to broad lead), knob C
// shatter (each pane showing the picture shifted and turned a little its own way, as if the glass
// had cracked and slipped), knob D glass (each pane one flat colour, to the picture seen through
// tinted glass). The panes stay where they are and the picture moves through them, unless Move
// (knob 7) sets them going on the effect's clock. The amount fades it in. Thauma's own maths.
// Lead Colour, the fifth control (Lead Darkness until knobs set A, 15 Nov 2026; look format 19 moves
// an old look's place to the same lead, src/knob_ranges.cpp): the lead as a share of its pane's colour,
// black at the left, the old dark lead (3%) in the middle, lighter grey lead (12%) three quarters of the
// way, then bright solder: silver turning to gold at the right, its own colour, not the pane's.
vec3 leadColour(vec3 glass) {
    if (uDetail <= 0.5) {
        float d = 2.0 * uDetail;
        return glass * (0.03 * d * d);
    }
    if (uDetail <= 0.75) return glass * (0.03 * exp2((uDetail - 0.5) * 8.0));
    float t = (uDetail - 0.75) * 4.0;
    vec3 metal = mix(vec3(0.62, 0.63, 0.66), vec3(0.85, 0.6, 0.22), smoothstep(0.35, 1.0, t));
    return mix(glass * 0.12, metal, smoothstep(0.0, 0.35, t));
}
const float kLeadShade = 0.3;     // how far a pane may be lighter or darker than plain, in linear light

// One hash for each square, its two halves the point's place across and up (16 bits each is plenty
// for a grid fixed to the screen): a sixth of the cost of two cellRandom numbers, which was most of
// this effect's cost on the graphics card.
uint leadHash(ivec2 cell, uint salt) { return mixBits(uint(cell.x) * 0x9e3779b1u ^ uint(cell.y) * 0x85ebca77u ^ salt); }

vec2 leadPoint(ivec2 cell) {
    uint h = leadHash(cell, 0x2c1b3c6du);
    return vec2(cell) + 0.15 + 0.7 * vec2(float(h & 0xffffu), float(h >> 16)) / 65536.0;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // Up to 0.4 of the height across (0.16 until knobs set A, 15 Nov 2026; look format 19 moves an old
    // look's place to the same size).
    float size = mix(0.02, 0.4, uKnob.x * uKnob.x);
    vec2 q = toPlane(uv) / size;
    ivec2 home = ivec2(floor(q));
    // The nine nearest squares' points, made once: the nearest is the pixel's pane, and the pixel's
    // distance to its pane's nearest border is measured square to the line halfway between the
    // pane's point and each of the others. (A border with a point beyond these nine could only
    // matter more than a square from the pixel, wider than the widest lead.)
    vec2 pts[9];
    float wts[9];
    float best = 1e9;
    int ownIndex = 4;
    // Move (knob 7, knobs set A, 15 Nov 2026): the panes come alive on Leadlight's own clock
    // (Engine::stepClocksPass; Move Speed sets its pace). Toward the right each pane's point wanders
    // round its own small loop, up to 0.15 of a square (it stays inside its square, so the nine
    // nearest still hold every border), so the panes reshape like living glass; toward the left the
    // points stay and each pane swells and shrinks in turn (its weight in a power diagram: the border
    // with a neighbour moves toward the lighter one). Move Speed off its middle also sets every pane's
    // loop up to a quarter of the way round, so it shows with the clock at rest. Still in the middle.
    float move = (uKnob2.y - 0.5) * 2.0;
    bool moving = abs(uKnob2.y - 0.5) > 1e-4;
    float set = (uKnob2.z - 0.5) * 0.5;
    for (int k = 0; k < 9; ++k) {
        ivec2 c = home + ivec2(k % 3 - 1, k / 3 - 1);
        pts[k] = leadPoint(c);
        wts[k] = 0.0;
        if (moving) {
            uint m = leadHash(c, 0x4d6f7665u);
            float a = kTurn * (uPhase + set + float(m & 0xffffu) / 65536.0);
            if (move > 0.0) pts[k] += 0.15 * move * vec2(cos(a), sin(2.0 * a + float(m >> 16) / 10430.0));
            else wts[k] = -0.12 * move * sin(a);
        }
        // Still, the old sum exactly (no weight in it), so the panes stay where they always were.
        float d = moving ? dot(q - pts[k], q - pts[k]) - wts[k] : dot(q - pts[k], q - pts[k]);
        if (d < best) {
            best = d;
            ownIndex = k;
        }
    }
    vec2 ownPoint = pts[ownIndex];
    ivec2 own = home + ivec2(ownIndex % 3 - 1, ownIndex / 3 - 1);
    float border = 1e9;
    for (int k = 0; k < 9; ++k) {
        if (k == ownIndex) continue;
        vec2 gap = pts[k] - ownPoint;
        if (!moving) {
            border = min(border, dot(0.5 * (ownPoint + pts[k]) - q, gap) * inversesqrt(dot(gap, gap)));
        } else {
            float across = inversesqrt(dot(gap, gap));
            border = min(border, (dot(0.5 * (ownPoint + pts[k]) - q, gap) + 0.5 * (wts[ownIndex] - wts[k])) * across);
        }
    }
    // The pane's colour: five reads round its point.
    vec2 centre = toUV(ownPoint * size);
    vec2 reach = vec2(0.25 * size / uAspect, 0.25 * size);
    vec3 pane = (texture(uPicture, centre).rgb + texture(uPicture, centre + vec2(reach.x, 0.0)).rgb +
                 texture(uPicture, centre - vec2(reach.x, 0.0)).rgb + texture(uPicture, centre + vec2(0.0, reach.y)).rgb +
                 texture(uPicture, centre - vec2(0.0, reach.y)).rgb) / 5.0;
    // Through the glass: the picture under the pane, shifted and turned its own way when shattered.
    // The pane's own three random numbers, a byte each of one more hash.
    uint h = leadHash(own, 0x68e31da4u);
    vec3 own3 = vec3(float(h & 0xffu), float((h >> 8) & 0xffu), float((h >> 16) & 0xffu)) / 255.0;
    vec2 offset = (own3.xy - 0.5) * size * 1.5 * uKnob.z;
    float twist = (float(h >> 24) / 255.0 - 0.5) * 1.0 * uKnob.z;
    vec2 local = toPlane(uv) - ownPoint * size;
    vec3 through = mirrored(toUV(ownPoint * size + turn(local, twist) + offset));
    // Glass: from the pane's flat colour to the picture seen through glass of that colour (the
    // picture's light, half its own colour and half the pane's), in linear light.
    float paneLight = max(lum(pane), 1e-4);
    vec3 tinted = mix(through, pane * (lum(through) / paneLight), 0.5);
    vec3 glass = mix(pane, tinted, uKnob.w) * (1.0 + kLeadShade * (2.0 * own3.z - 1.0));
    // The lead: 0.01 to 0.12 of a pane across, its edge a pixel and a half soft.
    float width = mix(0.01, 0.12, uKnob.y) * 0.5;
    float soft = 1.5 / (1080.0 * size);
    float leadMask = 1.0 - smoothstep(width, width + soft, border);
    // Backlight (knob 6, effect upgrades train E, 13 Nov 2026): light through the glass from
    // behind at the right, each pane glowing in its own colour up to two and a half times, the
    // lead staying dark; dusk at the left, the panes dimmed to a tenth. Lit as before at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float t = abs(uKnob2.x - 0.5) * 2.0;
        glass *= uKnob2.x > 0.5 ? 1.0 + 1.5 * t : 1.0 - 0.9 * t;
    }
    vec3 full = mix(glass, leadColour(glass), leadMask);
    // Lighter panes on light past white stay under what the pane holds (the guard checks' 8).
    full = min(full, vec3(max(7.5, max(maxChannel(pane), maxChannel(through)))));
    return fadeIn(base, full, uAmount);
}

// Lantern (a stage light through turning cut metal): the picture shows only where a soft round
// beam falls through a patterned metal disc with many cut holes, and a second disc behind it
// turns the other way, so where the two discs' holes line up the light swells and where they
// cross it dies away, in broad bright and dark lobes that sweep round. A faint warm spill keeps
// the dark from going fully black.
// Disc 1 is worked out as a distance to the nearest cut edge (screen heights, below 0 inside a
// hole), in turning polar coordinates about the frame's centre, so the focus is only how wide the
// edge's smoothstep is (sharp at focus 1, very soft at 0): no blur passes, one read of the picture.
// Patterns (knob A): 0 slots (wedge bars in three rings), 1 rings of stars, 2 dots (rings of 6, 12,
// 18 ... round holes, packed like a honeycomb), 3 leaves (two scales of smooth noise laid out in
// log-polar cells, cut at a level, the same leaves three times round); from the rework (16 Nov
// 2026), 4 spiral, 5 grid, 6 sunburst, 7 waves (below).
// Disc 2 has a sixth more holes in every ring (7 for every 6), so its holes and disc 1's line up
// in a few places round each ring and cross in between: the beat. It is read once for each hole
// of disc 1, at a place drawn toward that hole's middle, so a hole it mostly covers fades as a
// whole with only a slight wipe across it, never a thin sliver of light. For the leaves it is a
// broad soft patchwork of the same noise turning the other way.
// Knob B turn (the clock): each disc turns a whole step of every ring's symmetry a clock turn, so
// the wrap never jumps, sized by its hole count so a hole of either disc passed a point at most
// about once in two and a half seconds at the old top (about once a second at the rework's top,
// three times as fast, 16 Nov 2026). The beat lobes sweep round several times faster
// than the discs, so the defaults show life within seconds. Knob C focus, knob D spill. The fifth
// control sets how strongly the second disc shows. Thauma's own maths (polar distance shapes,
// value noise).
const float kLanternBeam = 0.47;               // the beam's radius, screen heights (soft beyond)
const float kLanternGain = 1.4;                // light at the beam's middle
const vec3 kLanternWarm = vec3(1.0, 0.95, 0.86);  // the lamp's colour
const vec3 kLanternSpill = vec3(1.0, 0.87, 0.72);  // the spill's colour: a faint warm tint

// The angle of p about the middle, 0 at the middle itself (where atan has no answer).
float lanternAngle(vec2 p) { return dot(p, p) < 1e-14 ? 0.0 : atan(p.y, p.x); }

// A rounded box in (across, along) distances already measured from the box's middle lines.
float lanternBox(vec2 q, float round_) {
    q += round_;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_;
}

// A star of `points` points and outer radius r, its inner corners at `inner` of that, one point
// along +x: the angle folded into half of one point, the distance to the tip-to-corner line.
float lanternStar(vec2 p, float r, float points, float inner) {
    float sector = kTurn / points;
    float a = abs(mod(lanternAngle(p) + 0.5 * sector, sector) - 0.5 * sector);
    vec2 q = length(p) * vec2(cos(a), sin(a));
    vec2 tip = vec2(r, 0.0), corner = inner * r * vec2(cos(0.5 * sector), sin(0.5 * sector));
    vec2 edge = corner - tip;
    float t = clamp(dot(q - tip, edge) / dot(edge, edge), 0.0, 1.0);
    vec2 n = normalize(vec2(edge.y, -edge.x));  // points out of the star
    if (dot(n, -tip) > 0.0) n = -n;
    return length(q - tip - t * edge) * sign(dot(q - tip, n));
}

// The second disc over one hole of the first, 0 (shut) to 1 (open): a soft wave with n2 holes
// round, turned by spin2, read not at the point itself but at a place drawn toward the middle of
// the disc-1 hole, so a hole fades as a whole with only a slight wipe across it, never a thin
// sliver. x is the point's place from that hole's middle in cells, n the ring's hole count and
// a0 the point's own angle.
float lanternSecond(float x, float a0, float n, float n2, float spin2) {
    float at = a0 - 0.9 * x * kTurn / n;
    // Above the middle of the fifth control the second disc shuts more of each hole and its cut
    // hardens, so the lit patches get fewer and harder (lantern-1); at the middle and below it is
    // as it was.
    float hard = clamp(2.0 * uDetail - 1.0, 0.0, 1.0);
    return smoothstep(0.15 + 0.55 * hard, 0.85 - 0.05 * hard, 0.5 + 0.5 * cos(n2 * (at - spin2)));
}

// Slots: three rings of wedge bars with rounded ends, 12, 24 and 36 round (disc 2: 14, 28, 42),
// each bar 42% of its cell. Gives the light through both discs: each hole of disc 1 lets
// through its own share of disc 2, measured for the hole the point is in and its nearer
// neighbour (so a soft edge runs on smoothly, and a shut hole's blur stays dark beside an open
// one); the holes and rings hardly touch, so the brightest wins.
float lanternSlots(float r, float a0, float spin1, float spin2, float soft, float second) {
    float light = 0.0;
    float a = a0 - spin1;
    for (int k = 0; k < 3; ++k) {
        float fk = float(k);
        float along = abs(r - (0.1075 + 0.135 * fk)) - 0.0525;
        if (along > 0.5 * soft) continue;  // too far to show
        float n = 12.0 * (fk + 1.0);
        float x = fract(a * n / kTurn + 0.5 * fk) - 0.5;
        float side = x < 0.0 ? -1.0 : 1.0;
        for (int i = 0; i < 2; ++i) {
            float xi = x - side * float(i);
            float across = (abs(xi) - 0.21) * kTurn / n * r;
            float m1 = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, lanternBox(vec2(across, along), 0.006));
            float m2 = lanternSecond(xi, a0, n, 14.0 * (fk + 1.0), spin2);
            light = max(light, m1 * mix(1.0, m2, second));
        }
    }
    return light;
}

// Shapes on rings: ring k at k spacings out holds `per` k of them (disc 2: per + 1 for every per),
// ring 0 one in the middle (left open by disc 2), out to ring `last`. Stars, or round holes `size`
// of the room to their neighbours across. The two rings nearest the point are measured, and in
// each the shape the point is in and its nearer neighbour, each with its own share of disc 2, so
// a soft edge never shows a seam; a ring further than its shapes' size cannot show and is skipped.
float lanternRings(float r, float a0, float spin1, float spin2, float soft, float second,
                   float spacing, float per, float last, bool stars, float size) {
    float light = 0.0;
    float a = a0 - spin1;
    float near = floor(r / spacing);
    for (int j = 0; j < 2; ++j) {
        float k = near + float(j);
        float rk = k * spacing;
        if (k > last || abs(r - rk) - size * spacing > 0.5 * soft) continue;
        float n = k < 0.5 ? 1.0 : per * k;
        float t = a * n / kTurn + 0.5 * mod(k, 2.0);
        float x = t - floor(t + 0.5);       // across this shape's cell, 0 at its middle
        float side = x < 0.0 ? -1.0 : 1.0;
        float room = k < 0.5 ? spacing : min(spacing, kTurn * rk / n);  // the gap to its neighbours
        for (int i = 0; i < 2; ++i) {
            if (k < 0.5 && i > 0) break;      // the middle has no neighbour
            float xi = x - side * float(i);
            float da = xi * kTurn / n;        // the angle from this shape's middle
            vec2 local = r * vec2(cos(da), sin(da)) - vec2(rk, 0.0);  // facing out from the middle
            if (length(local) - size * room > 0.5 * soft) continue;  // past this shape's reach
            float d = !stars ? length(local) - size * room
                    : k < 0.5 ? lanternStar(local, 0.95 * size * room, 6.0, 0.5) : lanternStar(local, size * room, 5.0, 0.42);
            float m1 = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, d);
            float m2 = k < 0.5 ? 1.0 : lanternSecond(xi, a0, n, (per + 1.0) * k, spin2);
            light = max(light, m1 * mix(1.0, m2, second));
        }
    }
    return light;
}

uint lanternHash(ivec2 c, uint salt) { return mixBits(uint(c.x) * 0x9e3779b1u ^ uint(c.y) * 0x85ebca77u ^ salt); }

// Smooth value noise, 0..1, repeating every `period` cells across (round the disc), with its
// slope across and along (per cell): (value, d/dx, d/dy). One mixing round a corner.
vec3 lanternNoise(vec2 q, float period, uint salt) {
    vec2 i = floor(q);
    vec2 f = q - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 dw = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    int p = int(period + 0.5);
    int x0 = int(i.x - period * floor(i.x / period) + 0.5), y = int(i.y);
    if (x0 >= p) x0 -= p;  // a whole number of cells round, so no stray seam
    int x1 = x0 + 1 == p ? 0 : x0 + 1;
    float a = float(lanternHash(ivec2(x0, y), salt) >> 8) / 16777216.0;
    float b = float(lanternHash(ivec2(x1, y), salt) >> 8) / 16777216.0;
    float c = float(lanternHash(ivec2(x0, y + 1), salt) >> 8) / 16777216.0;
    float e = float(lanternHash(ivec2(x1, y + 1), salt) >> 8) / 16777216.0;
    float k = a - b - c + e;
    return vec3(a + (b - a) * w.x + (c - a) * w.y + k * w.x * w.y,
                dw.x * (b - a + k * w.y), dw.y * (c - a + k * w.x));
}

// Leaves: two scales of noise in log-polar cells (square at every radius, 21 round the disc, the
// noise repeating three times round so a third of a turn is a whole step), holes where it passes
// the level. The fine scale fades out toward the middle, where its cells grow too small, and the
// very middle eases to closed metal. The distance to the cut is the level gap over the noise's
// own slope (worked out, not read off neighbouring pixels, so small pictures show no blocky
// specks), the slope never taken below a typical one, so a flat stretch near the level stays a
// soft dim patch rather than a scatter of crumbs.
float lanternLeaves(float r, float a) {
    const float cells = 21.0;
    float rr = max(r, 1e-3);
    vec2 q = vec2(a, log(rr)) / kTurn * cells;
    vec3 coarse = lanternNoise(q, cells / 3.0, 0x1a7e5u);
    vec3 fine = lanternNoise(2.0 * q, 2.0 * cells / 3.0, 0x5eedu);
    fine.yz *= 2.0;
    vec3 n = mix(coarse, 0.6 * coarse + 0.4 * fine, smoothstep(0.1, 0.22, r));
    float shut = smoothstep(0.04, 0.11, r);
    n = vec3(mix(0.3, n.x, shut), n.yz * shut);
    // Per screen height; near the middle (shut metal) the cells' shrinking is not followed.
    float slope = max(length(n.yz), 0.45) * cells / (kTurn * max(r, 0.06));
    return (0.5 - n.x) / slope;
}

// Disc 2 for the leaves: the coarse noise alone, 24 cells round (three times round again),
// turning the other way and cut very softly, so it lays broad soft dim patches that drift
// across the leaves and never trims them into crumbs.
float lanternLeaves2(float r, float a) {
    const float cells = 24.0;
    vec2 q = vec2(a, log(max(r, 1e-3))) / kTurn * cells;
    return smoothstep(0.3, 0.7, lanternNoise(q, cells / 3.0, 0x2b0d5u).x);
}

// Lantern rework (set B, note 85, 16 Nov 2026): four more cut discs. Each gives the light through both
// discs at one point, as the others do: disc 1's hole (a distance to its cut edge, soft by `soft`) times
// its own share of disc 2 (`second` of the way), disc 2 read at the middle of the disc-1 hole the point is
// in where it can be, so a hole fades as a whole. Each turns a whole step of its symmetry a clock turn.

// Disc 2's cut, 0 (shut) to 1 (open), from a soft wave: harder and more often shut above the fifth
// control's middle, as lanternSecond.
float lanternCut(float wave) {
    float hard = clamp(2.0 * uDetail - 1.0, 0.0, 1.0);
    return smoothstep(0.15 + 0.55 * hard, 0.85 - 0.05 * hard, wave);
}

vec2 lanternRotate(vec2 p, float a) { return vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y); }

// Spiral: six arms cut along a widening spiral, the metal shut toward the middle where they crowd; disc 2
// is seven straight spokes turning the other way, so the arms light and die where they cross.
float lanternSpiral(float r, float a0, float spin1, float spin2, float soft, float second) {
    const float arms = 6.0, twist = 1.6, half_ = 0.22;
    float rr = max(r, 1e-3);
    float u = (a0 - spin1) * arms / kTurn + twist * log(rr);
    float x = u - floor(u + 0.5);
    float d = (abs(x) - half_) * rr / sqrt((arms / kTurn) * (arms / kTurn) + twist * twist);
    float m1 = (1.0 - smoothstep(-0.5 * soft, 0.5 * soft, d)) * smoothstep(0.03, 0.08, r);
    float m2 = lanternSecond(x, a0, arms, 7.0, spin2);
    return m1 * mix(1.0, m2, second);
}

// Grid: square holes in rows and columns across the disc; disc 2 a slightly coarser grid (7 of its cells
// to 6) turning the other way, read at each hole's middle.
float lanternGrid(vec2 p, float spin1, float spin2, float soft, float second) {
    const float cell = 0.085, half_ = 0.3;
    vec2 q = lanternRotate(p, -spin1) / cell;
    vec2 mid = floor(q + 0.5);
    vec2 f = q - mid;
    float d = lanternBox((abs(f) - half_) * cell, 0.008);
    float m1 = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, d);
    vec2 at = lanternRotate(lanternRotate(mid * cell, spin1), -spin2) / (cell * 7.0 / 6.0);  // the hole's middle on disc 2
    vec2 w = 0.5 + 0.5 * cos(kTurn * at);
    float m2 = lanternCut(w.x * w.y * 1.6);
    return m1 * mix(1.0, m2, second);
}

// Sunburst: 24 rays from a small round hole in the middle, each widening outward; disc 2 has 28 rays
// turning the other way.
float lanternSunburst(float r, float a0, float spin1, float spin2, float soft, float second) {
    const float rays = 24.0, half_ = 0.27;
    float u = (a0 - spin1) * rays / kTurn;
    float x = u - floor(u + 0.5);
    float d = (abs(x) - half_) * kTurn * r / rays;
    d = max(d, 0.05 - r);  // the rays start out from the middle hole's edge
    float m1 = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, d);
    float mid = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, r - 0.04);  // the middle hole, always open
    float m2 = lanternSecond(x, a0, rays, 28.0, spin2);
    return max(m1 * mix(1.0, m2, second), mid);
}

// Waves: rings that ripple six times round; disc 2's rings ripple seven times the other way, a little wider
// apart, read at the middle of each disc-1 ring.
float lanternWaves(float r, float a0, float spin1, float spin2, float soft, float second) {
    const float gap = 0.075, ripple = 0.018, half_ = 0.24;
    float wave1 = ripple * sin(6.0 * (a0 - spin1));
    float u = (r + wave1) / gap;
    float ring = floor(u + 0.5);
    float x = u - ring;
    float d = (abs(x) - half_) * gap;
    float m1 = (1.0 - smoothstep(-0.5 * soft, 0.5 * soft, d)) * step(0.5, ring);
    float rMid = ring * gap - wave1;  // the ring's middle at this angle
    float m2 = lanternCut(0.5 + 0.5 * cos(kTurn * (rMid + ripple * sin(7.0 * (a0 - spin2))) / (gap * 7.0 / 6.0)));
    return m1 * mix(1.0, m2, second);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float px = 1.0 / (1080.0 * uPixelScale);  // one pixel, in screen heights
    // Knob 8 wobble (set B, 15 Nov 2026): the whole light sways, 20 times a turn of the discs' clock
    // (about a sway every three seconds at the starting turn, at most 1.8 a second with Turn and
    // Yin-Yang at the top, under the flash limit; on the beat whenever Turn is tempo synced), side to side to the right, round in circles to the left, up to 0.07 of the screen's
    // height, starting off to one side so it shows at once. Still in the middle.
    float wob = (uKnob2.z - 0.5) * 2.0;
    // Rework (16 Nov 2026): Turn now runs up to three times as fast, so the sway could pass the flash
    // limit. It fades out from 1.8 sways a second (the old fastest) to 2.2, by how fast the clock really
    // runs (the knob, Yin-Yang or the beat), and never shows above that; up to 1.8, all of it, as before.
    wob *= 1.0 - smoothstep(1.8, 2.2, 20.0 * uClockRate);
    if (wob != 0.0) {
        float sway = kTurn * 20.0 * uPhase;
        p -= 0.07 * abs(wob) * (wob > 0.0 ? vec2(cos(sway), 0.15 * sin(2.0 * sway)) : vec2(cos(sway), sin(sway)));
    }
    // Knob 7 zoom (set B): the disc's pattern scaled about the beam's middle, two fifths the size to
    // two and a half times; the beam's pool keeps its size. As before in the middle.
    float zoom = exp2((uKnob2.y - 0.5) * 2.6);
    vec2 beamP = p;
    if (zoom != 1.0) p /= zoom;
    int pattern = uChoice.x;
    // Whole symmetry steps a clock turn for each disc: disc 1's rings hold multiples of 12 holes
    // (slots) or 6 (stars, dots), disc 2's of 14 or 7, so disc 1 turns a whole number of twelfths
    // or sixths and disc 2 of sevenths (the leaves repeat three times round: thirds for both).
    // The rework's discs (patterns 4 to 7): the spiral's six arms and seven spokes, the grid's quarter
    // turns, the sunburst's 24 and 28 rays, the waves' six and seven ripples.
    vec2 turns = pattern == 0 ? vec2(0.25, 2.0 / 7.0)
               : pattern == 1 ? vec2(0.5, 3.0 / 7.0)
               : pattern == 2 ? vec2(1.0 / 3.0, 2.0 / 7.0)
               : pattern == 3 ? vec2(1.0 / 3.0)
               : pattern == 4 ? vec2(1.0 / 3.0, 2.0 / 7.0)
               : pattern == 5 ? vec2(0.25)
               : pattern == 6 ? vec2(0.25, 2.0 / 7.0)
               : vec2(1.0 / 3.0, 2.0 / 7.0);
    float spin1 = kTurn * uPhase * turns.x;
    float spin2 = -kTurn * uPhase * turns.y;  // the second disc turns the other way
    // Focus: the cut edges' width, from about a pixel (sharp) to 4% of the screen (very soft).
    float soft = exp(mix(log(0.04), log(1.3 * px), uKnob.z));
    float second = 1.0 - pow(clamp(1.0 - uDetail, 0.0, 1.0), 4.0);  // the second disc: 0.94 at the start
    float r = length(p), a = lanternAngle(p);
    float holes;
    if (pattern == 0) holes = lanternSlots(r, a, spin1, spin2, soft, second);
    else if (pattern == 1) holes = lanternRings(r, a, spin1, spin2, soft, second, 0.13, 6.0, 3.0, true, 0.42);
    else if (pattern == 2) holes = lanternRings(r, a, spin1, spin2, soft, second, 0.072, 6.0, 6.0, false, 0.33);
    else if (pattern == 3) {
        float m1 = 1.0 - smoothstep(-0.5 * soft, 0.5 * soft, lanternLeaves(r, a - spin1));
        holes = m1 * mix(1.0, lanternLeaves2(r, a - spin2), second);
    }
    else if (pattern == 4) holes = lanternSpiral(r, a, spin1, spin2, soft, second);
    else if (pattern == 5) holes = lanternGrid(p, spin1, spin2, soft, second);
    else if (pattern == 6) holes = lanternSunburst(r, a, spin1, spin2, soft, second);
    else holes = lanternWaves(r, a, spin1, spin2, soft, second);
    // The beam: a soft round pool, a little hotter in the middle.
    float rb = zoom != 1.0 ? length(beamP) : r;
    float beam = (1.0 - smoothstep(0.55 * kLanternBeam, 1.12 * kLanternBeam, rb)) * (1.0 - 0.25 * rb / kLanternBeam);
    float light = beam * holes;
    float spill = mix(0.02, 0.26, uKnob.w);
    // The light laid on the spill, eased so a picture far past white stays under the guard's limit.
    // Knob 6 hue (set B): the lamp's colour, as through a gel. Warm white in the middle (as before);
    // the colour comes in over a fifth of the knob either way and runs round the wheel, the warm half
    // to the left (cyan, green, yellow to red at the end), the cool half to the right (cyan, blue,
    // violet to red at the end). The spill takes the same gel, paler.
    vec3 lamp = kLanternWarm, spillC = kLanternSpill;
    float hue = (uKnob2.x - 0.5) * 2.0;
    if (hue != 0.0) {
        vec3 gel = 0.5 + 0.5 * cos(kTurn * (0.5 + 0.5 * hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)));
        gel = gel * gel;
        gel *= 1.3 / max(maxChannel(gel), 1e-4);
        float k = smoothstep(0.0, 0.4, abs(hue));
        lamp = mix(kLanternWarm, gel, k);
        spillC = mix(kLanternSpill, mix(vec3(1.0), gel, 0.6), k);
    }
    vec3 full = addLight(base * spill * spillC, base * light * kLanternGain * lamp);
    return fadeIn(base, full, uAmount);
}

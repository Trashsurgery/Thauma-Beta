// Hive (boiling cells): the picture cut into square or hexagonal cells, each a little window of
// boiling video. The picture inside each cell is pushed about by moving noise and never leaks across
// the walls, and each cell has its own pace and way of moving, so some boil and some barely stir.
// Every two seconds some cells take the picture of another cell nearby: it slides across and turns
// into place (a multiple of 60 degrees for hexagons, of 90 for squares) over the first 0.4 seconds,
// never cutting. A thin dark wall edges every cell. Knob A cell size (2% to 25% of the screen's
// height), knob B shape (a slide through eight, see the cells' note), knob C churn (still, to the picture pushed half a
// cell about), knob D shuffle (no swaps, to every cell swapping each time). The clock runs at a
// fixed pace times Yin-Yang's; each cell's noise is read round a circle in its own space, a whole
// number of times in sixteen seconds, so the clock wraps without a jump. The amount fades it in.
// Thauma's own maths (cell grids, value noise) from the project's own written descriptions; no
// other code read.
// Seconds between swaps: 2 at the middle of knob 7, boil pace (effect upgrades, train 4, 12 Nov
// 2026), as it always was; 8 at the left (calm), half a second at the right (a boil).
#define kHiveSwap (2.0 * exp2((0.5 - uKnob2.y) * 4.0))
#define kHiveSlide (0.4 * exp2((uDetail - 0.5) * 2.0))   // seconds a swap takes
const float kHiveLoop = 16.0;   // seconds in which every cell's noise goes round a whole number of times

// A random number for a whole-number point from one round of mixing (the shared cellRandom takes
// three, and value noise takes four of them), so the churn's four noise reads and the swaps'
// choices cost about a third as much.
float hiveHash(ivec2 c, uint salt) {
    return float(mixBits(uint(c.x) * 0x9E3779B1u + uint(c.y) * 0x85EBCA77u + salt * 0xC2B2AE3Du) >> 8) / 16777216.0;
}

// Smooth value noise, 0..1, as softNoise but on hiveHash.
float hiveNoise(vec2 p, uint salt) {
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec2 c = ivec2(i);
    float a = hiveHash(c, salt), b = hiveHash(c + ivec2(1, 0), salt);
    float d = hiveHash(c + ivec2(0, 1), salt), e = hiveHash(c + ivec2(1, 1), salt);
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}

// ---- Pure squares and pure hexagons (speed, 19 Nov 2026): the desktop measured the eight-shape
// grid at 1.3 ms a frame over Rush even at pure squares, where Hive before the morph cost under the
// mark. At exactly squares or hexagons (where every look saved before the morph opens) Hive runs
// its old code below, unchanged, so those looks cost what they always did. The grid gives the same
// picture there (same seeds, numbers, swaps and walls). ----
// The cell holding `p` (screen heights): its centre and a number naming it. Hexagons are the
// nearer centre of two square grids offset by half a cell (pointy-topped, `size` across the flats).
vec2 hiveOldCell(vec2 p, float size, bool hex, out ivec3 id) {
    if (!hex) {
        vec2 i = floor(p / size);
        id = ivec3(ivec2(i), 0);
        return (i + 0.5) * size;
    }
    vec2 r = vec2(1.0, 1.7320508) * size;
    vec2 ia = floor(p / r), ib = floor((p - 0.5 * r) / r);
    vec2 ca = (ia + 0.5) * r, cb = (ib + 1.0) * r;
    if (dot(p - ca, p - ca) <= dot(p - cb, p - cb)) {
        id = ivec3(ivec2(ia), 0);
        return ca;
    }
    id = ivec3(ivec2(ib), 1);
    return cb;
}

vec2 hiveOldCentre(ivec3 id, float size, bool hex) {
    if (!hex) return (vec2(id.xy) + 0.5) * size;
    vec2 r = vec2(1.0, 1.7320508) * size;
    return id.z == 0 ? (vec2(id.xy) + 0.5) * r : (vec2(id.xy) + 1.0) * r;
}

// How far `l` (from a cell's centre) is inside the cell's wall, and `l` pulled back inside it.
float hiveOldInside(vec2 l, float size, bool hex) {
    vec2 a = abs(l);
    return 0.5 * size - (hex ? max(a.x, 0.5 * a.x + 0.8660254 * a.y) : max(a.x, a.y));
}

// The cell's source this step: itself, or a cell up to two places away, and the turn it is shown at.
ivec3 hiveOldSource(ivec3 id, float n, out float angle, bool hex) {
    uint s = mixBits(uint(int(mod(n, 1024.0))) * 0x27D4EB2Du + 91u);  // 1024 swaps in the clock's 2048 seconds
    float chance = hiveHash(id.xy + ivec2(0, 977 * id.z), s);
    angle = 0.0;
    if (chance >= uKnob.w) return id;
    ivec2 move = ivec2(floor(vec2(hiveHash(id.xy, s + 1u), hiveHash(id.xy, s + 2u)) * 5.0)) - 2;
    if (move == ivec2(0)) move = ivec2(1, 0);
    float turns = floor(hiveHash(id.xy, s + 3u) * (hex ? 6.0 : 4.0));
    angle = turns * kTurn / (hex ? 6.0 : 4.0);
    return ivec3(id.xy + move, id.z);
}

vec3 hiveOld(vec2 uv, bool hex) {
    vec3 base = texture(uPicture, uv).rgb;
    float size = mix(0.02, 0.25, uKnob.x * uKnob.x);
    vec2 p = toPlane(uv);
    ivec3 id;
    vec2 centre = hiveOldCell(p, size, hex, id);
    vec2 l = p - centre;
    float wall = hiveOldInside(l, size, hex);
    // Churn: noise read round a circle in its own space, at the cell's own whole number of turns
    // per loop and its own start, pushes the read about, held inside the wall.
    float pace = 1.0 + floor(hiveHash(id.xy + ivec2(0, 977 * id.z), 92u) * 5.0);
    float a = kTurn * (pace * uPhase / kHiveLoop + hiveHash(id.xy + ivec2(0, 977 * id.z), 93u));
    vec2 round_ = 1.5 * vec2(cos(a), sin(a));
    vec2 q = l / size * 3.0 + vec2(17.0 * float(id.x), 31.0 * float(id.y + 977 * id.z));
    vec2 noise = vec2(0.67 * hiveNoise(q + round_, 94u) + 0.33 * hiveNoise(2.0 * q - round_, 95u),
                      0.67 * hiveNoise(q - round_.yx, 96u) + 0.33 * hiveNoise(2.0 * q + round_.yx, 97u)) - 0.5;
    vec2 read = l + uKnob.z * size * noise;
    float inside = hiveOldInside(read, size, hex);
    float pixel = 1.0 / (1080.0 * min(uPixelScale, 1.0));  // a real pixel, in screen heights, on pictures under 1080 lines
    float margin = 0.5 * pixel;
    if (inside < margin) {
        // Pulled back along the line from the centre until it is inside again.
        float out_ = 0.5 * size - inside;
        read *= max(0.0, (0.5 * size - margin) / max(out_, 1e-5));
    }
    // Shuffle: this step's source and the last one's, slid and turned between over 0.4 s.
    float n = floor(uPhase / kHiveSwap);
    float into = clamp((uPhase - n * kHiveSwap) / kHiveSlide, 0.0, 1.0);
    into = into * into * (3.0 - 2.0 * into);
    float angleNow, angleWas;
    ivec3 now = hiveOldSource(id, n, angleNow, hex), was = hiveOldSource(id, n - 1.0, angleWas, hex);
    vec2 from = mix(hiveOldCentre(was, size, hex), hiveOldCentre(now, size, hex), into);
    float angle = mix(angleWas, angleNow, into);
    // Turn the shorter way round.
    if (abs(angleNow - angleWas) > kHalfTurn) angle = mix(angleWas, angleNow + (angleNow < angleWas ? kTurn : -kTurn), into);
    vec3 c = mirrored(toUV(from + turn(read, angle)));
    // The wall: a pixel wide at half strength (a real pixel on small pictures, so it is a line, not dots).
    c *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, pixel, wall));
    // Wall, knob 6 (effect upgrades, train 4, 12 Nov 2026): nothing at its middle. To the right the
    // wall thickens to up to a sixth of the cell and goes black; to the left it thickens the same and
    // lights up with the cell's own colour (the picture at the cell's middle, lifted), a lit comb.
    float wallKnob = (uKnob2.x - 0.5) * 2.0;
    if (abs(wallKnob) > 1e-4) {
        float width = abs(wallKnob) * size / 6.0;
        float thick = 1.0 - smoothstep(0.0, width, wall);
        if (wallKnob > 0.0) c *= 1.0 - 0.9 * thick;
        else c = mix(c, mirrored(toUV(centre)) * 1.6 + 0.04, thick);
    }
    return fadeIn(base, c, uAmount);
}

// ---- The cells (15 Nov 2026, Athron's test notes: the shape knob picked squares or hexagons) ----
// Knob B now slides through eight shapes on one changing grid, each pure at its own eighth of the
// knob and melting into the next: squares, bricks, diamonds, hexagons, long hexagons, triangles,
// random cells, shards. Every shape is the cells nearest a set of seed points, nearness measured by
// the shape's own measure: seeds in rows (every other row shifted along by `ox` of a step), plus a
// second set at the triangles' corners that grows in from nothing (so hexagons give up three of
// their corners and become triangles), then shaken into random cells, then stretched into shards.
// At squares and hexagons the seeds, the measure, each cell's number and its swaps are exactly the
// old ones, so an older look opens as it was (look format 19 sets the knob there). Cells are
// numbered square-style (column, row) up to diamonds and hexagon-style (column, row pair, which of
// the pair) from hexagons on; between diamonds and hexagons the two pictures cross-fade, so no cell's
// boil jumps.
float gHvW, gHvH, gHvOx, gHvYo, gHvB, gHvJit, gHvF, gHvL, gHvLip;
int gHvSeg, gHvMA, gHvMB;  // the stretch, and the measures it blends from and to

// Two numbers 0..1 from one hash (the shake of a seed, each a 16-bit half).
vec2 hiveHash2(ivec2 c) {
    uint h = mixBits(uint(c.x) * 0x9E3779B1u + uint(c.y) * 0x85EBCA77u + 98u * 0xC2B2AE3Du);
    return vec2(float(h >> 16), float(h & 0xFFFFu)) / 65536.0;
}

// A seed: column i, row k, set (0 the rows, 1 the corners).
vec2 hiveSeed(ivec3 g) {
    vec2 c = vec2((float(g.x) + 0.5 + gHvOx * float(g.y & 1)) * gHvW, (float(g.y) + gHvYo) * gHvH);
    if (g.z == 1) c += vec2(0.5 * gHvW, gHvH / 3.0);
    if (gHvJit > 0.0)
        c += (hiveHash2(g.xy + ivec2(0, 977 * g.z)) - 0.5) * gHvJit * vec2(gHvW, gHvH);
    return c;
}

// The shapes' measures: 0 boxes, 1 diamonds, 2 hexagons, 3 round, 4 stretched round (shards).
float hiveMeasure(vec2 d, int m) {
    float hy = gHvH / 0.8660254;
    if (m == 0) return max(abs(d.x) / gHvW, abs(d.y) / gHvH);
    if (m == 1) return abs(d.x) / gHvW + abs(d.y) / (2.0 * gHvH);
    if (m == 2) {
        vec2 a = abs(vec2(d.x / gHvW, d.y / hy));
        return max(a.x, 0.5 * a.x + 0.8660254 * a.y);
    }
    if (m == 4) {
        vec2 r = vec2(0.81915204 * d.x - 0.57357644 * d.y, 0.57357644 * d.x + 0.81915204 * d.y);  // turned 35 degrees
        return length(vec2(r.x / gHvW, 2.5 * r.y / hy));
    }
    return length(vec2(d.x / gHvW, d.y / hy));
}
// The most measure m changes for a move of one screen height (the steepest way across it).
float hiveLip(int m) {
    float hy = gHvH / 0.8660254;
    if (m == 0) return 1.0 / min(gHvW, gHvH);
    if (m == 1) return length(vec2(1.0 / gHvW, 0.5 / gHvH));
    if (m == 2) return max(1.0 / gHvW, length(vec2(0.5 / gHvW, 0.8660254 / hy)));
    if (m == 4) return max(1.0 / gHvW, 2.5 / hy);
    return max(1.0 / gHvW, 1.0 / hy);
}
// Each stretch from one shape to the next blends two measures (gHvMA to gHvMB, set by hiveGrid).
float hiveNorm(vec2 d) {
    if (gHvF >= 1.0) return hiveMeasure(d, gHvMB);
    float a = hiveMeasure(d, gHvMA);
    if (gHvF <= 0.0 || gHvMB == gHvMA) return a;
    return mix(a, hiveMeasure(d, gHvMB), gHvF);
}
// The corner seeds count as further away until they have grown in.
float hiveSeedNorm(vec2 p, ivec3 g) { return hiveNorm(p - hiveSeed(g)) + (g.z == 1 ? 1.0 - gHvB : 0.0); }

// For the shaken and cornered shapes, kept by hiveNearest for the churned read: where the second,
// third and fourth nearest of the 18 seeds round the pixel are (and how much further their corner
// counts), how near the fifth is, and the pixel's cell (speed, 19 Nov 2026: a few numbers, not a
// list of eighteen, which the desktop's card would hold in slow memory).
vec2 gHvS2, gHvS3, gHvS4;
float gHvP2, gHvP3, gHvP4, gHvN5;
ivec2 gHvBase;

// The nearest seed to p and how far inside its cell p is (half the gap to the next nearest).
ivec3 hiveNearest(vec2 p, out float inside) {
    int kc = int(floor(p.y / gHvH - gHvYo + 0.5));
    int ic = int(floor(p.x / gHvW - 0.5 - gHvOx * float(kc & 1) + 0.5));
    float n1 = 1e9, n2 = 1e9;
    ivec3 best = ivec3(ic, kc, 0);
    gHvBase = ivec2(ic, kc);
    if (gHvB <= 0.0) {
        // The even grids (squares to long hexagons): the rows' 3 x 3, exactly as before.
        for (int dk = -1; dk <= 1; ++dk)
            for (int di = -1; di <= 1; ++di) {
                ivec3 g = ivec3(ic + di, kc + dk, 0);
                float n = hiveSeedNorm(p, g);
                if (n < n1) { n2 = n1; n1 = n; best = g; }
                else if (n < n2) n2 = n;
            }
    } else {
        // Corners grown in or seeds shaken: the seeds that can matter (checked against a 7 x 7 search
        // at every shape, shaken too): the rows' 3 x 3 round the pixel's own cell, and the corners'
        // 3 x 3 one step back along the row on even rows (a corner seed sits half a step on from its
        // own row seed).
        // The second to fourth nearest and the fifth's nearness are kept for the churned read.
        int cs = (kc & 1) - 2;
        float n3 = 1e9, n4 = 1e9, p1 = 0.0;
        vec2 s1 = p;
        gHvN5 = 1e9;
        gHvS2 = gHvS3 = gHvS4 = p;
        gHvP2 = gHvP3 = gHvP4 = 1e9;
        for (int dk = -1; dk <= 1; ++dk)
            for (int z = 0; z < 2; ++z)
                for (int t = 0; t < 3; ++t) {
                    ivec3 g = ivec3(ic + (z == 0 ? -1 : cs) + t, kc + dk, z);
                    vec2 sd = hiveSeed(g);
                    float pen = z == 1 ? 1.0 - gHvB : 0.0;
                    float n = hiveNorm(p - sd) + pen;
                    if (n < n4) {
                        gHvN5 = n4;
                        if (n < n3) {
                            n4 = n3; gHvS4 = gHvS3; gHvP4 = gHvP3;
                            if (n < n2) {
                                n3 = n2; gHvS3 = gHvS2; gHvP3 = gHvP2;
                                if (n < n1) { n2 = n1; gHvS2 = s1; gHvP2 = p1; n1 = n; best = g; s1 = sd; p1 = pen; }
                                else { n2 = n; gHvS2 = sd; gHvP2 = pen; }
                            } else { n3 = n; gHvS3 = sd; gHvP3 = pen; }
                        } else { n4 = n; gHvS4 = sd; gHvP4 = pen; }
                    } else if (n < gHvN5) gHvN5 = n;
                }
    }
    inside = 0.5 * (n2 - n1) * gHvL;
    return best;
}

// How far `read` (from the cell's own seed, at `centre`) is inside the cell, by the seeds round it, once
// corners grow in or the seeds are shaken (w over 0): `cell` is how far by the cell's own measure, nr
// the read's own measure.
float hiveInsideRead(vec2 read, ivec3 own, vec2 centre, vec2 l, float cell, float nr, float w) {
    vec2 p = centre + read;
    float mine = nr + (own.z == 1 ? 1.0 - gHvB : 0.0);
    // Half the gap between our own seed and the nearest other one: under 0 once outside.
    int kc = int(floor(p.y / gHvH - gHvYo + 0.5));
    int ic = int(floor(p.x / gHvW - 0.5 - gHvOx * float(kc & 1) + 0.5));
    float near = 1e9;
    bool found = false;
    if (gHvB > 0.0 && ivec2(ic, kc) == gHvBase) {
        // The same seeds the pixel searched (speed, 16 and 19 Nov 2026): the read is the pixel moved
        // by read - l, and no seed's measure changes by more than gHvLip times that move. Every seed
        // but the pixel's four nearest was at least gHvN5 from the pixel, so at least gHvN5 less that
        // change from the read: when the nearest of the second to fourth is nearer than that, it is
        // the answer. Exact: the same seeds, the same answer; otherwise all are measured.
        near = min(min(hiveNorm(p - gHvS2) + gHvP2, hiveNorm(p - gHvS3) + gHvP3), hiveNorm(p - gHvS4) + gHvP4);
        found = near <= gHvN5 - gHvLip * length(read - l);
    }
    if (!found) {
        near = 1e9;
        int cs = (kc & 1) - 2;  // the same seeds as hiveNearest
        for (int dk = -1; dk <= 1; ++dk)
            for (int z = 0; z < 2; ++z) {
                if (z == 1 && gHvB <= 0.0) break;
                int i0 = z == 0 ? -1 : cs;
                for (int di = i0; di <= i0 + 2; ++di) {
                    ivec3 g = ivec3(ic + di, kc + dk, z);
                    if (g == own) continue;
                    near = min(near, hiveSeedNorm(p, g));
                }
            }
    }
    return mix(cell, 0.5 * (near - mine) * gHvL, w);
}

// The number a cell's boil and swaps are drawn from: square-style (regime 0) or hexagon-style (1).
ivec3 hiveHashId(ivec3 g, int regime) {
    if (regime == 0) return ivec3(g.x, g.y, g.z);
    return ivec3(g.x, g.y >> 1, (g.y & 1) + 2 * g.z);
}

// The cell's source this step: itself, or a cell up to two places away, and the turn it is shown at
// (whole quarter turns square-style, sixths hexagon-style, as squares and hexagons always did).
ivec3 hiveSource(ivec3 g, float n, out float angle, int regime) {
    ivec3 id = hiveHashId(g, regime);
    uint s = mixBits(uint(int(mod(n, 1024.0))) * 0x27D4EB2Du + 91u);  // 1024 swaps in the clock's 2048 seconds
    float chance = hiveHash(id.xy + ivec2(0, 977 * id.z), s);
    angle = 0.0;
    if (chance >= uKnob.w) return g;
    ivec2 move = ivec2(floor(vec2(hiveHash(id.xy, s + 1u), hiveHash(id.xy, s + 2u)) * 5.0)) - 2;
    if (move == ivec2(0)) move = ivec2(1, 0);
    float steps = regime == 0 ? 4.0 : 6.0;
    angle = floor(hiveHash(id.xy, s + 3u) * steps) * kTurn / steps;
    return regime == 0 ? ivec3(g.x + move.x, g.y + move.y, g.z) : ivec3(g.x + move.x, g.y + 2 * move.y, g.z);
}

// Keyframe k of the grid: step across, row height, row shift, row start, corner seeds, shake. Worked
// out by plain tests, not read from lists: a list read at a changing place costs the desktop's card
// dearly (Rift's speed fix, 19 Nov 2026).
void hiveKey(int k, out float w, out float h, out float ox, out float yo, out float b, out float j) {
    w = 1.52; h = 1.3164; ox = 0.5; yo = 1.0; b = 1.0; j = 0.0;
    if (k == 0) { w = 1.0; h = 1.0; ox = 0.0; yo = 0.5; b = 0.0; }
    else if (k <= 2) { w = 1.4142; h = 0.7071; yo = 0.5; b = 0.0; }
    else if (k == 3) { w = 1.0; h = 0.8660254; b = 0.0; }
    else if (k == 4) { w = 1.5; h = 0.65; b = 0.0; }
    else if (k == 6) j = 0.4;
    else if (k == 7) j = 0.45;
}

// The grid at shape place sh (0 squares .. 7 shards), cells `size` across.
void hiveGrid(float sh, float size) {
    gHvSeg = min(int(floor(sh)), 6);
    float f = sh - float(gHvSeg);
    gHvF = smoothstep(0.0, 1.0, f);
    float wa, ha, oxa, yoa, ba, ja, wb, hb, oxb, yob, bb, jb;
    hiveKey(gHvSeg, wa, ha, oxa, yoa, ba, ja);
    hiveKey(gHvSeg + 1, wb, hb, oxb, yob, bb, jb);
    gHvW = mix(wa, wb, gHvF) * size;
    gHvH = mix(ha, hb, gHvF) * size;
    gHvOx = mix(oxa, oxb, gHvF);
    gHvYo = mix(yoa, yob, gHvF);
    gHvB = mix(ba, bb, gHvF);
    gHvJit = mix(ja, jb, gHvF);
    // The measures each stretch blends: squares 0, bricks 0 to 1, diamonds 1 to 2, hexagons 2, long
    // hexagons 2 to 3, triangles 3, random cells 3 to 4 (shards).
    gHvMA = gHvSeg <= 1 ? 0 : gHvSeg == 2 ? 1 : gHvSeg <= 4 ? 2 : 3;
    gHvMB = gHvSeg == 0 ? 0 : gHvSeg == 1 ? 1 : gHvSeg <= 3 ? 2 : gHvSeg <= 5 ? 3 : 4;
    // What a step of the measure is in screen heights (the cell's narrowest half is half of it).
    float lA = gHvMA == 0 ? min(gHvW, gHvH) : gHvMA == 1 ? gHvW / 1.4142 : gHvW;
    float lB = gHvMB == 0 ? min(gHvW, gHvH) : gHvMB == 1 ? gHvW / 1.4142 : gHvMB == 4 ? 0.5 * gHvW : gHvW;
    gHvL = mix(lA, lB, gHvF);
    // The most a measure can change for a move of one screen height (speed, 16 Nov 2026), a hair over.
    gHvLip = 1.001 * mix(hiveLip(gHvMA), hiveLip(gHvMB), gHvF);
}

// One cell's picture under a numbering regime (see the cells' note above).
vec3 hiveColour(int regime, ivec3 g, vec2 centre, vec2 l, float size, float wall) {
    ivec3 id = hiveHashId(g, regime);
    // Churn: noise read round a circle in its own space, at the cell's own whole number of turns
    // per loop and its own start, pushes the read about, held inside the wall.
    float pace = 1.0 + floor(hiveHash(id.xy + ivec2(0, 977 * id.z), 92u) * 5.0);
    float a = kTurn * (pace * uPhase / kHiveLoop + hiveHash(id.xy + ivec2(0, 977 * id.z), 93u));
    vec2 round_ = 1.5 * vec2(cos(a), sin(a));
    vec2 q = l / size * 3.0 + vec2(17.0 * float(id.x), 31.0 * float(id.y + 977 * id.z));
    vec2 noise = vec2(0.67 * hiveNoise(q + round_, 94u) + 0.33 * hiveNoise(2.0 * q - round_, 95u),
                      0.67 * hiveNoise(q - round_.yx, 96u) + 0.33 * hiveNoise(2.0 * q + round_.yx, 97u)) - 0.5;
    vec2 read = l + uKnob.z * size * noise;
    float pixel = 1.0 / (1080.0 * min(uPixelScale, 1.0));  // a real pixel, in screen heights, on pictures under 1080 lines
    float margin = 0.5 * pixel;
    // How far the read is inside: by the cell's own measure on the even grids, blended (by w) toward
    // the seeds round it once corners grow in or the seeds are shaken. Only whether it is inside by
    // the margin matters unless it is not. The seeds' part is at least the pixel's own wall distance
    // less the most the churn can bring the read nearer the edge (gHvLip, the shape's steepest): when
    // the blend with that already says inside, the seeds are not searched, and nothing changes (16
    // Nov 2026; at every w since 19 Nov 2026).
    float nr = hiveNorm(read);
    float inside = (0.5 - nr) * gHvL;
    float w = max(smoothstep(0.0, 0.2, gHvB), smoothstep(0.0, 0.1, gHvJit));
    if (w > 0.0) {
        float sure = mix(inside, wall - gHvLip * gHvL * length(read - l), w);
        inside = sure > margin ? sure : hiveInsideRead(read, g, centre, l, inside, nr, w);
    }
    if (inside < margin) {
        // Pulled back along the line from the centre until it is inside again.
        float out_ = 0.5 * gHvL - inside;
        read *= max(0.0, (0.5 * gHvL - margin) / max(out_, 1e-5));
    }
    // Shuffle: this step's source and the last one's, slid and turned between over 0.4 s.
    float n = floor(uPhase / kHiveSwap);
    float into = clamp((uPhase - n * kHiveSwap) / kHiveSlide, 0.0, 1.0);
    into = into * into * (3.0 - 2.0 * into);
    float angleNow, angleWas;
    ivec3 now = hiveSource(g, n, angleNow, regime), was = hiveSource(g, n - 1.0, angleWas, regime);
    vec2 from = mix(hiveSeed(was), hiveSeed(now), into);
    float angle = mix(angleWas, angleNow, into);
    // Turn the shorter way round.
    if (abs(angleNow - angleWas) > kHalfTurn) angle = mix(angleWas, angleNow + (angleNow < angleWas ? kTurn : -kTurn), into);
    return mirrored(toUV(from + turn(read, angle)));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float sh = clamp(uKnob.y * 8.0 - 0.5, 0.0, 7.0);
    if (sh <= 0.0) return hiveOld(uv, false);  // pure squares (speed, 19 Nov 2026)
    if (sh == 3.0) return hiveOld(uv, true);   // pure hexagons
    float size = mix(0.02, 0.25, uKnob.x * uKnob.x);
    hiveGrid(sh, size);
    vec2 p = toPlane(uv);
    float wall;
    ivec3 g = hiveNearest(p, wall);
    vec2 centre = hiveSeed(g);
    vec2 l = p - centre;
    // Square-style numbers up to diamonds, hexagon-style from hexagons, cross-faded between.
    float hexStyle = gHvSeg >= 3 ? 1.0 : gHvSeg == 2 ? gHvF : 0.0;
    vec3 c = hexStyle < 1.0 ? hiveColour(0, g, centre, l, size, wall) : vec3(0.0);
    if (hexStyle > 0.0) c = mix(c, hiveColour(1, g, centre, l, size, wall), hexStyle);
    float pixel = 1.0 / (1080.0 * min(uPixelScale, 1.0));
    // The wall: a pixel wide at half strength (a real pixel on small pictures, so it is a line, not dots).
    c *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, pixel, wall));
    // Wall, knob 6 (effect upgrades, train 4, 12 Nov 2026): nothing at its middle. To the right the
    // wall thickens to up to a sixth of the cell and goes black; to the left it thickens the same and
    // lights up with the cell's own colour (the picture at the cell's middle, lifted), a lit comb.
    float wallKnob = (uKnob2.x - 0.5) * 2.0;
    if (abs(wallKnob) > 1e-4) {
        float width = abs(wallKnob) * size / 6.0;
        float thick = 1.0 - smoothstep(0.0, width, wall);
        if (wallKnob > 0.0) c *= 1.0 - 0.9 * thick;
        else c = mix(c, mirrored(toUV(centre)) * 1.6 + 0.04, thick);
    }
    return fadeIn(base, c, uAmount);
}

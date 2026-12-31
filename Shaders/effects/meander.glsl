// Meander (one line): the whole picture redrawn with one single line that winds through every
// part of the screen and never crosses itself. The line swells fat where the picture is dark and
// thins to a hairline where it is light, so the picture shows through the line's thickness, as
// in an engraving.
// (1) The path is a space-filling curve over a grid of square cells: Hilbert's, Moore's closed
//     loop, or Peano's zigzag (the textbook digit-by-digit maps between a cell's place along the
//     curve and its place on the grid, in whole numbers). Each pixel finds its cell, the cell's
//     place along the line, and the cells before and after it on the line.
// (2) In its cell the line runs from the middle of the edge it came in by to the middle of the
//     edge it leaves by: straight, or a quarter circle round the corner they share. Every piece
//     meets the next square-on at an edge's middle, so the whole line is smooth.
// (3) The line's width follows the picture's darkness, read for the cell and its two neighbours
//     on the line and eased along the line, so it swells smoothly through the cells with no step.
// (4) Lit dashes run along the line, through every turn, and never meet a dead end.
// The spacing knob steps through four cell sizes, cross-fading between two; Hilbert's and
// Moore's grids nest, so a cell splits into four turns of a finer line.
// Knobs set A (15 Nov 2026; docs/design/effects-knobs-set-a.md): six cell sizes (48 and 96 pixels
// added), and between two of them on Hilbert's or Moore's curve the line bends from one into the
// other (meanderSplit) instead of cross-fading: each bend splits into four smaller bends as the
// knob turns left. Three more curves: rows snaking back and forth, a square spiral in to the
// middle, and a double spiral that winds in and back out between its own turns. Those three and
// Peano's do not nest at twice the size (a finer one does not sit inside the coarser), so between
// two sizes they still cross-fade, over the whole step.
// Knob A spacing, B swell, C ink (the picture's own colours to black ink on pale paper),
// D travel (the clock). The fifth control picks the curve. 13 reads a pixel, 25 in a cross-fade.
// Thauma's own maths.

// Hilbert's curve on a grid of side n (a power of two): the place d along it to the cell, and
// back. It starts at (0, 0) and ends at (n - 1, 0).
ivec2 meanderHilbertCell(int n, int d) {
    int x = 0, y = 0, t = d;
    for (int s = 1; s < n; s *= 2) {
        int rx = 1 & (t / 2), ry = 1 & (t ^ rx);
        if (ry == 0) {
            if (rx == 1) { x = s - 1 - x; y = s - 1 - y; }
            int k = x; x = y; y = k;
        }
        x += s * rx; y += s * ry; t /= 4;
    }
    return ivec2(x, y);
}
int meanderHilbertPlace(int n, ivec2 c) {
    int x = c.x, y = c.y, d = 0;
    for (int s = n / 2; s > 0; s /= 2) {
        int rx = (x & s) > 0 ? 1 : 0, ry = (y & s) > 0 ? 1 : 0;
        d += s * s * ((3 * rx) ^ ry);
        x &= s - 1; y &= s - 1;
        if (ry == 0) {
            if (rx == 1) { x = s - 1 - x; y = s - 1 - y; }
            int k = x; x = y; y = k;
        }
    }
    return d;
}

// Moore's loop on a grid of side n: four Hilbert curves of side n / 2, turned so the line goes
// up the left half and down the right, and its two ends meet side by side on the bottom row.
int meanderMoorePlace(int n, ivec2 c) {
    int h = n / 2;
    bool left = c.x < h, top = c.y >= h;
    int q = left ? (top ? 1 : 0) : (top ? 2 : 3);
    int lx = c.x % h, ly = c.y % h;
    return q * h * h + meanderHilbertPlace(h, left ? ivec2(ly, h - 1 - lx) : ivec2(h - 1 - ly, lx));
}
ivec2 meanderMooreCell(int n, int d) {
    int h = n / 2, q = d / (h * h);
    ivec2 c = meanderHilbertCell(h, d % (h * h));
    ivec2 l = q < 2 ? ivec2(h - 1 - c.y, c.x) : ivec2(c.y, h - 1 - c.x);
    return l + (q == 0 ? ivec2(0, 0) : q == 1 ? ivec2(0, h) : q == 2 ? ivec2(h, h) : ivec2(h, 0));
}

// Peano's zigzag on a grid of side 3^levels: d is read as pairs of base-3 digits, the first of
// each pair for x and the second for y, each turned about (2 - digit) when the digits before it
// for the other axis add up odd. It starts at (0, 0), ends at the far corner, and runs up and
// down the columns in threes.
ivec2 meanderPeanoCell(int levels, int d) {
    int x = 0, y = 0, even = 0, odd = 0, p9 = 1;
    for (int i = 1; i < levels; ++i) p9 *= 9;
    for (int i = 0; i < levels; ++i) {
        int pair = (d / p9) % 9, ta = pair / 3, tb = pair % 3;
        x = x * 3 + ((even & 1) == 1 ? 2 - ta : ta);
        odd += ta;
        y = y * 3 + ((odd & 1) == 1 ? 2 - tb : tb);
        even += tb;
        p9 /= 9;
    }
    return ivec2(x, y);
}
int meanderPeanoPlace(int levels, ivec2 c) {
    int d = 0, even = 0, odd = 0, p3 = 1;
    for (int i = 1; i < levels; ++i) p3 *= 3;
    for (int i = 0; i < levels; ++i) {
        int xi = (c.x / p3) % 3, yi = (c.y / p3) % 3;
        int ta = (even & 1) == 1 ? 2 - xi : xi;
        odd += ta;
        int tb = (odd & 1) == 1 ? 2 - yi : yi;
        even += tb;
        d = d * 9 + 3 * ta + tb;
        p3 /= 3;
    }
    return d;
}

// Knobs set A (15 Nov 2026). Snake rows on a grid of side n: along the first row, back along the
// next, and so on up.
int meanderSnakePlace(int n, ivec2 c) { return c.y * n + ((c.y & 1) == 0 ? c.x : n - 1 - c.x); }
ivec2 meanderSnakeCell(int n, int d) {
    int y = d / n, x = d - y * n;
    return ivec2((y & 1) == 0 ? x : n - 1 - x, y);
}

// A square spiral on a grid of side m, from the corner (0, 0) in to the middle, ring by ring: along
// the ring's first row, up its far side, back along its last row and down its near side, then a
// step in to the next ring. Ring r (0 the outside) has side m - 2r and m^2 - (m - 2r)^2 cells
// before it.
int meanderRingBefore(int m, int r) { int s = m - 2 * r; return m * m - s * s; }
int meanderSpiralPlace(int m, ivec2 c) {
    int r = min(min(c.x, c.y), min(m - 1 - c.x, m - 1 - c.y));
    int s = m - 2 * r, x = c.x - r, y = c.y - r, q;
    if (y == 0) q = x;
    else if (x == s - 1) q = s - 1 + y;
    else if (y == s - 1) q = 3 * s - 3 - x;
    else q = 4 * s - 4 - y;
    return meanderRingBefore(m, r) + q;
}
ivec2 meanderSpiralCell(int m, int d) {
    int top = (m - 1) / 2;
    int r = clamp(int(floor(0.5 * (float(m) - sqrt(float(m * m - d))))), 0, top);
    if (meanderRingBefore(m, r) > d) --r;
    else if (r < top && meanderRingBefore(m, r + 1) <= d) ++r;
    int s = m - 2 * r, q = d - meanderRingBefore(m, r);
    ivec2 l = q < s ? ivec2(q, 0) : q < 2 * s - 1 ? ivec2(s - 1, q - s + 1) : q < 3 * s - 2 ? ivec2(3 * s - 3 - q, s - 1) : ivec2(0, 4 * s - 4 - q);
    return l + ivec2(r);
}

// A double spiral on a grid of side 2m: the square spiral above on blocks of 2 x 2 cells, walked as
// a lane two cells wide. The line goes in along the lane's inner side (the side the spiral turns
// toward), turns round in the middle block and comes back out along the outer side, so it starts
// and ends side by side at the outside corner. Straight on, each side has two cells of a block; at a
// turn the inner side has one and the outer three. Gives the cell's place along the line and the
// steps to the cells before and after it.
void meanderDoublePath(int m, ivec2 c, out int d, out vec2 dIn, out vec2 dOut) {
    ivec2 blk = c / 2;
    vec2 e = vec2(c - 2 * blk) - 0.5;  // the cell's corner of its block, each way -0.5 or 0.5
    int last = m * m - 1;
    int b = meanderSpiralPlace(m, blk);
    int r = min(min(blk.x, blk.y), min(m - 1 - blk.x, m - 1 - blk.y));
    int s = m - 2 * r, q = b - meanderRingBefore(m, r);
    int turnsBefore = 4 * r + int(q > s - 1) + int(q > 2 * s - 2) + int(q > 3 * s - 3);
    bool bend = b != last && (q == s - 1 || q == 2 * s - 2 || q == 3 * s - 3 || q == 4 * s - 5);
    vec2 toNext = b < last ? vec2(meanderSpiralCell(m, b + 1) - blk) : vec2(0.0);
    vec2 fromPrev = b > 0 ? vec2(blk - meanderSpiralCell(m, b - 1)) : toNext;
    vec2 inner = vec2(-fromPrev.y, fromPrev.x);  // the way the spiral turns
    float pa = dot(e, fromPrev), pi = dot(e, inner);
    int turns = 2 * m - 2, goingIn = 2 * m * m - turns;
    if (pi > 0.0 && !(bend && pa > 0.0)) {  // the lane going in
        d = 2 * b - turnsBefore + (pa > 0.0 ? 1 : 0);
        dIn = -fromPrev;
        dOut = bend ? toNext : (b == last && pa > 0.0) ? -inner : fromPrev;
    } else {  // the lane coming back out
        int after = 2 * (last - b) + (turns - turnsBefore - int(bend));
        d = goingIn + after + (bend ? (pi > 0.0 ? 0 : pa > 0.0 ? 1 : 2) : (pa > 0.0 ? 0 : 1));
        if (bend) { dIn = pa > 0.0 ? toNext : fromPrev; dOut = pi > 0.0 ? -toNext : -fromPrev; }
        else if (b == last) { dIn = pa > 0.0 ? inner : fromPrev; dOut = -fromPrev; }
        else { dIn = fromPrev; dOut = -fromPrev; }
    }
}

// How dark the picture is over a cell (0 light, 1 black, as the eye sees it): four reads round
// the cell's middle. `middle` and `side` are in 1080-line pixels.
float meanderDark(vec2 middle, float side, vec2 frame) {
    vec2 o = vec2(0.25 * side);
    vec3 sum = texture(uPicture, clamp((middle + o) / frame, 0.0, 1.0)).rgb +
               texture(uPicture, clamp((middle - o) / frame, 0.0, 1.0)).rgb +
               texture(uPicture, clamp((middle + vec2(o.x, -o.y)) / frame, 0.0, 1.0)).rgb +
               texture(uPicture, clamp((middle + vec2(-o.x, o.y)) / frame, 0.0, 1.0)).rgb;
    return 1.0 - sqrt(clamp(lum(0.25 * sum), 0.0, 1.0));
}

// The picture drawn as the line at one spacing: `level` 0 to 5 (cells of 3, 6, 12, 24, 48 or 96
// pixels of a 1080-line picture; 48 and 96 since knobs set A).
vec3 meanderDraw(vec3 base, vec2 at, vec2 frame, int level, int curve, float aa) {
    float side = 3.0 * float(1 << level);
    float longest = max(frame.x, frame.y);

    // (1) The grid: a square at least as big as the frame, centred on it.
    int n = 1, levels = 0;
    if (curve < 2) {
        int m = 0;
        for (int i = 0; i < 13 && 3.0 * float(1 << m) < longest; ++i) ++m;
        levels = max(m - level, 1);
        n = 1 << levels;
    } else if (curve == 2) {
        for (int i = 0; i < 8 && float(n) * side < longest; ++i) { n *= 3; ++levels; }
        if (levels == 0) { n = 3; levels = 1; }
    } else {
        n = 2 * max(int(ceil(0.5 * longest / side)), 1);  // even, for the double spiral's blocks
    }
    vec2 corner = 0.5 * (frame - float(n) * side);
    vec2 g = (at - corner) / side;
    ivec2 cell = clamp(ivec2(floor(g)), ivec2(0), ivec2(n - 1));
    vec2 u = g - vec2(cell) - 0.5;  // the pixel's place in its cell, -0.5..0.5

    // Its place along the line, and the cells before and after it.
    int total = n * n;
    int d;
    bool hasPrev, hasNext;
    ivec2 prev, next;
    vec2 dIn, dOut;
    if (curve < 3) {
        d = curve == 0 ? meanderHilbertPlace(n, cell) : curve == 1 ? meanderMoorePlace(n, cell) : meanderPeanoPlace(levels, cell);
        hasPrev = curve == 1 || d > 0;
        hasNext = curve == 1 || d < total - 1;
        int dPrev = (d + total - 1) % total, dNext = (d + 1) % total;
        prev = curve == 0 ? meanderHilbertCell(n, dPrev) : curve == 1 ? meanderMooreCell(n, dPrev) : meanderPeanoCell(levels, dPrev);
        next = curve == 0 ? meanderHilbertCell(n, dNext) : curve == 1 ? meanderMooreCell(n, dNext) : meanderPeanoCell(levels, dNext);
        dIn = vec2(prev - cell);
        dOut = vec2(next - cell);
        if (!hasPrev) dIn = -dOut;  // at an end (always off the screen) the line runs straight out
        if (!hasNext) dOut = -dIn;
    } else {
        // Knobs set A: snake rows, the square spiral (its inner end shows: the line stops in the
        // middle cell) and the double spiral.
        if (curve == 5) meanderDoublePath(n / 2, cell, d, dIn, dOut);
        else {
            d = curve == 3 ? meanderSnakePlace(n, cell) : meanderSpiralPlace(n, cell);
            int dPrev = max(d - 1, 0), dNext = min(d + 1, total - 1);
            dIn = vec2((curve == 3 ? meanderSnakeCell(n, dPrev) : meanderSpiralCell(n, dPrev)) - cell);
            dOut = vec2((curve == 3 ? meanderSnakeCell(n, dNext) : meanderSpiralCell(n, dNext)) - cell);
        }
        hasPrev = d > 0;
        hasNext = d < total - 1;
        if (!hasPrev) dIn = -dOut;
        if (!hasNext) dOut = -dIn;
        prev = cell + ivec2(dIn);
        next = cell + ivec2(dOut);
    }

    // (2) The line in the cell, and how far along it the pixel is (0 where it comes in, 1 where it leaves).
    float dist, t;
    if (dot(dIn, dOut) < -0.5) {
        dist = abs(u.x * dOut.y - u.y * dOut.x);
        t = 0.5 + dot(u, dOut);
    } else {
        vec2 v = u - 0.5 * (dIn + dOut);
        dist = abs(length(v) - 0.5);
        t = atan(dot(v, -dIn), dot(v, -dOut)) / (0.25 * kTurn);
    }
    t = clamp(t, 0.0, 1.0);
    float away = dist * side;  // from the line's middle, pixels

    // (3) Darkness, eased along the line.
    float kHere = meanderDark(corner + (vec2(cell) + 0.5) * side, side, frame);
    float kPrev = hasPrev ? meanderDark(corner + (vec2(prev) + 0.5) * side, side, frame) : kHere;
    float kNext = hasNext ? meanderDark(corner + (vec2(next) + 0.5) * side, side, frame) : kHere;
    float kt = t < 0.5 ? mix(0.5 * (kPrev + kHere), kHere, 2.0 * t) : mix(kHere, 0.5 * (kHere + kNext), 2.0 * t - 1.0);
    float ks = smoothstep(0.05, 0.95, kt);
    float swell = uKnob.y;
    // Knob 6 Line Weight (effect upgrades train F, 13 Nov 2026): the line half as heavy at the left,
    // twice at the right, as it was in the middle (the solid shadow fill is not scaled).
    float weight = exp2((uKnob2.x - 0.5) * 2.0);
    float w = max(0.6, 0.5 * side * weight * mix(0.3, mix(0.06, 1.0, ks), swell));  // the line's half width
    // A deep shadow is solid. A turn's outer corner is further from the line than half a cell,
    // so there the line grows on until it fills its own cell (it is never drawn outside it).
    w += 0.45 * side * smoothstep(0.85, 0.97, swell * ks);
    float cover = 1.0 - smoothstep(w - aa, w + aa, away);

    float ink = uKnob.z;
    vec3 lineColour = base * 0.5;
    // Colour (knob 7) and Hue Shift (knob 8), knobs set A (15 Nov 2026): the line's colours, before
    // Ink takes them toward black. Colour toward the right gives the line one hue (amber, turned by
    // Hue Shift), keeping its light; toward the left the picture's colours made up to three times as
    // vivid. Hue Shift turns the line's colours half a turn either way. The picture's colours in the
    // middle of both, as before.
    if (abs(uKnob2.y - 0.5) > 1e-4 || abs(uKnob2.z - 0.5) > 1e-4) {
        vec3 lab = linearToLab(lineColour);
        float c = (uKnob2.y - 0.5) * 2.0;
        if (c > 0.0) lab.yz = mix(lab.yz, 0.14 * vec2(cos(1.1), sin(1.1)), c);
        else lab.yz *= 1.0 - 2.0 * c;
        lab.yz = turn(lab.yz, (uKnob2.z - 0.5) * kTurn);
        lineColour = labToLinear(lab);
    }
    vec3 inkColour = mix(lineColour, vec3(0.015, 0.015, 0.02), ink);
    vec3 paper = mix(base, vec3(0.92, 0.91, 0.86), 0.9 * ink);
    vec3 col = mix(paper, inkColour, cover);

    // (4) Dashes of light along the line: 64 cells to a segment, a dash a quarter of one long in
    // a little over half the segments. A turn of the clock carries them 16384 cells (256 whole
    // segments), so the wrap changes nothing.
    float beadsOn = smoothstep(0.0, 0.08, uKnob.w);
    if (beadsOn > 0.0) {
        float x = float(d % 16384) + t - 16384.0 * uPhase;
        if (x < 0.0) x += 16384.0;
        int seg = int(floor(x / 64.0)) & 255;
        float r = x / 64.0 - floor(x / 64.0);
        if (cellRandom(ivec2(seg, 0), 977u) < 0.55) {
            float s = r - 0.75 * cellRandom(ivec2(seg, 1), 977u);
            if (s >= 0.0 && s <= 0.25) {
                float bead = smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.2, 0.25, s));  // a fading tail, a bright head
                float cw = max(0.6, 0.4 * w);  // a thread down the line's middle
                float core = 1.0 - smoothstep(cw - aa, cw + aa, away);
                vec3 beadColour = mix(min(base * 1.8 + 0.06, vec3(1.5)), vec3(1.0, 0.78, 0.4), ink);
                col = mix(col, beadColour, cover * core * bead * 0.75 * beadsOn);
            }
        }
    }
    return col;
}

// Knobs set A (15 Nov 2026). A point along the line in its cell (side 1, middle at 0): s 0 where it
// comes in, 1 where it leaves, on the same straight piece or quarter circle meanderDraw draws.
vec2 meanderAlong(vec2 dIn, vec2 dOut, float s) {
    if (dot(dIn, dOut) < -0.5) return (s - 0.5) * dOut;
    float a = s * 0.25 * kTurn;
    return 0.5 * (dIn + dOut) - 0.5 * (cos(a) * dOut + sin(a) * dIn);
}

// How bright a dash of light is at x cells along the line (the dashes of meanderDraw step 4).
float meanderBead(float x) {
    if (x < 0.0) x += 16384.0;
    int seg = int(floor(x / 64.0)) & 255;
    float r = x / 64.0 - floor(x / 64.0);
    if (cellRandom(ivec2(seg, 0), 977u) >= 0.55) return 0.0;
    float s = r - 0.75 * cellRandom(ivec2(seg, 1), 977u);
    if (s < 0.0 || s > 0.25) return 0.0;
    return smoothstep(0.0, 0.2, s) * (1.0 - smoothstep(0.2, 0.25, s));
}

// Knobs set A (15 Nov 2026): the line between spacing `fine` and the next one up, on Hilbert's or
// Moore's curve, `f` of the way (0 the finer line, 1 the coarser). The grids nest: the finer line
// walks the four small cells inside each big cell one after another, in the big cells' order. So
// each point of the finer line, `p` cells along it, has a partner on the coarser line p / 4 cells
// along, in the same big cell, and the line drawn is every point slid `f` of the way to its
// partner: as f falls, each bend of the coarse line buds and splits into four smaller bends. The
// finer line is taken at two points a cell (a quarter and three quarters along) joined by straight
// pieces, so a quarter circle is four chords (under 2 pixels off at the biggest step). A pixel
// draws the piece of line through its big cell and the joins to the big cells either side, as
// meanderDraw draws only its own cell. Darkness is read for the six small and three big cells the
// pieces use and eased along the line as before; the dashes of light cross-fade between the two
// spacings. 37 reads a pixel.
vec3 meanderSplit(vec3 base, vec2 at, vec2 frame, int fine, int curve, float f, float aa) {
    float longest = max(frame.x, frame.y);
    int m = 0;
    for (int i = 0; i < 13 && 3.0 * float(1 << m) < longest; ++i) ++m;
    int levelsF = max(m - fine, 1), levelsC = max(m - fine - 1, 1);
    float sideF = 3.0 * float(1 << fine), sideC = 2.0 * sideF;
    int nC = 1 << levelsC, nF = 1 << levelsF;
    vec2 corner = 0.5 * (frame - float(nC) * sideC);
    ivec2 cell = clamp(ivec2(floor((at - corner) / sideC)), ivec2(0), ivec2(nC - 1));
    int totalC = nC * nC, totalF = nF * nF;
    int dC = curve == 0 ? meanderHilbertPlace(nC, cell) : meanderMoorePlace(nC, cell);
    // Grids that do not nest (a picture wider than about 40 to 1) and Hilbert's two ends (off the
    // screen) cross-fade as before.
    if (levelsF != levelsC + 1 || (curve == 0 && (dC < 2 || dC > totalC - 3)))
        return mix(meanderDraw(base, at, frame, fine, curve, aa), meanderDraw(base, at, frame, fine + 1, curve, aa), f);

    // The big cells from two before this one to two after, and the small cells from two before its
    // first to two after its last.
    ivec2 cc[5];
    float kc[5];
    for (int i = 0; i < 5; ++i) {
        int dd = (dC - 2 + i + totalC) % totalC;
        cc[i] = curve == 0 ? meanderHilbertCell(nC, dd) : meanderMooreCell(nC, dd);
        kc[i] = 0.0;
    }
    for (int i = 1; i < 4; ++i) kc[i] = meanderDark(corner + (vec2(cc[i]) + 0.5) * sideC, sideC, frame);
    int dF0 = 4 * dC - 2;
    ivec2 fc[8];
    float kf[8];
    for (int i = 0; i < 8; ++i) {
        int dd = (dF0 + i + totalF) % totalF;
        fc[i] = curve == 0 ? meanderHilbertCell(nF, dd) : meanderMooreCell(nF, dd);
        kf[i] = 0.0;
    }
    for (int i = 1; i < 7; ++i) kf[i] = meanderDark(corner + (vec2(fc[i]) + 0.5) * sideF, sideF, frame);

    // Ten points: the last of the small cell before this big cell's first, two in each of its four,
    // and the first of the one after its last. Point j is 1.75 + j / 2 small cells along from dF0.
    vec2 pts[10];
    float ks[10];
    for (int j = 0; j < 10; ++j) {
        int i = (j + 3) / 2;
        float t = (j & 1) == 1 ? 0.25 : 0.75;
        vec2 pF = corner + (vec2(fc[i]) + 0.5 + meanderAlong(vec2(fc[i - 1] - fc[i]), vec2(fc[i + 1] - fc[i]), t)) * sideF;
        float kF = t < 0.5 ? mix(0.5 * (kf[i - 1] + kf[i]), kf[i], 2.0 * t) : mix(kf[i], 0.5 * (kf[i] + kf[i + 1]), 2.0 * t - 1.0);
        float pc = (6.0 + float(i) + t) * 0.25;  // its partner's place, in big cells from dC - 2
        int ci = int(pc);
        float s = pc - float(ci);
        vec2 pC = corner + (vec2(cc[ci]) + 0.5 + meanderAlong(vec2(cc[ci - 1] - cc[ci]), vec2(cc[ci + 1] - cc[ci]), s)) * sideC;
        float kC = s < 0.5 ? mix(0.5 * (kc[ci - 1] + kc[ci]), kc[ci], 2.0 * s) : mix(kc[ci], 0.5 * (kc[ci] + kc[ci + 1]), 2.0 * s - 1.0);
        pts[j] = mix(pF, pC, f);
        ks[j] = mix(kF, kC, f);
    }

    // Each piece's cover, with its own width (meanderDraw step 3); the most covering piece wins.
    float side = mix(sideF, sideC, f);
    float swell = uKnob.y;
    float weight = exp2((uKnob2.x - 0.5) * 2.0);
    float cover = 0.0, w = 0.6, along = 1.75;
    for (int j = 0; j < 9; ++j) {
        vec2 ab = pts[j + 1] - pts[j];
        float h = clamp(dot(at - pts[j], ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
        float away = length(at - pts[j] - h * ab);
        float ksj = smoothstep(0.05, 0.95, mix(ks[j], ks[j + 1], h));
        float wj = max(0.6, 0.5 * side * weight * mix(0.3, mix(0.06, 1.0, ksj), swell));
        wj += 0.45 * side * smoothstep(0.85, 0.97, swell * ksj);
        float cj = 1.0 - smoothstep(wj - aa, wj + aa, away);
        if (cj > cover || j == 0) { cover = cj; w = wj; along = 1.75 + 0.5 * (float(j) + h); }
    }
    // The core of the line, for the dashes: the same piece's distance.
    float awayCore = 1e9;
    for (int j = 0; j < 9; ++j) {
        vec2 ab = pts[j + 1] - pts[j];
        float h = clamp(dot(at - pts[j], ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
        awayCore = min(awayCore, length(at - pts[j] - h * ab));
    }

    float ink = uKnob.z;
    vec3 lineColour = base * 0.5;
    if (abs(uKnob2.y - 0.5) > 1e-4 || abs(uKnob2.z - 0.5) > 1e-4) {  // as meanderDraw
        vec3 lab = linearToLab(lineColour);
        float c = (uKnob2.y - 0.5) * 2.0;
        if (c > 0.0) lab.yz = mix(lab.yz, 0.14 * vec2(cos(1.1), sin(1.1)), c);
        else lab.yz *= 1.0 - 2.0 * c;
        lab.yz = turn(lab.yz, (uKnob2.z - 0.5) * kTurn);
        lineColour = labToLinear(lab);
    }
    vec3 inkColour = mix(lineColour, vec3(0.015, 0.015, 0.02), ink);
    vec3 paper = mix(base, vec3(0.92, 0.91, 0.86), 0.9 * ink);
    vec3 col = mix(paper, inkColour, cover);

    float beadsOn = smoothstep(0.0, 0.08, uKnob.w);
    if (beadsOn > 0.0) {
        float xF = float((dF0 + 16384) % 16384) + along - 16384.0 * uPhase;
        float xC = float(dC % 16384) - 0.5 + 0.25 * along - 16384.0 * uPhase;
        float bead = mix(meanderBead(xF), meanderBead(xC), f);
        if (bead > 0.0) {
            float cw = max(0.6, 0.4 * w);
            float core = 1.0 - smoothstep(cw - aa, cw + aa, awayCore);
            vec3 beadColour = mix(min(base * 1.8 + 0.06, vec3(1.5)), vec3(1.0, 0.78, 0.4), ink);
            col = mix(col, beadColour, cover * core * bead * 0.75 * beadsOn);
        }
    }
    return col;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    if (uAmount <= 0.0) return base;
    vec2 frame = vec2(1080.0 * uAspect, 1080.0);  // the picture, in 1080-line pixels
    vec2 at = uv * frame;
    float aa = 0.7 / max(uPixelScale, 0.1);       // one screen pixel's softness
    // Knobs set A (15 Nov 2026): six curves (three were Hilbert's, Moore's and Peano's; snake rows,
    // the square spiral and the double spiral added at the end), and six spacings, one at each fifth
    // of the knob, the line bending from one into the next between them. An older look's places move
    // to the same curve and spacing (look format 19, src/knob_ranges.cpp).
    // The knob's order, left to right: Hilbert, Peano, snake rows, Moore, spiral, double spiral, so
    // a fresh Meander (the fifth control starts at 0.5) still opens on Moore's loop, as it did
    // (reader's look). The numbers below stay 0 Hilbert, 1 Moore, 2 Peano, 3 snake rows, 4 spiral,
    // 5 double spiral.
    const int kMeanderCurveOrder[6] = int[6](0, 2, 3, 1, 4, 5);
    int curve = kMeanderCurveOrder[int(clamp(floor(uDetail * 6.0), 0.0, 5.0))];
    float lv = clamp(uKnob.x * 5.0, 0.0, 5.0);
    float l0 = min(floor(lv), 4.0);
    float f = lv - l0;  // of the way to the coarser spacing
    int fine = int(l0);
    vec3 col;
    if (f <= 0.001) col = meanderDraw(base, at, frame, fine, curve, aa);
    else if (f >= 0.999) col = meanderDraw(base, at, frame, fine + 1, curve, aa);
    else if (curve < 2) col = meanderSplit(base, at, frame, fine, curve, f, aa);
    else col = mix(meanderDraw(base, at, frame, fine, curve, aa), meanderDraw(base, at, frame, fine + 1, curve, aa), f);  // f is already eased (format 19 keeps the old cross-fade's share)
    return fadeIn(base, col, uAmount);
}

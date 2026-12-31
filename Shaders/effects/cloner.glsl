// Cloner (whole copies of the picture laid out in a pattern): 2 to 64 copies of the whole frame,
// each keeping the picture's shape, set out as a grid, a row, a diagonal, a circle, a spiral or a
// random scatter on black. Copy 1 lies on top and each later copy under the ones before it, so
// overlapping copies stack like cards. Step by step from copy 1 to the last, each copy can be a
// little smaller or bigger, turned a little more, its colour turned a little further round the
// colour wheel, and a little older in time, so a row of copies can shrink away, fan out, run
// through a rainbow or replay the last seconds one after another. Black between copies leaves
// room for a feedback loop to fill.
// Every pixel works out which copies could reach it (a grid's cells round it, a row's or a
// circle's places either side of it) and skips the rest with one test each; the copies left are
// tested against a circle round each (sums only, no reads), and only the ones that cover the
// pixel are read, front to back, stopping once they cover it wholly, so a pixel mostly reads one
// copy and two where edges meet. A spiral and a scatter test every copy's circle, which is cheap.
// Knob A layout: grid, row, diagonal, circle, spiral or scatter (uChoice.x).
// Knob B count: 2, 3, 4, 5, 6, 8, 9, 10, 12, 15, 16, 20, 24, 32, 48 or 64 copies (uChoice.y). The
// grid picks its columns from a table (15 is 5 across and 3 down) and centres a short last row.
// Knob C spread: how big the pattern is, from a small cluster in the middle to past the frame's
// edges (a circle or spiral past its top and bottom). The copies' size follows, so they keep
// their gaps.
// Knob D drift: the clock, uPhase (one whole turn of each pattern per turn of the clock, so the
// wrap never jumps). The grid's copies sway round little circles in a wave across it (the sway
// grows over the knob's first third, so zero is an exact grid), a row and a diagonal slide along
// themselves and come round again, fading out at one end and in at the other, a circle and a
// spiral turn, and a scatter glides to a fresh random layout four times a turn; zero holds it.
// The fifth control, Copy Size: each copy against its place, from a quarter (wide gaps) through
// 0.85 at the middle (thin gaps) to 1.8 (copies overlapping).
// Knob 6 step size: the middle keeps every copy alike; left, each copy is smaller than the one
// before, the last a quarter of the first; right, each is bigger, the last four times the first.
// Since knobs set A (15 Nov 2026; docs/design/effects-knobs-set-a.md) it is depth: each copy's
// place is drawn toward the middle by the same share as its size, as a copy further away would
// be, so at left the copies run off into the distance and at right they come toward you, and the
// nearest copy lies on top (copy 1 at left, the last at right). With depth every copy's circle is
// tested, as a spiral's are.
// Knob 7 step turn: the middle keeps them upright; either way each copy turns further than the
// one before, up to a quarter turn a step (for a few copies) and a whole turn across the set.
// Knob 8 step colour: from none to copies spread evenly round the whole colour wheel.
// Knob 9 step time: from every copy live to each copy up to half a second older than the one
// before (squared, so the low end is fine), never more than fifteen seconds back.
// It reads the picture history (uFast, uSlow) for copies older than now. The amount fades it in.
// Thauma's own maths.
const int kClonerMost = 64;
const int kClonerCounts[16] = int[16](2, 3, 4, 5, 6, 8, 9, 10, 12, 15, 16, 20, 24, 32, 48, 64);
const int kClonerColumns[16] = int[16](2, 3, 2, 3, 3, 4, 3, 5, 4, 5, 4, 5, 6, 8, 8, 8);
const float kClonerOldest = 15.0;      // seconds back at most: inside the slow ring's sixteen
const float kClonerAgeStep = 0.5;      // seconds between neighbours at knob 9's top
const float kClonerRerolls = 4.0;      // fresh scatter layouts a turn of the clock
const float kClonerSway = 0.18;        // the grid's sway, in copy half heights
const float kClonerRing = 0.42;        // the circle's radius at full spread, in frame heights

// The live picture at `q` (0..1 in the picture), read over `foot` (one screen pixel's span in
// the picture) so a small copy keeps thin lines whole instead of shimmering: one read while a
// pixel spans little more than a texel, a 2 x 2 spread of reads up to three, and beyond that a
// 3 x 3 spread over the fast ring's newest slice when it was taken this frame (the same picture
// at half size, so each read already holds four texels; good to about seven texels a pixel,
// a 64-copy grid at 1080p). Smaller still (a long row of tiny copies), fine lines may shimmer.
vec3 clonerLive(vec2 q, vec2 foot) {
    float texels = foot.y * float(textureSize(uPicture, 0).y);
    if (texels < 1.25) return texture(uPicture, q).rgb;
    int n = texels < 3.0 ? 2 : 3;
    bool half_ = n == 3 && uFastFilled > 0 && uFastSince <= 0.0;
    vec3 sum = vec3(0.0);
    for (int j = 0; j < 3; ++j) {
        if (j >= n) break;
        for (int k = 0; k < 3; ++k) {
            if (k >= n) break;
            vec2 at = q + ((vec2(float(k), float(j)) + 0.5) / float(n) - 0.5) * foot;
            sum += half_ ? historySlice(uFast, uFastSlices, uFastHead, at, 0) : texture(uPicture, at).rgb;
        }
    }
    return sum / float(n * n);
}

// A random place for copy `i` in scatter layout `seed`, -0.5..0.5 each way: one mix of bits,
// its two halves across and up.
vec2 clonerScatter(int i, float seed) {
    uint b = mixBits(uint(i) * 0x9e3779b9u + uint(seed) * 0x85ebca6bu + 0x51a7u);
    return vec2(float(b & 0xffffu), float(b >> 16)) / 65535.0 - 0.5;
}

// Whether copy `i` lies in the window of `width` places from `low` (0 to count - 1), counted
// round the `count`. Both sides of % stay at or above zero (the shader language leaves it
// undefined below).
bool clonerNear(int i, int low, int width, int count) {
    return width >= count || (i - low + count) % count < width;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int shape = clamp(uChoice.x, 0, 5);  // the layout ("layout" is a word the shader language keeps)
    int pick = clamp(uChoice.y, 0, 15);
    int count = kClonerCounts[pick];
    float last = float(max(count - 1, 1));
    vec2 frame = vec2(uAspect, 1.0);
    float diag = length(frame);
    float fill = mix(0.3, 1.3, uKnob.z);
    float phase = fract(uPhase);
    float size = uDetail < 0.5 ? mix(0.25, 0.85, uDetail * 2.0) : mix(0.85, 1.8, uDetail * 2.0 - 1.0);
    float grow = (uKnob2.x - 0.5) * 2.0;
    float twist = (uKnob2.y - 0.5) * 2.0;
    float growStep = 2.0 * grow / last;                   // each copy's size, as a power of two
    float growMost = exp2(max(2.0 * grow, 0.0));          // the biggest copy against copy 1
    float turnStep = twist * kTurn / float(max(count, 4));
    float ageStep = uKnob2.w * uKnob2.w * min(kClonerAgeStep, kClonerOldest / last);
    vec2 p = toPlane(uv);
    float px = 1.0 / float(textureSize(uPicture, 0).y);   // one screen pixel, in frame heights
    bool depth = abs(grow) > 1e-4;                       // knobs set A: step size moves the places too
    bool nearLast = grow > 1e-4;                         // the last copy is the nearest, so it lies on top

    // Each layout: copy 1's place, the step to the next, and which copies could reach this pixel
    // (copies outside that window are skipped with one test; `reach` is the farthest any copy's
    // corner lies from its middle, the biggest copy's).
    int low = 0, width = count;
    // A grid: the cells round this pixel, a cell wider for a short centred last row.
    int cols = kClonerColumns[pick];
    int rows = (count + cols - 1) / cols;
    float cellW = fill * uAspect / float(cols), cellH = fill / float(rows);
    float gridH = 0.5 * min(cellH, cellW / uAspect);
    float sway = min(uKnob.w * 3.0, 1.0);
    ivec2 cellLow = ivec2(0), cellHigh = ivec2(cols - 1, rows - 1);
    if (shape == 0) {
        float reach = gridH * (size * growMost * diag + sway * kClonerSway) + 2.0 * px;
        vec2 mid = 0.5 * vec2(float(cols - 1), float(rows - 1));
        cellLow = max(ivec2(floor(vec2((p.x - reach) / cellW + mid.x - 1.0, mid.y - (p.y + reach) / cellH))), ivec2(0));
        cellHigh = min(ivec2(ceil(vec2((p.x + reach) / cellW + mid.x + 1.0, mid.y - (p.y - reach) / cellH))), ivec2(cols - 1, rows - 1));
    }
    // A row and a diagonal: a line of `span` along `dir`, the copies `spacing` apart.
    vec2 dir = shape == 2 ? frame / diag : vec2(1.0, 0.0);
    float span = shape == 2 ? fill * diag : fill * uAspect;
    float spacing = span / float(count);
    float lineH = shape == 2 ? 0.5 * fill / float(count) : 0.5 * min(spacing / uAspect, fill);
    if (shape == 1 || shape == 2) {
        float reach = lineH * size * growMost * diag + 2.0 * px;
        float at = (dot(p, dir) - phase * span) / spacing + 0.5 * last;   // the place under the pixel
        float half_ = reach / spacing + 1.0;
        low = int(mod(floor(at - half_), float(count)));
        width = int(ceil(2.0 * half_)) + 1;
    }
    // A circle: copy 1 at the left, the rest clockwise; a spiral: copy 1 outside at the left,
    // the rest winding inward, more turns for more copies.
    float ring = kClonerRing * fill;
    float ringH = min(2.0 * ring * sin(kHalfTurn / float(count)) / (1.0 + uAspect), 0.55 * ring);
    float turns = 0.5 + 0.06 * float(count);
    float wind = shape == 3 ? kTurn / float(count) : kTurn * turns / last;
    float roundStart = kHalfTurn - kTurn * phase;
    vec2 roundNow = vec2(cos(roundStart), sin(roundStart));
    vec2 roundStep = vec2(cos(wind), -sin(wind));         // a step clockwise
    float armGap = 0.9 * ring / turns;
    if (shape == 3) {
        float reach = ringH * size * growMost * diag + 2.0 * px;
        float r = length(p);
        if (abs(r - ring) > reach) {
            width = 0;                                    // off the ring: no copy reaches here
        } else if (reach < 0.9 * ring) {
            float at = mod(roundStart - atan(p.y, p.x), kTurn) / wind;   // places round from copy 1
            float half_ = asin(reach / ring) / wind + 1.0;
            low = int(mod(floor(at - half_), float(count)));
            width = int(ceil(2.0 * half_)) + 1;
        }
    }
    if (depth) {                                         // places move with depth: no window
        low = 0;
        width = count;
        cellLow = ivec2(0);
        cellHigh = ivec2(cols - 1, rows - 1);
    }
    // A scatter: two random layouts and how far it has glided from one to the next.
    float roll = phase * kClonerRerolls;
    float seedA = mod(floor(roll), kClonerRerolls), seedB = mod(seedA + 1.0, kClonerRerolls);
    float glide = smoothstep(0.0, 1.0, fract(roll));
    float scatterH = fill * sqrt(0.15 / float(count));

    vec3 colour = vec3(0.0);
    float cover = 0.0;
    int col = 0, row = 0;
    for (int k = 0; k < kClonerMost; ++k) {
        if (k >= count) break;
        int i = k;
        int c0 = col, r0 = row;                          // this copy's cell, then on to the next
        if (++col == cols) { col = 0; ++row; }
        vec2 here = roundNow;
        roundNow = vec2(roundNow.x * roundStep.x - roundNow.y * roundStep.y, roundNow.x * roundStep.y + roundNow.y * roundStep.x);
        if (nearLast) {                                  // knobs set A: the last copy first, on top
            i = count - 1 - k;
            c0 = i % cols;
            r0 = i / cols;
            float around = roundStart - wind * float(i);
            here = vec2(cos(around), sin(around));
        }
        if (shape == 0 ? any(lessThan(ivec2(c0, r0), cellLow)) || any(greaterThan(ivec2(c0, r0), cellHigh))
                       : !clonerNear(i, low, width, count)) continue;
        float t = float(i) / last;
        vec2 centre;
        float h, weight = 1.0;
        if (shape == 0) {
            int inRow = r0 == rows - 1 ? count - r0 * cols : cols;
            centre = vec2((float(c0) + 0.5 * float(cols - inRow) - 0.5 * float(cols - 1)) * cellW,
                          (0.5 * float(rows - 1) - float(r0)) * cellH);
            float a = kTurn * (2.0 * phase - float(c0 + r0) / float(cols + rows));
            centre += sway * kClonerSway * gridH * vec2(cos(a), sin(a));
            h = gridH;
        } else if (shape <= 2) {
            float s = (float(i) - 0.5 * last) * spacing + phase * span;
            s = mod(s + 0.5 * span, span) - 0.5 * span;
            weight = clamp((0.5 * span - abs(s)) / (0.5 * spacing), 0.0, 1.0);
            centre = dir * s;
            h = lineH;
        } else if (shape == 3) {
            centre = ring * here;
            h = ringH;
        } else if (shape == 4) {
            float r = ring * (1.0 - 0.9 * t);
            centre = r * here;
            h = min(r * wind / (1.0 + uAspect), 0.5 * armGap);
        } else {
            h = scatterH;
            vec2 room = max(fill * frame - 2.0 * h * frame, vec2(0.0));
            centre = room * mix(clonerScatter(i, seedA), clonerScatter(i, seedB), glide);
        }
        h *= size * exp2(growStep * float(i));
        if (depth) centre *= exp2(growStep * float(i));  // knobs set A: further away, nearer the middle

        vec2 d = p - centre;
        float reach = h * diag + 2.0 * px;
        if (dot(d, d) >= reach * reach || weight <= 0.0) continue;
        // Into the copy: turned back by its own turn, then -1..1 across it.
        float turnAngle = turnStep * float(i);
        vec2 turnNow = vec2(cos(turnAngle), sin(turnAngle));
        vec2 local = vec2(d.x * turnNow.x + d.y * turnNow.y, d.y * turnNow.x - d.x * turnNow.y);
        vec2 halfSize = h * frame;
        vec2 q = local / halfSize;
        vec2 inside = (1.0 - abs(q)) * halfSize / px;   // pixels inside its edge
        float edge = min(inside.x, inside.y);
        if (edge <= -1.0) continue;
        float a = smoothstep(-1.0, 1.0, edge) * weight;
        vec2 at = clamp(0.5 + 0.5 * q, 0.0, 1.0);
        float age = min(float(i) * ageStep, kClonerOldest);
        vec3 c = age > 0.0 ? pastAny(at, age) : clonerLive(at, vec2(px / (2.0 * halfSize.x), px / (2.0 * h)));
        c = turnHue(c, uKnob2.z * kTurn * float(i) / float(count));
        colour += (1.0 - cover) * a * c;
        cover += (1.0 - cover) * a;
        if (cover > 0.998) break;
    }
    return fadeIn(base, colour, uAmount);
}

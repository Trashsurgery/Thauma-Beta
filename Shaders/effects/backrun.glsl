// Backrun (paint): the picture as dried watercolour on paper. The work is done in pigment density
// (how much light a wash takes away, -log of what it lets through), not in light.
// (1) The wash: the mean of the reads like the pixel over the brush's reach (so a wash stays
//     inside its own edge) is laid down in a few flat layers of pigment (3 to 5 over the whole
//     range), the lightest layer bare paper. The layers go by a colour's value (between its
//     lightness and its brightest channel), so a strong light colour stays clean, and the
//     colour's own part of the density is kept, so a pale wash of a strong colour stays coloured.
//     Darks stay whole and go back to near their own depth. A layer's edge is laid only where the
//     wash's slope makes it crisp: a flat wash keeps its own depth and a slow gradient (a pale
//     sky) stays one graded wash. The palest washes lift toward bare paper, keeping their hue.
//     Fixed, slow noise lets the pigment settle unevenly (more in thin washes: a little deeper or
//     thinner, and richer in the wash's own colour where deeper, never toward its opposite, so a
//     pale skin wash never goes green) and, where the wash changes, makes each layer's edge wander.
// (2) Rims: pigment pooled just inside the darker side where washes meet, a thin crisp line a few
//     pixels wide (about 3 to 5 at 1080 lines). Two kinds of meeting: a step in the picture (four
//     close reads see the lighter wash) and the edge between two layers of one wash (how far the
//     pixel is past the layer's edge, from the wash's slope, in pixels, with a short fade inward).
//     Runs work on the rims too, so they read on any picture with edges: water creeping back into
//     the drying edge swells a step's line into round lobes (fixed, slow noise) that bleed a little
//     over the edge into the lighter wash, never into a dark one. No reads of their own.
// (3) Runs: a few big blooms fixed to the screen, of mixed sizes. The water falls at a bloom's
//     middle and spreads only through that wash (a shade lighter or a little darker), never into
//     a clearly lighter one, so a bloom is whole, never a sliver at another shape's corner: paler
//     inside, with a dark wavy line of pigment along the front. Most open where a lighter wash
//     meets this one. Very pale and dark washes get none, so a dark shape stays whole and dark.
//     A bloom stays inside the frame, clear of its edge. Its reads slide smoothly with the
//     pixel, so grain in the picture evens out over a bloom and never makes the whole of it
//     flutter.
// (4) Paper: cold-press tooth fixed to the screen; pigment settles into it, most in thin washes.
// Grain in the picture: the reads that place edges are four-pixel means, each layer step is at
// least a twelfth of a layer wide, and a layer's line is drawn only where the wash's slope makes
// its place sure, so noise in the picture never makes an edge sparkle.
// Knob A wash, B rims, C runs (the blooms and the rims' lobes), D paper. The fifth control is the
// brush size (the washes' reach, the rims' width and the blooms' size). No clock: nothing moves
// but the picture. Every threshold is a smooth step, so a moving edge glides. Twelve reads a
// pixel, and four more inside a bloom.
// Thauma's own maths.

const vec3 kBackrunWhite = vec3(0.93, 0.92, 0.89);  // a plain white sheet, linear light
const vec3 kBackrunCream = vec3(0.96, 0.91, 0.81);  // a warm, cream sheet

// The lightness a wash is laid by: halfway between the colour's lightness and its brightest
// channel, so a strong light colour (a lemon yellow) is a thin wash of its own colour, not a
// grey one over it.
float backrunValue(vec3 c) {
    c = max(c, vec3(0.0));
    return 0.5 * (dot(c, kLuma) + max(max(c.r, c.g), c.b));
}
// The density of a lightness, eased so the layers share it out evenly: 0 for white, 2.2 for black.
float backrunDepth(float lightness) { return 2.2 * (1.0 - sqrt(clamp(lightness, 0.0, 1.0))); }

// One read's density.
float backrunAt(vec2 uv) { return backrunDepth(backrunValue(texture(uPicture, uv).rgb)); }

// Adds the read `dir` times `ring` away (`ring` in picture coordinates, `r` pixels) to the mean
// of the reads like the pixel (colours as the square root of light, where equal steps look about
// equal), and to the sums for the best flat slope through them: where they sit (`at`), their
// spread (`spread`: xx, xy, yy) and how density changes along them (`rise`). The density here is
// the cheap stand-in 2.2 (1 - the square root colour's value), close to backrunDepth.
void backrunLike(vec2 uv, vec2 dir, vec2 ring, float r, vec3 sc, float vc, float alikeness,
                 inout vec3 like, inout float likeW, inout vec2 at, inout vec3 spread, inout vec2 rise,
                 inout vec3 plain) {
    vec3 s = sqrt(max(texture(uPicture, uv + dir * ring).rgb, vec3(0.0)));
    vec3 apart = s - sc;
    float w = max(1.0 - alikeness * dot(apart, apart), 0.0);
    w *= w;
    like += s * w;
    likeW += w;
    vec2 x = dir * r;
    at += w * x;
    spread += w * vec3(x.x * x.x, x.x * x.y, x.y * x.y);
    float dv = 2.2 * (vc - backrunValue(s));
    rise += (w * dv) * x;
    // And, for every read alike or not, the plain sums for a flat slope through the middle and
    // how far the reads stray from it (xy: density times place, z: density squared).
    plain += vec3(dv * x, dv * dv);
}

// A cheap smooth value noise, 0..1 (one mixing round a corner, against softNoise's three).
float backrunCorner(ivec2 c, uint salt) {
    return float(mixBits(uint(c.x) * 0x9e3779b1u + uint(c.y) * 0x85ebca77u + salt) >> 8) / 16777216.0;
}
float backrunNoise(vec2 p, uint salt) {
    vec2 i = floor(p), f = p - i;
    vec2 w = f * f * (3.0 - 2.0 * f);
    ivec2 c = ivec2(i);
    return mix(mix(backrunCorner(c, salt), backrunCorner(c + ivec2(1, 0), salt), w.x),
               mix(backrunCorner(c + ivec2(0, 1), salt), backrunCorner(c + ivec2(1, 1), salt), w.x), w.y);
}
// The same noise with its slope (per unit of p) in .yz.
vec3 backrunNoiseSloped(vec2 p, uint salt) {
    vec2 i = floor(p), f = p - i;
    vec2 w = f * f * (3.0 - 2.0 * f), dw = 6.0 * f * (1.0 - f);
    ivec2 c = ivec2(i);
    float a = backrunCorner(c, salt), b = backrunCorner(c + ivec2(1, 0), salt);
    float d = backrunCorner(c + ivec2(0, 1), salt), e = backrunCorner(c + ivec2(1, 1), salt);
    float k = a - b - d + e;
    return vec3(a + (b - a) * w.x + (d - a) * w.y + k * w.x * w.y,
                dw.x * (b - a + k * w.y), dw.y * (d - a + k * w.x));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 texel = 1.0 / vec2(textureSize(uPicture, 0));
    float scale = max(uPixelScale, 0.05);
    float brush = 16.0 + 80.0 * uDetail * uDetail;      // the brush's reach, in 1080-line pixels
    float reach = max(brush * scale, 3.0);              // and in this picture's pixels
    float rimW = max(3.6 * mix(0.7, 1.5, uDetail) * scale, 1.0);  // a rim's width, pixels
    vec2 px = gl_FragCoord.xy / scale;                  // 1080-line pixels, fixed to the screen
    // The reads that decide where washes and their edges go sit half a pixel off, so each is the
    // mean of four pixels: grain in the picture is halved before any edge is drawn from it.
    vec2 box = uv + 0.5 * texel;

    float wash = uKnob.x;
    float layer = 2.2 / (3.0 + 2.0 * wash);         // each wash layer's density: 3 to 5 layers
    float steep = 0.8 * smoothstep(0.0, 0.5, wash) + 0.2 * smoothstep(0.5, 1.0, wash);  // how flat each layer is
    float thin = mix(0.95, 0.8, wash);              // how far the washes are thinned
    float chroma = mix(0.9, 1.3, wash);             // and how rich their colour grows
    float flatten = mix(0.5, 1.0, smoothstep(0.0, 0.6, wash));  // how far toward the local mean

    vec3 cc = max(base, vec3(0.0));
    vec3 sc = sqrt(cc);
    vec3 cb = max(texture(uPicture, box).rgb, vec3(0.0));
    vec3 sb = sqrt(cb);
    float ec = backrunDepth(backrunValue(cb));

    // (2a) Four close reads on the diagonals: the most lighter any sees. A max, so a corner is no
    // darker than a straight edge.
    vec2 inStep = rimW * texel;
    vec4 near4 = vec4(backrunAt(box + inStep), backrunAt(box - inStep),
                      backrunAt(box + vec2(inStep.x, -inStep.y)), backrunAt(box + vec2(-inStep.x, inStep.y)));
    float dropIn = ec - min(min(near4.x, near4.y), min(near4.z, near4.w));

    // (1a) Three reads at a third of the brush's reach and three at its full reach, the two rings
    // turned half a turn apart (together a six-pointed star).
    float alikeness = mix(320.0, 160.0, wash);
    vec3 like = sb;
    float vb = backrunValue(sb);  // the middle's value, as the square root colour
    float likeW = 1.0;
    vec2 at = vec2(0.0), rise = vec2(0.0);
    vec3 spread = vec3(0.0), plain = vec3(0.0);
    vec2 nearRing = 0.35 * reach * texel, farRing = reach * texel;
    backrunLike(box, vec2(0.0, 1.0), nearRing, 0.35 * reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    backrunLike(box, vec2(-0.8660254, -0.5), nearRing, 0.35 * reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    backrunLike(box, vec2(0.8660254, -0.5), nearRing, 0.35 * reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    backrunLike(box, vec2(0.0, -1.0), farRing, reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    backrunLike(box, vec2(0.8660254, 0.5), farRing, reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    backrunLike(box, vec2(-0.8660254, 0.5), farRing, reach, sb, vb, alikeness, like, likeW, at, spread, rise, plain);
    float alike = (likeW - 1.0) / 6.0;  // how much of the neighbourhood is this wash
    // The plain slope through all six (the six places' spread is 1.5 (r1^2 + r2^2) each way),
    // kept only where the reads lie close to it (a gradient), not where they stray (a step
    // between two washes): it says where a gradient is steep enough for a crisp layer's edge.
    vec2 plainSlope = plain.xy / (1.6838 * reach * reach);
    float stray = sqrt(max(plain.z - dot(plainSlope, plain.xy), 0.0) / 6.0);
    plainSlope *= 1.0 - smoothstep(0.3, 0.55, stray / (0.6 * reach * length(plainSlope) + 0.04));
    // The slope of the density among the like reads (per pixel), by least squares: so when some
    // reads drop out (across another wash's edge) the slope holds, and the mean can be moved back
    // to the pixel along it. Without that a slow gradient's layer edge would jump each time a read
    // crossed an edge far off. A little added to the spread keeps it solvable.
    spread += vec3(0.04, 0.0, 0.04) * reach * reach;
    vec2 slope = vec2(spread.z * rise.x - spread.y * rise.y, spread.x * rise.y - spread.y * rise.x) /
                 (spread.x * spread.z - spread.y * spread.y);

    // (1b) The wash's colour (from the pixel itself and the mean) and its density (from the
    // four-pixel read and the mean, so grain moves no layer's edge), with the pigment settled
    // unevenly (fixed, slow noise).
    vec3 mean = like / likeW;
    vec3 sw = mix(sc, mean, flatten);
    vec3 cw = sw * sw;
    vec3 swD = mix(sb, mean, flatten);
    float D = max(backrunDepth(backrunValue(swD * swD)) - flatten * dot(slope, at) / likeW, 0.0);
    float paleness = 1.0 - smoothstep(0.3, 1.5, D);  // 1 in thin washes
    vec3 n1 = backrunNoiseSloped(px / 150.0, 7u);
    float settle2 = backrunNoise(px / 70.0 + 17.0, 9u) - 0.5;
    // Some of it moves the layers' edges, so they wander; its slope joins the wash's (per pixel
    // of this picture), so the edges it moves are lined too. Only where the wash itself changes:
    // a flat wash that sits near a layer's edge must stay one even wash, not break into blotches.
    float wander = 0.14 * layer * smoothstep(0.004, 0.012, length(slope) / layer);
    D = max(D + (n1.x - 0.5) * wander, 0.0);
    slope += wander * n1.yz / (150.0 * scale);

    // (1c) Layers: v counts layers, rounded to the nearest whole one, a little toward the darker
    // (layer 0 is bare paper).
    // Each step is spread over at least a twelfth of a layer (more in the darks, where grain in
    // the picture moves the density most, and near another wash, where fewer reads are alike),
    // or about a pixel and a half where the wash changes faster, so it is crisp but never jumps
    // a pixel and grain cannot flip it.
    float v = D / layer + 0.45;
    float n = floor(v + 0.5), t = v - n;           // t: from -0.5 to 0.5 past the step into layer n
    float slopeV = length(slope) / layer;          // layers per pixel
    float soft = clamp(1.5 * slopeV, (0.08 + 0.12 * smoothstep(0.9, 1.5, D)) * (2.0 - alike), 1.0);
    float rising = smoothstep(-0.5 * soft, 0.5 * soft, t);
    float layered = n - 1.0 + rising;
    // Darks are left whole (a dark shape is one dark wash, never split by a layer's edge). A
    // layer's edge is laid only where it can be crisp (its step a few pixels wide): a flat wash
    // keeps its own depth, and a slow gradient (a pale sky) stays one graded wash, never a fog band.
    float stepPx = soft / max(max(slopeV, length(plainSlope) / layer), 1e-5);
    float flatness = steep * (1.0 - smoothstep(1.2, 1.6, D)) *
                     (1.0 - smoothstep(3.0 * rimW, 8.0 * rimW, stepPx));
    float qD = layer * mix(D / layer, layered, flatness);
    // The rest settles after the layering: it shades a wash unevenly but moves no edge.
    // The lightest washes lift toward bare paper (keeping their own hue), so lights read as paper.
    float lift = mix(0.3, 1.0, smoothstep(0.05, 0.45, qD));
    qD = max(qD + (n1.x - 0.5) * 0.22 * layer * (0.35 + 0.65 * paleness), 0.0);

    // Each channel's density: the layered overall density and the colour's own part, thinned.
    // Pale and middle washes are thinned; a dark wash goes back toward the picture's own depth
    // (up to about 3.5, a twenty-fifth of the light), so the darks keep their punch.
    vec3 dch = -log(clamp(cw, vec3(0.004), vec3(1.0)));
    float l = -log(max(backrunValue(cw), 0.004));
    float deep = min(-2.0 * log(max(1.0 - qD / 2.2, 0.01)), 3.5);
    float lumW = mix(thin * 1.15 * qD * lift, deep, smoothstep(0.6, 1.7, qD));
    vec3 w = max(lumW + chroma * (dch - l) / (1.0 + 0.12 * max(l - 1.0, 0.0)), vec3(0.0));
    // The settled pigment lies a little deeper or thinner, more in thin washes, and where it is
    // deeper it is a little richer in the wash's own colour (never toward its opposite).
    float dl = dot(w, kLuma);
    w = w * (1.0 + 0.12 * paleness * settle2) + 0.3 * paleness * max(settle2, 0.0) * (w - dl);
    w = max(w, vec3(0.0));
    dl = dot(w, kLuma);

    // (2b) The layer edge's line, on the darker side, coming in with the step and gone a rim's
    // width past it; only where the wash is one smooth wash (most reads alike), and only where
    // the wash changes fast enough that the edge's place is sure (on a nearly flat wash grain
    // in the picture would choose it).
    float pastPx = t / max(slopeV, 1e-4);           // pixels past the step's middle
    float layerLine = rising * ((1.0 - smoothstep(0.6 * rimW, 1.2 * rimW, pastPx)) +
                                0.35 * (1.0 - smoothstep(1.2 * rimW, 3.5 * rimW, pastPx)));
    layerLine *= flatness * step(0.5, n) * smoothstep(0.55, 0.85, alike) *
                 smoothstep(0.006, 0.015, slopeV);

    // (2a) The step's line.
    float stepLine = smoothstep(0.06, 0.25, dropIn);
    // (2c) Runs along the rims: water creeping back into the drying edge pushes the pooled line
    // into a wavy, cauliflower fringe. Fixed, slow noise (about 20 and 70 pixels of a 1080-line
    // picture, the first shared with the paper) swells the line into round lobes, and the lobes
    // bleed a little over the edge into the lighter wash (the same four close reads, now the most
    // darker any sees). Not into a dark wash: there it would only draw a dark line round a dark
    // shape. More runs, deeper lobes and more bleed.
    float tooth20 = backrunNoise(px / 20.0, 23u);
    float lobe = smoothstep(0.4, 0.6, 0.6 * tooth20 + 0.4 * (settle2 + 0.5));
    float runEdge = smoothstep(0.15, 0.9, uKnob.z);
    float riseOut = max(max(near4.x, near4.y), max(near4.z, near4.w)) - ec;
    float bleed = runEdge * (0.15 + 0.85 * lobe) * smoothstep(0.1, 0.35, riseOut) * (1.0 - smoothstep(1.0, 1.5, ec));
    stepLine *= 1.0 + 0.8 * runEdge * lobe;
    float rim = min(uKnob.y * min(max(stepLine, layerLine), 1.0) + 0.5 * bleed, 1.0);

    // (3) Runs: blooms in big cells (alternate rows shifted half a cell), each on or off by the
    // knob, fading in as the knob passes its own number. A bloom sits whole inside its cell and
    // inside the frame (a margin from its edge), shrinking to fit a cell the frame cuts, and
    // fading out where it would have to shrink too far.
    float runs = uKnob.z;
    float cell = (240.0 + 4.25 * brush) * scale;  // a little over a third of the height at the middle brush
    vec2 g = gl_FragCoord.xy / cell;
    float row = floor(g.y);
    float shiftX = 0.5 * mod(row, 2.0);
    ivec2 ci = ivec2(floor(g.x + shiftX), row);
    // One mixing for the cell; its four bytes are its numbers (whether it blooms, its size, and
    // where its middle sits), and one more mixing gives the lobes'.
    uint h = mixBits(uint(ci.x) * 0x9e3779b1u + uint(ci.y) * 0x85ebca77u + 31u);
    vec4 cr = vec4(uvec4(h, h >> 8, h >> 16, h >> 24) & 255u) / 255.0;
    float on = clamp((0.62 * runs - cr.x) * 12.0, 0.0, 1.0);
    float inside = 0.0, front = 0.0;
    if (on > 0.0) {
        // Sizes from a quarter to nearly half the cell, most of them toward the small end.
        float want = (0.25 + 0.2 * cr.y * cr.y) * mix(0.65, 1.05, runs) * cell;  // radius, pixels
        vec2 lo = vec2(float(ci.x) - shiftX, row) * cell;
        vec2 roomLo = max(lo + 0.02 * cell, vec2(24.0 * scale + 2.0 * rimW));
        vec2 roomHi = min(lo + 0.98 * cell, 1.0 / texel - 24.0 * scale - 2.0 * rimW);
        vec2 room = roomHi - roomLo;
        float big = max(min(want, 0.48 * min(room.x, room.y)), 1.0);  // the front reaches 1.04 big
        on *= smoothstep(0.4, 0.65, big / want);
        vec2 centre = roomLo + 1.04 * big + cr.zw * max(room - 2.08 * big, 0.0);
        vec2 q = gl_FragCoord.xy - centre;  // from the bloom's middle, pixels
        float dist = length(q);
        // (Only where this pixel could be a bloom's: a middle wash, and inside the front's reach.)
        float darkAt = D + 0.07 - 0.3 * (runs - 0.5);
        if (on > 0.0 && dist < 1.03 * big + 2.0 && D > 0.25 && darkAt < 1.8) {
            // Round lobes with sharp cusps between them, and a little waver along the front.
            // The lobes are of uneven width and depth: the angle is warped and the lobes' depth swells
            // and shrinks round the bloom (whole turns, so nothing jumps where the angle wraps).
            uint h2 = mixBits(h);
            float lobes = 5.0 + float(h2 % 5u);
            float a = atan(q.y, dist > 1e-3 ? q.x : 1.0);
            float twist = 6.0 * float((h2 >> 8) & 255u) / 255.0;
            float aw = a + 0.45 * sin(2.0 * a + twist);
            float deep2 = 0.3 * (0.55 + 0.45 * sin(3.0 * a - twist));
            float edge = big * (1.0 - deep2 + deep2 * sqrt(abs(cos(0.5 * lobes * aw + twist)))) *
                         (0.85 + 0.15 * cos(a - 2.0 * twist));
            edge += 0.025 * big * (sin(13.0 * a + 2.0 * twist) + 0.4 * sin(23.0 * a - twist));
            float into = edge - dist;  // pixels inside the front
            if (into > -0.5) {  // (outside the front a pixel takes nothing: no reads)
                // The water falls at the bloom's middle and spreads through that wash (and any a little
                // darker), never into a lighter one, so a bloom is whole inside its own wash and never
                // a sliver at another shape's corner. Two reads out from it find the lightest wash
                // near: where a lighter wash meets this one the run is strongest. Each read is a
                // four-pixel mean, and each slides smoothly with the pixel (the middle's two a fifth
                // of the pixel's way out either side, so a graded wash reads true; the outer two by
                // a seventh): the parts of a bloom read different places, so grain in the picture
                // evens out over the bloom rather than moving the whole of it, and, the slide being
                // smooth, neighbouring pixels read neighbouring places (no speckle).
                vec2 j = 0.2 * q;
                float dm = 0.5 * (backrunAt((centre + j + 0.5) * texel) + backrunAt((centre - j + 0.5) * texel));
                vec2 s0 = 0.7 * big * vec2(cos(twist), sin(twist));
                vec2 s1 = vec2(-0.5 * s0.x - 0.8660254 * s0.y, 0.8660254 * s0.x - 0.5 * s0.y);
                float es = min(backrunAt((centre + s0 + 0.15 * q + 0.5) * texel),
                               backrunAt((centre + s1 - 0.15 * q + 0.5) * texel));
                // The pixel's own wash carried back to the middle along its slope, so a graded wash
                // is one wash to the bloom (not cut along a line of equal depth); only where the
                // wash is one smooth wash (most reads alike), as near another wash's edge the slope
                // is unsure and, carried far, would scatter the bloom into dots. Where it is the
                // middle's own wash it stands for the middle (it comes from many reads, its own to
                // each pixel), so a whole bloom never hangs on the few reads at its middle. A wash
                // takes the bloom until it is a good part lighter than the middle, so grain in the
                // picture never sets a pixel of the middle's own wash in or out.
                float dHere = D - clamp(dot(slope, q), -0.3, 0.3) * smoothstep(0.5, 0.85, alike);
                float member = smoothstep(dm - 0.3, dm - 0.12, dHere) * (1.0 - smoothstep(dm + 0.35, dm + 0.6, dHere));
                float dMid = clamp(dHere, dm - 0.1, dm + 0.1);
                float meet = smoothstep(0.0, 0.7, dMid - es);
                // Most blooms open where a lighter wash meets this one; fewer inside one flat wash,
                // until the knob nears its top.
                float opens = on * smoothstep(-0.3, 0.3, 0.2 + 0.75 * runs * runs * runs + 0.6 * meet -
                                                         cr.x / max(0.62 * runs, 1e-3));
                // Middle washes only: a dark wash keeps its pigment (a dark shape stays whole and
                // dark), and a very pale one has too little to push into a front.
                float isWash = opens * member * smoothstep(0.25, 0.5, D) * smoothstep(0.2, 0.55, dMid) *
                               (1.0 - smoothstep(1.25, 1.8, darkAt));
                float here = isWash * (0.7 + 0.3 * meet) * smoothstep(0.0, 1.0, into + 0.5);
                // A wash gives up part of its pigment, most at the middle: a pale centre opening to a
                // dark wavy front where the pigment was pushed. More runs push it further.
                float give = mix(0.5, 0.38, smoothstep(0.6, 1.3, D)) * mix(0.65, 1.25, runs);
                float fw = rimW * mix(0.7, 1.5, runs);  // the front's width
                inside = give * here * (0.7 + 0.3 * smoothstep(0.0, 0.7 * big, into));
                front = here * ((1.0 - smoothstep(0.7 * fw, 1.5 * fw, into)) +
                                0.3 * (1.0 - smoothstep(1.5 * fw, 5.0 * fw, into))) *
                        (1.0 - 0.7 * smoothstep(0.8, 1.3, D)) * mix(0.8, 1.15, runs);
            }
        }
    }
    w *= 1.0 - inside;
    rim = max(rim * (1.0 - inside), front * smoothstep(0.0, 0.15, runs));

    // Rims: the wash's own pigment pooled, so deeper and richer; a pale wash's rim gets its hue.
    // A dark wash takes less, so a dark ground never draws black outlines round a light shape.
    vec3 hue = w / max(dl, 0.05) * smoothstep(0.0, 0.1, dl);
    w = w * (1.0 + 1.7 * rim / (1.0 + 0.8 * dl)) + 0.4 * rim * hue;

    // (4) Paper: cold-press tooth at two sizes (about 6 and 20 pixels of a 1080-line picture).
    float tooth = 0.25 + 0.75 * uKnob.w;
    float grain = 0.55 * backrunNoise(px / 6.0, 11u) + 0.45 * tooth20;
    float thinWash = smoothstep(0.03, 0.3, dl) * (1.0 - 0.75 * smoothstep(0.5, 1.6, dl));
    w *= max(1.0 + tooth * (0.5 - grain) * (0.08 + 0.7 * thinWash), 0.0);

    float bareness = 1.0 / (1.0 + dl * (2.0 + 2.0 * dl));  // 1 on bare paper, falling as the wash deepens
    vec3 paper = mix(kBackrunWhite, kBackrunCream, uKnob.w * mix(0.35, 1.0, bareness));
    paper *= 1.0 - 0.1 * tooth * (0.5 - grain);
    vec3 full = paper * exp(-w);
    return fadeIn(base, full, uAmount);
}

// Clack: the frame becomes a station board of split flaps. Each cell holds a frozen moment of the
// picture. On its own timetable a cell changes: its upper half-card falls forward over the hinge,
// foreshortening and darkening a little as it tips, and lands over the lower half, revealing the
// next moment; in a riffle several cards fall in quick succession, each a moment between the old
// and the new, held near the straight line between them so a riffle never blinks. With ripple up,
// waves of flaps sweep the board, and on bar 0 of every 16 one wave calls the whole board.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A cells: uChoice.x, 32, 22, 15, 10, 6 or 3 rows of cards.
// Knob B rate: uKnob.y, every cell once a bar to 12 steps a bar, never more than 4 changes a second.
// Knob C riffle: uChoice.z, 1 to 6 cards fall each change.
// Knob D ripple: uKnob.w, flips scattered at random to waves crossing the board each step.
// The fifth control, Shade: uDetail, flat flaps to flaps darkening 8% at most as they tip.
// Knob 6 react: uKnob2.x, every change flaps, to only real movement clattering.
// Knob 7 scatter (set B): uKnob2.y, the board as one at left, cells sitting out changes at right.
// Knob 8 smooth (1.1): uKnob2.z, the quick drop of before at 0, to a slow eased turn with a little blur.
// 7 reads a pixel resting, about 17 to 25 flipping (twice that with Smooth's blur, and cells fall
// for longer). Follows the bar.
// Thauma's own maths.

vec2 gClCell, gClGrid;

// A card: the picture `age` seconds ago, at the cell-local place l (each -1..1).
vec3 clackCard(vec2 l, float age) {
    vec2 u = clamp((gClCell + 0.5 + 0.5 * l) / gClGrid, 0.0, 1.0);
    return age <= 0.0 ? texture(uPicture, u).rgb : pastAny(u, age);
}
// An in-between card held within 0.08 of the straight line from the old card to the new.
vec3 clackHeld(vec2 l, float ageOld, float ageNew, float share) {
    vec3 v = clackCard(l, mix(ageOld, ageNew, share));
    if (share <= 0.0 || share >= 1.0) return v;
    vec3 o0 = clackCard(l, ageOld), oR = clackCard(l, ageNew);
    float line = mix(lum(o0), lum(oR), share), lv = lum(v);
    if (lv > line + 0.08) v *= (line + 0.08) / lv;
    else if (lv < line - 0.08) v = lv > 1e-4 ? v * max(line - 0.08, 0.0) / lv : mix(o0, oR, share);
    return v;
}

// The falling flap at `since` seconds into the change: flap k carries card k-1 over to card k.
vec3 clackFlap(vec2 l, float since, float d, float R, float Dr, float E, float ageOld, float ageNew, float smoothFall, out float flapShade) {
    flapShade = 0.0;
    float k = min(floor(since / d) + 1.0, R);
    float s = clamp((since - (k - 1.0) * d) / d, 0.0, 1.0);
    float th = kHalfTurn * pow(s, 1.7);
    // Smooth (knob 8): the card swings over with an ease in and out instead of dropping.
    if (smoothFall > 0.0) th = mix(th, kHalfTurn * s * s * (3.0 - 2.0 * s), smoothFall);
    if (since > Dr) th = kHalfTurn * (1.0 - 0.08 * sin(kHalfTurn * clamp((since - Dr) / E, 0.0, 1.0)));
    float sOld = (k - 1.0) / R, sNew = k / R;
    float ct = cos(th);
    vec3 col;
    if (l.y >= 0.0) {
        if (ct > 0.0 && l.y < ct) { col = clackHeld(vec2(l.x, l.y / ct), ageOld, ageNew, sOld); flapShade = sin(th); }
        else col = clackHeld(l, ageOld, ageNew, sNew);
    } else {
        if (ct < 0.0 && -l.y < -ct) { col = clackHeld(vec2(l.x, l.y / -ct), ageOld, ageNew, sNew); flapShade = sin(th); }
        else col = clackHeld(l, ageOld, ageNew, sOld);
    }
    return col;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 res = vec2(textureSize(uPicture, 0));
    float bs = uBarSeconds;
    // (1) The board.
    int rowsList[6] = int[6](32, 22, 15, 10, 6, 3);
    float rows = float(rowsList[clamp(uChoice.x, 0, 5)]);
    float cols = max(1.0, floor(uAspect * rows / 0.7 + 0.5));
    gClGrid = vec2(cols, rows);
    vec2 gg = uv * gClGrid;
    gClCell = clamp(floor(gg), vec2(0.0), gClGrid - 1.0);
    vec2 l = (gg - gClCell) * 2.0 - 1.0;
    // (2) Four hashes.
    ivec2 ci = ivec2(gClCell);
    float h1 = cellRandom(ci, 0x4301u), h2 = cellRandom(ci, 0x4302u), h3 = cellRandom(ci, 0x4303u), h4 = cellRandom(ci, 0x4304u);
    // (3) Timetable, held to 4 changes a second.
    int Lr = clamp(int(floor(3.0 * uKnob.y + h2)), 0, 3);
    float q = Lr == 0 ? 1.0 : Lr == 1 ? 2.0 : Lr == 2 ? 4.0 : 12.0;
    // Scatter to the left (set B, below) lines the whole board up, so a change there is the whole
    // screen at once: those changes are held to two a second instead of four.
    float most = uKnob2.y < 0.5 ? mix(0.25, 0.5, smoothstep(0.0, 0.25, 0.5 - uKnob2.y)) : 0.25;
    for (int i = 0; i < 4; ++i) if (bs / q < most) q = q == 12.0 ? 6.0 : q == 6.0 ? 4.0 : q == 4.0 ? 2.0 : 1.0;
    float Pst = bs / q;
    // (4) Scattered or ripple.
    float w = 0.85 * (gClCell.x + 0.5) / cols + 0.15 * (1.0 - (gClCell.y + 0.5) / rows);
    float o = h3 < uKnob.w ? -(w + 0.12 * h4) : h1;
    // Knob 7 scatter (set B, 15 Nov 2026): to the left every cell's place in the step slides to the
    // same moment, so the whole board clacks as one; to the right (below) cells sit out changes. As
    // before at the middle.
    float scatter = (uKnob2.y - 0.5) * 2.0;
    if (scatter < 0.0) o = mix(o, 0.0, -scatter);
    // (5) Place in the step: the flip from the old card to the new, in seconds.
    float tb = uBarCount + uBarPhase;
    float tau = tb * q + o;
    float sStart = (floor(tau) - o) / q;  // this step's start, in bars
    float ts = fract(tau) * Pst;
    float ageNew = ts, ageOld = ts + Pst, since = ts, room = Pst;
    // Scatter to the right (set B): a cell may sit out a change (up to three in a row, more often
    // further right, its own draw each step), so it keeps the moment it last took and clacks again
    // at an odd time; at most four changes a second still holds, as a sat-out change is no change.
    if (scatter > 0.0) {
        float n = floor(tau);
        int out_ = 0;
        for (int k = 0; k < 3; ++k) {
            if (cellRandom(ci + ivec2(int(mod(n - float(k), 4096.0)) * 37, 0), 0x4305u) >= 0.65 * scatter) break;
            ++out_;
        }
        if (out_ > 0) {
            ageNew = ts + float(out_) * Pst;
            ageOld = ageNew + Pst;
            since = ageNew;
        }
    }
    // Lift to A: on bar 0 of every 16, one wave of flaps calls the whole board.
    if (uKnob.w > 0.0) {
        float Tw = 0.9 * w;
        if (Tw >= sStart && Tw <= tb && tb < 1.0) {
            ageOld = (tb - sStart) * bs; ageNew = (tb - Tw) * bs; since = ageNew; room = max(Pst, 0.3);
        } else if (Tw >= sStart - 1.0 / q && Tw < sStart && sStart < 1.0) {
            ageOld = (tb - Tw) * bs;
        }
    }
    // (6) Riffle timing.
    float R = min(float(clamp(uChoice.z, 0, 5) + 1), max(1.0, floor(0.6 * room / 0.05)));
    // Knob 8 smooth (1.1, set B ranges): each card takes longer to fall, up to 0.32 s, so it turns over
    // through many in-between places, with a little blur. At 0 the old quick drop (an older look opens
    // there, look format 19); a fresh Clack starts at 0.4 (a card falls in about 0.17 s, with a
    // light blur: a falling cell costs about twice the reads, so the start is kept moderate).
    float smoothFall = clamp(uKnob2.z, 0.0, 1.0);
    float dWant = mix(0.085 - 0.005 * (R - 1.0), 0.32, smoothFall);
    float d = clamp(min(dWant, 0.6 * room / R), 0.05, max(0.085, dWant));
    float Dr = R * d;
    float E = min(0.07, 0.3 * room);
    // (13) React: a cell that has hardly changed takes the new moment quietly.
    bool flap = since < Dr + E;
    if (flap && uKnob2.x > 0.0) {
        float thr = 0.12 * uKnob2.x;
        float ch = abs(lum(clackCard(vec2(-0.5, 0.0), ageOld)) - lum(clackCard(vec2(-0.5, 0.0), ageNew)))
                 + abs(lum(clackCard(vec2(0.5, 0.0), ageOld)) - lum(clackCard(vec2(0.5, 0.0), ageNew)));
        if (0.5 * ch < thr) flap = false;
    }
    vec3 col;
    float flapShade = 0.0;
    if (!flap) {
        // (10) Resting: the frozen moment, with the live picture's fine detail where nothing moved.
        col = clackCard(l, ageNew);
        if (ageNew > 0.0) {
            vec3 soft = nowAsAny(uv, ageNew);
            float still = 1.0 - smoothstep(0.02, 0.08, abs(lum(col) - lum(soft)));
            col = max(col + still * (base - soft), vec3(0.0));
        }
    } else {
        // (11) The falling flap.
        col = clackFlap(l, since, d, R, Dr, E, ageOld, ageNew, smoothFall, flapShade);
        // With smooth up, a little blur: the flap also drawn up to half a frame earlier, the two
        // averaged (only on a falling cell, so a resting board costs nothing more).
        if (smoothFall > 0.0 && since < Dr) {
            float sh1;
            col = 0.5 * (col + clackFlap(l, max(since - smoothFall / 120.0, 0.0), d, R, Dr, E, ageOld, ageNew, smoothFall, sh1));
            flapShade = 0.5 * (flapShade + sh1);
        }
    }
    // (12) Shade: at most 8% on a tipping flap.
    float gRate = 1.0 - 0.7 * smoothstep(3.0, 9.0, R / Pst);
    float gSize = mix(1.0, 0.25, smoothstep(0.07, 0.34, 1.0 / rows));
    float kD = min(0.16 * (uDetail / 0.5) * gRate * gSize, 0.16);
    col *= 1.0 - 0.5 * kD * flapShade;
    // (14) The board: cell edges and the hinge, about a pixel.
    vec2 cellPx = res / gClGrid;
    vec2 edge = (1.0 - abs(l)) * 0.5 * cellPx;
    float ln = 1.0 - smoothstep(0.5, 1.5, min(edge.x, edge.y));
    float hinge = 1.0 - smoothstep(0.3, 1.0, abs(l.y) * 0.5 * cellPx.y);
    col *= 1.0 - 0.6 * max(ln, 0.5 * hinge);
    return fadeIn(base, col, a);
}

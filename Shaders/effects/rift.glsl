// Rift (plates): the picture breaks into three to twenty-one plates with wandering coastlines (nine
// before the set B rework, 16 Nov 2026).
// On one slow cycle of the effect's clock the plates drift apart, each its own way, and back.
// Each plate carries its own piece of the live picture rigidly with it; the space that opens
// between plates is filled with the picture's own past, seen in place.
// (1) The plates are the cells of a few fixed points (a table, never random, so the same
//     continents come back every time), with weights so a new plate grows in from nothing.
//     Each plate's edge is worked out in the plate's own frame, so its coast travels with it.
// (2) New crust. Down the middle of every rift runs a thin warm ridge line, where the crust is
//     youngest (0.3 s old). Out from the ridge toward either coast the crust is older, the same
//     on both sides, up to sixteen seconds at the coasts of the widest rift. It can be a smooth
//     ramp of time or hard stripes each holding one moment, alternate stripes turned to the
//     opposite hue at the same lightness. A strip a plate uncovers at the frame's edge is a
//     one-sided rift. Ages past the widest rift fold back; nothing clamps into one flat band.
// (3) Safety. However fast the clock runs, a rift never plays the past back faster than two and
//     a half times real time (the span of time shrinks), and a stripe's edge never crosses a
//     pixel more than 0.8 times a second (the stripes widen).
// (4) Where two plates are pushed together the denser one dives under, with a dark trench in
//     front of the other; the lighter one rides over and its coast squeezes up into a belt of
//     lit parallel ridges.
// Knob A plates, B drift (how far they part, and how far back the rifts reach), C stripes,
// D pace (the clock). The fifth control is the buckle. The plates are worked lightest first, so a
// plate hidden under a lighter one is never worked out; a pixel reads the picture once for each
// plate it can see, and the past once in a rift.
// Thauma's own maths.

const int kRiftPlates = 21;
// Each plate's seed (for a 16:9 frame; x follows the frame's shape), the way it drifts, and its
// density (the denser of two dives).
// Plates 9 to 20 (the rework, 16 Nov 2026) fill the gaps between the first nine and the frame's edges
// and corners, each with its own way and density; no two neighbours part faster than plates 0 and 1, so
// kRiftFastest (and every stripe and the crust's caps it sets) holds.
const vec2 kRiftSeed[21] = vec2[21](vec2(-0.10, 0.08), vec2(0.18, 0.02), vec2(0.02, -0.22), vec2(-0.56, 0.30),
                                    vec2(0.58, 0.30), vec2(-0.52, -0.30), vec2(0.62, -0.28), vec2(0.02, 0.40),
                                    vec2(-0.26, -0.42), vec2(-0.80, 0.02), vec2(0.82, 0.02), vec2(-0.30, 0.30),
                                    vec2(0.32, -0.38), vec2(0.36, 0.22), vec2(-0.30, -0.12), vec2(-0.78, -0.40),
                                    vec2(0.80, 0.42), vec2(-0.78, 0.42), vec2(0.82, -0.44), vec2(0.30, 0.44),
                                    vec2(0.06, -0.45));
const vec2 kRiftWay[21] = vec2[21](vec2(-0.95, 0.30), vec2(0.90, -0.20), vec2(0.85, 0.10), vec2(-0.60, 0.70),
                                   vec2(0.45, 0.80), vec2(-0.80, -0.45), vec2(-0.30, -0.80), vec2(0.30, 0.90),
                                   vec2(0.70, -0.45), vec2(-0.90, 0.25), vec2(0.85, -0.35), vec2(-0.40, 0.85),
                                   vec2(0.75, -0.55), vec2(0.60, 0.65), vec2(-0.70, -0.60), vec2(-0.65, -0.70),
                                   vec2(0.70, 0.60), vec2(-0.75, 0.55), vec2(0.55, -0.75), vec2(0.20, 0.95),
                                   vec2(-0.20, -0.95));
const float kRiftDense[21] = float[21](0.30, 0.55, 0.80, 0.40, 0.65, 0.70, 0.20, 0.50, 0.90, 0.35, 0.60, 0.25, 0.85,
                                       0.45, 0.75, 0.95, 0.15, 0.58, 0.10, 0.68, 0.33);
// The plates are worked in runEffect from the lightest to the densest, which is plates 18, 16, 6, 11,
// 0, 20, 9, 3, 13, 7, 1, 17, 10, 4, 19, 5, 14, 2, 12, 8, 15 (the first nine keep their order among
// themselves: 6, 0, 3, 7, 1, 4, 5, 2, 8).
const float kRiftFastest = 1.91;  // the fastest two plates part, along the line joining their seeds (plates 0 and 1)

// The coastline's wander: two sizes of smooth waves, the same for every plate and applied in the
// plate's own frame, so a coast travels with its plate.
vec2 riftCoast(vec2 q) {
    vec2 big = vec2(sin(6.3 * q.x + 4.1 * q.y + 11.0) + 0.6 * sin(4.4 * q.y - 7.7 * q.x + 4.0),
                    sin(5.9 * q.y - 5.2 * q.x + 7.0) + 0.6 * sin(8.3 * q.x + 6.1 * q.y + 1.0));
    vec2 small = vec2(sin(21.0 * q.x + 17.0 * q.y + 2.0), sin(23.0 * q.y - 19.0 * q.x + 5.0));
    return q + 0.025 * big + 0.010 * small;
}

// What this frame's knobs give each plate (the same for every pixel): whether it is here, its
// weight (a plate still growing counts as further off), its seed, how far it has drifted, and, as
// the pixel works them out, how far inside it the pixel lies.
float gHere[21], gWeight[21], gInto[21];
// How many plates are here (the rework, 16 Nov 2026): the loops over the others stop there, so a Rift
// with few plates does not walk the whole list of 21 for every pixel (the ones past it are never here).
int gCount = 21;
vec2 gSeed[21], gMoved[21];
// Set B (15 Nov 2026): knobs 7 hue shift, 8 turn and 9 float, each -1..1 from its middle (0: as before).
float gHue = 0.0, gTurn = 0.0, gFloat = 0.0;
// Each plate's own way for turn and float (right of the middle): -1..1, and a time of its own.
const float kRiftOwn[21] = float[21](0.8, -0.6, 0.4, -0.9, 0.7, -0.5, 1.0, -0.75, 0.55, -0.65, 0.85, -0.4, 0.6, -0.85,
                                     0.5, -0.7, 0.9, -0.55, 0.45, -0.95, 0.65);

// One plate, worked out for this pixel and laid over what the lighter plates already show.
// `seen` is how much of the pixel is still open (1 at the start, 0 under a whole plate).
// `index` is always a plain number at the call, so no list is ever indexed by a changing value.
void riftPlate(int index, vec2 p, float px, float line, float buckle, inout vec3 acc, inout float seen,
               inout float e1, inout float e2, inout float strip, inout float stripAway) {
    if (gHere[index] <= 0.0 || seen <= 0.001) return;
    vec2 moved = gMoved[index];
    vec2 plain = p - moved;
    // Turn and float (set B): the plate turned about its own seed as it drifts apart (up to about a
    // fifth of a turn at full parting) and scaled about it as it rises (up to 15% larger, a touch
    // brighter) and sinks, twice a cycle of the clock, so the wrap never jumps.
    float lift = 0.0;
    if (gTurn != 0.0 || gFloat != 0.0) {
        vec2 rel = plain - gSeed[index];
        float parting = length(moved) / max(length(kRiftWay[index]) * 0.2015, 1e-4);
        if (gTurn != 0.0) rel = turn(rel, -1.2 * gTurn * (gTurn > 0.0 ? kRiftOwn[index] : 1.0) * parting);
        if (gFloat != 0.0) {
            float when = gFloat > 0.0 ? 0.37 * float(index) + 0.5 * kRiftOwn[index] : 0.25;  // together at the left, risen at the start
            lift = abs(gFloat) * sin(kTurn * (2.0 * uPhase + when));
            rel /= 1.0 + 0.15 * lift;
        }
        plain = gSeed[index] + rel;
    }
    vec2 q = riftCoast(plain);
    vec2 dq = q - gSeed[index];
    float own = dot(dq, dq) + gWeight[index];
    float least = 1e9, second = 1e9;
    vec2 nearSeed = gSeed[index], nearMoved = moved;
    float nearDense = kRiftDense[index];
    for (int j = 0; j < kRiftPlates; ++j) {
        if (j >= gCount) break;
        if (j == index || gHere[j] <= 0.0) continue;
        vec2 dj = q - gSeed[j];
        vec2 between = gSeed[j] - gSeed[index];
        float e = 0.5 * ((dot(dj, dj) + gWeight[j]) - own) * inversesqrt(dot(between, between));
        if (e < least) { second = least; least = e; nearSeed = gSeed[j]; nearMoved = gMoved[j]; nearDense = kRiftDense[j]; }
        else if (e < second) second = e;
    }
    gInto[index] = least;  // how far inside the plate, in frame heights (under zero: outside it)
    if (least > e1) { e2 = e1; e1 = least; }
    else if (least > e2) e2 = least;
    // How surely one edge is the nearest: 0 where two edges are as near as each other (a corner's
    // line), so what follows one edge fades out there and never jumps.
    float oneEdge = smoothstep(0.0, 0.04, second - least);
    float edgeIn = smoothstep(-0.5 * px, 0.5 * px, least);
    // The plate's own piece of the frame ends at the frame's edge.
    vec2 src = toUV(plain);
    float outside = length(max(abs(src - 0.5) - 0.5, 0.0) * vec2(uAspect, 1.0));
    float inFrame = min(min(src.x, 1.0 - src.x) * uAspect, min(src.y, 1.0 - src.y));
    float alpha = edgeIn * (1.0 - smoothstep(0.0, px, outside));
    if (outside > 0.0 && edgeIn > strip) { strip = edgeIn; stripAway = outside; }
    if (alpha <= 0.002) return;

    vec2 normal = normalize(nearSeed - gSeed[index]);  // out through the plate's nearest edge
    float closing = dot(moved - nearMoved, normal);
    float s = max(least, 0.0);
    float squeeze = 0.0, shade = 1.0;
    if (nearDense > kRiftDense[index] && closing > 0.0) {
        // This plate rides over its denser neighbour: its coast buckles.
        float grip = smoothstep(0.0, 0.004, closing) * oneEdge;
        float belt = min(0.015 + 2.0 * closing, 0.2);
        float spacing = belt / 4.0;
        if (s < belt) {
            float fall = 1.0 - s / belt;
            float env = fall * fall;
            squeeze = 1.6 * buckle * grip * s * env + 0.05 * spacing * buckle * grip * env * sin(kTurn * s / spacing);
            shade = 1.0 + 0.7 * buckle * grip * fall * sqrt(fall) * cos(kTurn * s / spacing);
        }
    }
    vec3 col = mirrored(toUV(plain - normal * squeeze)) * shade;
    // A trench where a lighter plate rides over this one (the lighter plates are already worked out).
    float trench = 0.0;
    for (int j = 0; j < kRiftPlates; ++j) {
        if (j >= gCount) break;
        if (j == index || gHere[j] <= 0.0 || kRiftDense[j] >= kRiftDense[index]) continue;
        float inJ = gInto[j];
        if (inJ >= 0.0 || inJ <= -0.25) continue;
        float closingJ = dot(moved - gMoved[j], normalize(gSeed[j] - gSeed[index]));
        if (closingJ > 0.0)
            trench = max(trench, exp(inJ / (0.004 + 0.5 * closingJ)) * smoothstep(0.0, 0.004, closingJ));
    }
    col *= 1.0 - 0.6 * buckle * trench;
    // A thin dark line just inside every coast.
    float coast = min(s, max(inFrame, 0.0));
    col *= 1.0 - 0.45 * exp(-(coast * coast) / (1.69 * line * line));
    if (lift != 0.0) col *= 1.0 + 0.2 * lift;
    // Hue shift (set B): each plate turned round the wheel, half a turn at most: all the same way (and
    // the new crust the other way, below) to the left, each plate its own way to the right.
    if (gHue != 0.0) col = turnHue(col, gHue * kHalfTurn * (gHue > 0.0 ? kRiftOwn[index] : 1.0));
    acc += (seen * alpha) * col;
    seen *= 1.0 - alpha;
}

// Nine plates or fewer (Plates up to a third: the starting six and every look saved before the rework):
// the same work, its loops over the first nine plates only (the speed fix, 19 Nov 2026). Written out
// twice on purpose: with all 21 plates' loops the PC's card ran Rift 0.35 ms a frame slower than Rush at
// six plates; with this copy it measured 0.17 to 0.20 (the mark is 0.25). A first fix that shared one
// function between both, choosing its loop length by a flag and reading its lists by changing numbers,
// measured 3.9 ms over Rush on that card; which of those cost it was not measured, so keep both out.
void riftPlate9(int index, vec2 p, float px, float line, float buckle, inout vec3 acc, inout float seen,
               inout float e1, inout float e2, inout float strip, inout float stripAway) {
    if (gHere[index] <= 0.0 || seen <= 0.001) return;
    vec2 moved = gMoved[index];
    vec2 plain = p - moved;
    // Turn and float (set B): the plate turned about its own seed as it drifts apart (up to about a
    // fifth of a turn at full parting) and scaled about it as it rises (up to 15% larger, a touch
    // brighter) and sinks, twice a cycle of the clock, so the wrap never jumps.
    float lift = 0.0;
    if (gTurn != 0.0 || gFloat != 0.0) {
        vec2 rel = plain - gSeed[index];
        float parting = length(moved) / max(length(kRiftWay[index]) * 0.2015, 1e-4);
        if (gTurn != 0.0) rel = turn(rel, -1.2 * gTurn * (gTurn > 0.0 ? kRiftOwn[index] : 1.0) * parting);
        if (gFloat != 0.0) {
            float when = gFloat > 0.0 ? 0.37 * float(index) + 0.5 * kRiftOwn[index] : 0.25;  // together at the left, risen at the start
            lift = abs(gFloat) * sin(kTurn * (2.0 * uPhase + when));
            rel /= 1.0 + 0.15 * lift;
        }
        plain = gSeed[index] + rel;
    }
    vec2 q = riftCoast(plain);
    vec2 dq = q - gSeed[index];
    float own = dot(dq, dq) + gWeight[index];
    float least = 1e9, second = 1e9;
    vec2 nearSeed = gSeed[index], nearMoved = moved;
    float nearDense = kRiftDense[index];
    for (int j = 0; j < 9; ++j) {
        if (j == index || gHere[j] <= 0.0) continue;
        vec2 dj = q - gSeed[j];
        vec2 between = gSeed[j] - gSeed[index];
        float e = 0.5 * ((dot(dj, dj) + gWeight[j]) - own) * inversesqrt(dot(between, between));
        if (e < least) { second = least; least = e; nearSeed = gSeed[j]; nearMoved = gMoved[j]; nearDense = kRiftDense[j]; }
        else if (e < second) second = e;
    }
    gInto[index] = least;  // how far inside the plate, in frame heights (under zero: outside it)
    if (least > e1) { e2 = e1; e1 = least; }
    else if (least > e2) e2 = least;
    // How surely one edge is the nearest: 0 where two edges are as near as each other (a corner's
    // line), so what follows one edge fades out there and never jumps.
    float oneEdge = smoothstep(0.0, 0.04, second - least);
    float edgeIn = smoothstep(-0.5 * px, 0.5 * px, least);
    // The plate's own piece of the frame ends at the frame's edge.
    vec2 src = toUV(plain);
    float outside = length(max(abs(src - 0.5) - 0.5, 0.0) * vec2(uAspect, 1.0));
    float inFrame = min(min(src.x, 1.0 - src.x) * uAspect, min(src.y, 1.0 - src.y));
    float alpha = edgeIn * (1.0 - smoothstep(0.0, px, outside));
    if (outside > 0.0 && edgeIn > strip) { strip = edgeIn; stripAway = outside; }
    if (alpha <= 0.002) return;

    vec2 normal = normalize(nearSeed - gSeed[index]);  // out through the plate's nearest edge
    float closing = dot(moved - nearMoved, normal);
    float s = max(least, 0.0);
    float squeeze = 0.0, shade = 1.0;
    if (nearDense > kRiftDense[index] && closing > 0.0) {
        // This plate rides over its denser neighbour: its coast buckles.
        float grip = smoothstep(0.0, 0.004, closing) * oneEdge;
        float belt = min(0.015 + 2.0 * closing, 0.2);
        float spacing = belt / 4.0;
        if (s < belt) {
            float fall = 1.0 - s / belt;
            float env = fall * fall;
            squeeze = 1.6 * buckle * grip * s * env + 0.05 * spacing * buckle * grip * env * sin(kTurn * s / spacing);
            shade = 1.0 + 0.7 * buckle * grip * fall * sqrt(fall) * cos(kTurn * s / spacing);
        }
    }
    vec3 col = mirrored(toUV(plain - normal * squeeze)) * shade;
    // A trench where a lighter plate rides over this one (the lighter plates are already worked out).
    float trench = 0.0;
    for (int j = 0; j < 9; ++j) {
        if (j == index || gHere[j] <= 0.0 || kRiftDense[j] >= kRiftDense[index]) continue;
        float inJ = gInto[j];
        if (inJ >= 0.0 || inJ <= -0.25) continue;
        float closingJ = dot(moved - gMoved[j], normalize(gSeed[j] - gSeed[index]));
        if (closingJ > 0.0)
            trench = max(trench, exp(inJ / (0.004 + 0.5 * closingJ)) * smoothstep(0.0, 0.004, closingJ));
    }
    col *= 1.0 - 0.6 * buckle * trench;
    // A thin dark line just inside every coast.
    float coast = min(s, max(inFrame, 0.0));
    col *= 1.0 - 0.45 * exp(-(coast * coast) / (1.69 * line * line));
    if (lift != 0.0) col *= 1.0 + 0.2 * lift;
    // Hue shift (set B): each plate turned round the wheel, half a turn at most: all the same way (and
    // the new crust the other way, below) to the left, each plate its own way to the right.
    if (gHue != 0.0) col = turnHue(col, gHue * kHalfTurn * (gHue > 0.0 ? kRiftOwn[index] : 1.0));
    acc += (seen * alpha) * col;
    seen *= 1.0 - alpha;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float line = 1.0 / 1080.0;                                // a 1080-line pixel, for line widths
    float px = 1.0 / (1080.0 * max(uPixelScale, 1e-3));       // one real pixel, for soft edges
    float buckle = uDetail;
    gHue = (uKnob2.y - 0.5) * 2.0;
    gTurn = (uKnob2.z - 0.5) * 2.0;
    gFloat = (uKnob2.w - 0.5) * 2.0;

    // (1) Which plates are here, and how far each has drifted.
    float travel = 0.0015 + 0.2 * pow(uKnob.y, 2.5);  // how far a plate goes at full parting
    float parted = 0.08 + 0.92 * (0.5 - 0.5 * cos(kTurn * (uPhase + 0.25)));
    float widest = 0.5 * kRiftFastest * travel;       // the widest rift's half width at this drift
    gCount = min(kRiftPlates, 3 + int(ceil(18.0 * uKnob.x)));  // every plate with any of gHere
    for (int i = 0; i < kRiftPlates; ++i) {
        // Three plates at the left, twenty-one at the right, each new one growing in from nothing (the
        // rework, 16 Nov 2026: nine was the top, at what is now a third of the way; an old look is moved
        // there, so it shows the same plates).
        gHere[i] = i < 3 ? 1.0 : clamp(18.0 * uKnob.x + 3.0 - float(i), 0.0, 1.0);
        gWeight[i] = 3.0 * (1.0 - gHere[i]);
        gSeed[i] = vec2(kRiftSeed[i].x * uAspect / 1.7778, kRiftSeed[i].y);
        gMoved[i] = kRiftWay[i] * travel * parted;
        gInto[i] = -1e9;
    }

    // (4) The plates, lightest first (the one on top), each worked out only while something of the
    // pixel is still open. This also gives the two plates the pixel is nearest and the frame-edge strips.
    vec3 acc = vec3(0.0);
    float seen = 1.0, e1 = -1e9, e2 = -1e9, strip = 0.0, stripAway = 0.0;
    if (gCount <= 9) {  // the first nine in their own order (6, 0, 3, 7, 1, 4, 5, 2, 8)
        riftPlate9(6, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(0, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(3, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(7, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(1, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(4, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(5, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(2, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate9(8, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
    } else {
        riftPlate(18, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(16, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(6, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(11, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(0, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(20, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(9, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(3, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(13, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(7, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(1, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(17, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(10, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(4, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(19, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(5, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(14, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(2, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(12, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(8, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
        riftPlate(15, p, px, line, buckle, acc, seen, e1, e2, strip, stripAway);
    }

    // (2) and (3) The new crust, where no plate covers the pixel.
    vec3 crust = base;
    if (seen > 0.001) {
        // The two plates the pixel is nearest: its distance from the ridge midway between them.
        float ridgeAway = 0.5 * abs(max(-e1, 0.0) - max(-e2, 0.0));
        float away = mix(ridgeAway, stripAway, strip);
        float fold = 1.0 - abs(1.0 - mod(away / max(widest, px), 2.0));  // 0 at the ridge, 1 at the widest rift's coast
        float span = mix(1.0, 16.0, smoothstep(0.15, 0.5, uKnob.y));
        // The clock's rate (the engine's own curve for this recipe) and the two caps it sets.
        float top = max((uKnob.w - 0.75) * 4.0, 0.0);
        float rate = 0.02 * (uKnob.w + 5.25 * top * top);
        float sweep = (2.0 * 0.92 * kHalfTurn / kRiftFastest) * rate;  // the fastest `fold` changes, a second
        span = min(span, 2.5 / max(sweep, 1e-6));
        float band = max(span / 8.0, 1.25 * span * sweep);
        float age = 0.3 + max(span - 0.3, 0.0) * fold;
        float f = (age - 0.3) / band;
        float whole = floor(f);
        float edge = mix(0.5, 0.08, uKnob.z);
        float stepped = 0.3 + band * (whole + smoothstep(1.0 - edge, 1.0, f - whole));
        float shown = mix(age, stepped, smoothstep(0.0, 0.4, uKnob.z));
        float flipped = 0.5 - 0.5 * cos(kHalfTurn * (shown - 0.3) / band);  // 0 on even stripes, 1 on odd

        crust = pastAny(uv, shown);
        float ang = kHalfTurn * flipped * smoothstep(0.35, 1.0, uKnob.z);
        if (ang > 0.0) {
            vec3 lab = linearToLab(crust);
            lab.yz = turn(lab.yz, ang);
            crust = labToLinear(lab);
        }
        crust *= 1.0 + 0.10 * (1.0 - smoothstep(0.3, 1.3, shown));  // young crust a touch brighter
        // Knob 6 Ridge (effect upgrades train I, 13 Nov 2026): the new crust's heat. The old thin
        // warm line in the middle; toward the right the whole rift floor glows, hottest at the ridge
        // and cooling to the coast (`fold`, 0 at the ridge, 1 at the coast), the line itself white-hot
        // and three times as wide; toward the left the floor sinks into a cold dark trench, deepest
        // at the ridge, the line a dark blue seam. (A first cut widened the line alone: a hairline at
        // 270 lines, 0.0012 against the middle.)
        float side = (uKnob2.x - 0.5) * 2.0;
        float ridgeWide = 1.0 + abs(side) * 2.0;
        float ridge = exp(-(ridgeAway * ridgeAway) / (1.44 * line * line * ridgeWide * ridgeWide)) * (1.0 - strip);
        float floorHeat = (1.0 - fold) * abs(side);
        vec3 warm = crust * vec3(1.30, 1.08, 0.80) + vec3(0.012, 0.008, 0.004);
        if (side < 0.0) {
            crust *= mix(vec3(1.0), vec3(0.30, 0.34, 0.42), floorHeat);
            crust = mix(crust, mix(warm, crust * vec3(0.40, 0.45, 0.55), -side), 0.45 * ridge);
        } else {
            vec3 hot = crust * vec3(1.60, 1.25, 0.85) + vec3(0.03, 0.02, 0.01);
            crust = mix(crust, hot, 0.6 * floorHeat);
            crust = mix(crust, mix(warm, hot + vec3(0.03, 0.02, 0.01), side), min(0.45 * ridge * (1.0 + side), 1.0));
        }
    }
    if (gHue != 0.0 && seen > 0.001) crust = turnHue(crust, gHue * kHalfTurn * (gHue > 0.0 ? 1.0 : -1.0));
    return fadeIn(base, acc + seen * crust, a);
}

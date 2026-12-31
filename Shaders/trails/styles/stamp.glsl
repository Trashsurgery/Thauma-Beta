// Stamp, loop style 17 (src/styles/stamp.inc): instead of a smear, the trails are separate copies
// laid at even moments, like a strobe photograph of a runner. On the loop's own clock (so it
// follows the loop's pace and stops when it is frozen), copies a second (knob A: 2 to 10) times a
// second the new picture is laid into the memory whole; on every other pass only between (knob B,
// up to 30%) of it is, so the copies stand alone or sit on a faint smear. The memory keeps the
// brighter of itself and what is laid, and where the picture holds still it does not fade, so a
// still picture never pulses at the copies' rate. The four further knobs rest at 0, where Stamp
// is just that (13 Nov 2026, Athron: "tame and boring ... ways to get intensely weird"):
// - colour (C) lays each copy in its own hue (OkLab, at its own lightness, each a golden turn of
//   the colour wheel on from the last), so the row of copies reads as a spectrum;
// - scatter (D) sends the copies flying apart, each the way its hue points (the memory read from
//   behind where its colour sends it); scattered copies leave the loop's zoom and turn behind;
// - spiral (E) wheels the older copies round the loop's centre, the inner ones faster, and bends
//   the scatter's ways with the distance from it, so the copies curl off in whirlpools;
// - sink (F) shrinks the whole memory towards the loop's centre a little every pass, so older
//   copies fall away into a tunnel behind the newest.
// Two more knobs (15 Nov 2026, carrier rework, slots 7 and 8), resting at 0 as before:
// - copies on the beat (G) lays the copies on the music's beat instead of at copies a second:
//   one a bar, two, four (one a beat) or eight a bar as it turns up, never more than ten a second
//   (the music's beat runs whatever the loop's pace);
// - tip back (H) tips the older copies backwards about the picture's bottom edge, like cards
//   falling away: the higher a copy, the more it shrinks towards that edge, a little every pass.
// The picture shown is always the live picture over the memory. Written for Thauma.
float stampLight(vec3 c) { return linearToLab(max(c, vec3(0.0))).x; }

void styleStamp(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float rate = mix(2.0, 10.0, uStyleKnob.x);
    float before = uTime - max(uFrames, 0.0) / 60.0;
    float count = floor(uTime * rate);
    bool stamp = count != floor(before * rate) || before < 0.0;  // before < 0: the clock wrapped
    float onBeat = uStyleKnobGHI.x, tip = uStyleKnobGHI.y;
    if (onBeat > 0.0 && uBeat.x > 0.01) {  // no tempo at all: copies a second, as at 0
        float perBeat = exp2(min(floor(onBeat * 4.0), 3.0)) / 4.0;  // a quarter, half, one or two a beat
        float most = 10.0 / max(uBeat.x, 1e-3);                     // ten copies a second
        if (perBeat > most) perBeat = exp2(floor(log2(most)));
        float was = uBeat.y - uBeat.x * max(uFrames, 0.0) / 60.0;
        if (was < 0.0) was += 64.0;  // the beat count wraps every 64 beats, a whole number of bars
        count = floor(uBeat.y * perBeat);
        stamp = count != floor(was * perBeat);
    }
    float colour = uStyleKnob.z, scatter = uStyleKnob.w, spiral = uStyleKnobEF.x, sink = uStyleKnobEF.y;
    float share = stamp ? 1.0 : 0.3 * uStyleKnob.y;

    vec3 laid = n;
    if (colour > 0.0) {
        float hue = fract(count * 0.381966) * kTurn;
        vec3 lab = linearToLab(max(n, vec3(0.0)));
        float most = 0.18 * clamp(min(3.0 * lab.x, 2.5 * (1.0 - lab.x)), 0.0, 1.0);
        lab.yz = mix(lab.yz, most * vec2(cos(hue), sin(hue)), 0.85 * colour);
        laid = max(labToLinear(lab), vec3(0.0));
    }
    vec3 carried = m;
    float moved = max(max(smoothstep(0.0, 0.2, scatter), smoothstep(0.0, 0.2, sink)), smoothstep(0.0, 0.2, spiral));
    moved = max(moved, smoothstep(0.0, 0.2, tip));
    if (moved > 0.0) {
        vec3 lab = linearToLab(max(m, vec3(0.0)));
        vec2 p = toPlane(vUV), q = p - uCentre;
        float way = atan(lab.z, lab.y) + spiral * 16.0 * length(q);
        float coloured = smoothstep(0.02, 0.06, length(lab.yz));
        vec2 push = coloured * scatter * (10.0 / 1080.0) * max(uFrames, 0.0) * vec2(cos(way), sin(way));
        float whirl = spiral * 0.006 * max(uFrames, 0.0) / (0.15 + length(q));  // inner copies wheel faster
        vec2 from = uCentre + turn(q, -whirl) * (1.0 + 0.012 * sink * max(uFrames, 0.0)) - push;
        if (tip > 0.0) {  // tip back about the bottom edge: the higher, the more it shrinks towards it
            float up = from.y + 0.5, k = 1.0 + 0.008 * tip * max(uFrames, 0.0) * max(up, 0.0);
            from = vec2(uCentre.x + (from.x - uCentre.x) * k, up * k - 0.5);
        }
        carried = mix(m, fetch(uMemory, toUV(from)).rgb, moved);
    }
    float still = 1.0 - smoothstep(0.02, 0.08, abs(stampLight(n) - stampLight(m)));
    vec3 kept = mask * uLevel * carried * mix(uKeep, 1.0, still * (1.0 - moved));
    memory = max(kept, share * laid);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
}

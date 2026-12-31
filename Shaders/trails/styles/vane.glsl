// Vane, loop style 16 (src/styles/vane.inc): a one-way valve for trails. The memory fades as
// Wake's and keeps the brighter of itself and what joins it; the way each part of the new picture
// moved is read as Doppler reads it (lighter than the memory: arrived; darker: left; across the new
// picture's edge). The new picture joins only where that way lies within the width (knob A: 25 to
// 90 degrees either side) of the arrow (direction, knob B: right, up, left, down, round to right).
// The picture shown is the new picture as it is over the kept trails, so Vane only ever takes
// trails away and never adds a change the picture did not make. The reading comes from edges:
// thin and textured things leave whole trails, big flat shapes the trails of their front and back.
// Two further knobs rest at 0, where Vane is just that (13 Nov 2026, Athron: "ways to get
// intensely weird"):
// - sweep (C) turns the arrow round on the loop's clock at 0.15, 0.3 or 0.45 turns a second (steps,
//   never a slide: a clock term scaled by a knob would spin the arrow wildly while the knob turns),
//   so the trails it lets through fan out like a lighthouse beam;
// - wind (D) blows the kept trails along the arrow, up to six pixels of a 1080 line a pass, so they
//   stream off the way they were let through.
// Three more on slots 7 to 9 rest at 0 too (15 Nov 2026, carrier rework, Athron chose all three):
// - both ways (G) lets the opposite way through as well, up to as much as the arrow's own way, so
//   only movement along one line (up and down, say) leaves trails;
// - burst (H) crossfades to a second valve whose arrow points out from the loop's centre, turned by
//   the same angle (direction then reads out, round, in, round the other way); the two valves are
//   faded, never the arrows, so no seam opens where a blend of arrows would cancel. Wind follows it;
// - fill (I) reads the movement over 8 up to 48 pixels off the engine's soft copy of the new picture
//   (made only while fill is up), so soft, blurry movement (a glow, a face on camera) reads and
//   leaves broad trails, while lines thinner than the reading fade out of them. The soft copy holds
//   no paint or silhouette, so those read only at fill 0.
// None of them can brighten the memory: Vane still only takes trails away.
// Written for Thauma.
float vaneLight(vec3 c) { return linearToLab(max(c, vec3(0.0))).x; }

// The new picture's lightness at uv, read off the soft copy over `radius` (fill above 0).
float vaneSoft(vec2 uv, float radius) { return vaneLight(softPicture(toUV(turn(toPlane(uv), -uSpinIn)), radius)); }

// How much a way `along` the arrow (cosine) lets through: the arrow's cone, and with `both` its opposite.
float vaneGate(float along, float c, float both) {
    float top = mix(c, 1.0, 0.5);
    float gate = smoothstep(c, top, along);
    if (both > 0.0) gate = max(gate, both * smoothstep(c, top, -along));
    return gate;
}

void styleVane(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float both = uStyleKnobGHI.x, burst = uStyleKnobGHI.y, fill = uStyleKnobGHI.z;
    float px = mix(8.0, 48.0, fill);
    vec2 reach = vec2(px / 1080.0) / vec2(uAspect, 1.0);
    // The soft copy holds the picture without paint or silhouette, so fill fades in over its first
    // quarter (sharp reading to soft), never a switch a knob jittering about 0 could flip each pass.
    float soft = min(1.0, 4.0 * fill);
    vec2 slope = vec2(0.0);
    if (soft < 1.0)
        slope = vec2(vaneLight(newPicture(vUV + vec2(reach.x, 0.0), uSpinIn)) - vaneLight(newPicture(vUV - vec2(reach.x, 0.0), uSpinIn)),
                     vaneLight(newPicture(vUV + vec2(0.0, reach.y), uSpinIn)) - vaneLight(newPicture(vUV - vec2(0.0, reach.y), uSpinIn)));
    if (soft > 0.0) {  // the reading spread wider, off the soft copy, so soft movement reads too
        float radius = 0.25 * px / 1080.0;
        vec2 wide = vec2(vaneSoft(vUV + vec2(reach.x, 0.0), radius) - vaneSoft(vUV - vec2(reach.x, 0.0), radius),
                         vaneSoft(vUV + vec2(0.0, reach.y), radius) - vaneSoft(vUV - vec2(0.0, reach.y), radius));
        slope = mix(slope, wide, soft);
    }
    float change = vaneLight(n) - vaneLight(m);
    float edge = length(slope);
    float sure = smoothstep(0.03, 0.15, abs(change)) * smoothstep(0.02, 0.1, edge);
    vec2 way = -sign(change) * slope / max(edge, 1e-4);
    float sweep = uStyleKnob.z, wind = uStyleKnob.w;
    float a = kTurn * (uStyleKnob.y + 0.15 * ceil(3.0 * sweep) * uTime);
    float c = cos(radians(mix(25.0, 90.0, uStyleKnob.x)));
    vec2 arrow = vec2(cos(a), sin(a));
    float pass = vaneGate(dot(way, arrow), c, both);
    if (burst > 0.0) {  // the arrow out from the centre, turned by the same angle: a second valve, crossfaded
        vec2 from = toPlane(vUV) - uCentre;
        vec2 ray = turn(from / max(length(from), 1e-4), a);
        pass = mix(pass, vaneGate(dot(way, ray), c, both), burst);
        arrow = mix(arrow, ray, burst);
    }
    pass *= sure;
    vec3 carried = m;
    if (wind > 0.0) {  // read from upwind
        vec2 back = wind * (6.0 / 1080.0) * max(uFrames, 0.0) * arrow;
        carried = texture(uMemory, toUV(toPlane(vUV) - back)).rgb;
    }
    vec3 kept = mask * survivor(0, carried, n);  // fades as Wake's (0), so a later number change needs no edit here
    memory = max(kept, pass * n);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
}

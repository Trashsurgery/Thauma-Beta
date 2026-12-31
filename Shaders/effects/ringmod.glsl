// Ringmod (ring modulation on the picture): the picture times a slow carrier that swings between
// plus and minus one. Where the carrier is up the picture shows as it is; where it is down the
// picture turns to its negative, every channel flipped about mid-grey so the hues flip too; at the
// crossings between it fades through grey. The picture and its negative interleave in soft bands
// (stripes, rings or a checker) that drift, once round in 8 seconds, with the hollow, metallic
// quality ring-modulated sound has. Never a hard-edged screen. Negative flips the whole frame and
// the screens gate brightness, always positive; Ringmod's carrier is signed and smooth. The flip
// is made on the square root of the light, so mid-grey sits where the eye puts it. Knob A carrier
// (half a cycle, to eight cycles across the frame), knob B swing (none, to the full swing), knob C
// angle (stripes and checker: half a turn), knob D shape. The amount fades it in. Thauma's own
// maths (ring modulation: signal times a signed carrier).
// Knob D shape morphs (15 Nov 2026, Athron's test notes; it picked one of three): stripes, rings,
// checker, diamonds, spiral, hexagons, waves (bent stripes), spokes, each pure at its own eighth of
// the knob (an old look's choice opens there, look format 19) and blending into the next between.

// The carrier for one shape: cyc cycles across the frame per colour, drifting.
vec3 ringmodCarrier(int shape, vec2 p, vec2 along, vec3 cyc, float drift) {
    vec2 across = vec2(-along.y, along.x);
    float x = dot(p, along), y = dot(p, across);
    float r = length(p), th = atan(p.y, p.x + 1e-12);  // (atan(0, 0) is undefined)
    if (shape == 1) return cos(kTurn * cyc * r * 2.0 - drift);
    if (shape == 2) return cos(kTurn * cyc * x + drift) * cos(kTurn * cyc * y + drift);
    if (shape == 3) return cos(kTurn * cyc * (abs(x) + abs(y)) * 2.0 - drift);             // diamonds
    if (shape == 4) return cos(kTurn * cyc * r * 2.0 + 3.0 * th - drift);                    // a three-armed spiral
    if (shape == 5) {                                                                          // hexagons
        vec2 a = abs(vec2(x, y));
        return cos(kTurn * cyc * max(0.8660254 * a.x + 0.5 * a.y, a.y) * 2.0 - drift);
    }
    if (shape == 6) return cos(kTurn * cyc * (x + 0.06 * sin(kTurn * 1.5 * y)) + drift);     // bent stripes
    if (shape == 7) {                                                                          // spokes
        // Whole numbers of spokes only (no seam where the angle wraps), blended between them.
        vec3 n = max(4.0 * cyc, vec3(2.0)), n0 = floor(n);
        return mix(cos(n0 * th + drift), cos((n0 + 1.0) * th + drift), n - n0);
    }
    return cos(kTurn * cyc * x + drift);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv) / uAspect;  // screen widths from the centre
    float cycles = 0.5 * pow(16.0, uKnob.x);
    float a = uKnob.z * 0.5 * kTurn;
    vec2 along = vec2(cos(a), sin(a));
    // Knob 7 Tune (effect upgrades train J, 13 Nov 2026): the carrier's drift locked to the bar
    // (common.glsl tunePhase); its own eight-second clock in the middle.
    float drift = (tunePhase(uPhase, uChoice2.y) + uDetail - 0.5) * kTurn;
    // Knob 6 Colour Split (effect upgrades train F, 13 Nov 2026): each colour's carrier at its own
    // pitch, red 30% lower and blue 30% higher at the right, the other way round at the left, one
    // carrier for all three in the middle.
    float split = (uKnob2.x - 0.5) * 0.6;
    vec3 cyc = cycles * vec3(1.0 - split, 1.0, 1.0 + split);
    float sh = clamp(uKnob.w * 8.0 - 0.5, 0.0, 7.0);
    int s0 = int(floor(sh));
    float sf = smoothstep(0.0, 1.0, sh - float(s0));
    vec3 k = ringmodCarrier(s0, p, along, cyc, drift);
    if (sf > 0.0) k = mix(k, ringmodCarrier(min(s0 + 1, 7), p, along, cyc, drift), sf);
    k = mix(vec3(1.0), k, uKnob.y);
    vec3 v = sqrt(max(base, vec3(0.0)));
    vec3 m = max(vec3(0.0), 0.5 + (v - 0.5) * k);
    return fadeIn(base, m * m, uAmount);
}

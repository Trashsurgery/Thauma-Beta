// Mandala: a quasicrystal, three to nine waves laid across each other at even angles.
// Their sum never repeats, but keeps the symmetry of their count.
// Knob A sets the count (each new wave grows in from nothing, and the angles spread to make
// room for it); knob B sharpens the soft pattern into crisp shapes.
// Contrast is held as waves are added (16 Nov 2026, docs/design/mandala.md): the sum is scaled by
// its typical swing (the square root of three times the summed weights squared, which is exactly
// three at three waves) rather than by its peak, so more waves add detail instead of averaging to
// grey. Sharpness 0 is a soft but readable pattern (edge 0.3 wide, was 0.5); the knob still ends crisp.
// Travel moves every wave together, so the pattern breathes in and out of its centre;
// its own clock gives each wave a slight shimmer.
// Knob C (gMore.x), lines: the filled pattern gives way to thin lines along its edges. Knob D (gMore.y),
// levels: one to six sets of those lines, like a contour map (27 Dec 2026). The first line stays on the
// pattern's edge; turning levels up draws the lines closer together, so new ones open out of the pattern's
// peaks and hollows and none jumps in. Levels does nothing while lines is at 0.

// How fast the waves' sum climbs across q: the loop of shapeMandala once more, for the lines only, so the filled
// pattern pays nothing for it. A change to the waves goes in both.
float mandalaClimb(vec2 q, float count, float travel, float clock) {
    vec2 grad = vec2(0.0);
    for (int j = 0; j < 9; ++j) {
        float w = clamp(count - float(j), 0.0, 1.0);
        if (w <= 0.0) break;
        float angle = kHalfTurn * float(j) / count;
        vec2 dir = vec2(cos(angle), sin(angle));
        float phase = kTurn * travel + 0.3 * loopWave(clock, 5 + j, float(j));
        grad -= w * kTurn * sin(kTurn * dot(q, dir) + phase) * dir;
    }
    return length(grad);
}

float shapeMandala(vec2 q, vec2 k, float travel, float clock, float aa) {
    float count = 3.0 + 6.0 * k.x;
    float sum = 0.0, weight2 = 0.0;
    for (int j = 0; j < 9; ++j) {
        float w = clamp(count - float(j), 0.0, 1.0);
        if (w <= 0.0) break;
        float angle = kHalfTurn * float(j) / count;
        vec2 dir = vec2(cos(angle), sin(angle));
        float phase = kTurn * travel + 0.3 * loopWave(clock, 5 + j, float(j));
        sum += w * cos(kTurn * dot(q, dir) + phase);
        weight2 += w * w;
    }
    float v = 0.5 + 0.5 * sum / sqrt(3.0 * weight2);
    float halfWidth = max(mix(0.3, 0.03, k.y), 2.0 * aa);
    float filled = smoothstep(0.5 - halfWidth, 0.5 + halfWidth, v);
    if (gMore.x <= 0.0) return filled;
    float levels = 1.0 + 5.0 * gMore.y;
    float off = abs(fract((v - 0.5) * levels + 0.5) - 0.5);  // to the nearest line, in levels
    float slope = max(0.5 * levels * mandalaClimb(q, count, travel, clock) / sqrt(3.0 * weight2), 1e-4);  // levels per unit of q
    const float width = 0.012;
    float blunt = 1.0 - k.y;  // sharpness still sharpens the lines
    // How far away the line is. The pattern bends too: counting that in keeps a line whole where two of them meet
    // and the slope is nothing.
    float away = 2.0 * off / (slope + sqrt(slope * slope + 24.0 * levels * off));
    float blur = aa + 0.03 * blunt * blunt * blunt;
    float line = lineOf(away, width, blur);
    // Lines closer together than two pixels go over into their even grey, so they never shimmer.
    line = mix(line, clamp(2.0 * (width + 0.75 * blur) * slope, 0.0, 1.0), smoothstep(0.25, 0.5, aa * slope));
    return mix(filled, line, gMore.x);
}

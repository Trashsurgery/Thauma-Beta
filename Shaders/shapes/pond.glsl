// Pond: ripples spreading from two to four slowly circling sources, crossing each other.
// Knob A sets the number of sources (the third and fourth fade in); knob B the ring spacing.
// Travel sends the ripples outwards.
// Crisper since 16 Nov 2026 (docs/design/pond.md): each source's ripple fades with distance, so the
// rings round each source read as its own centre, and the sum is divided by its own size, so adding
// sources keeps the contrast instead of greying it. The crests then get a crisp edge (about a pixel
// and a half wide, wider only when the rings get so fine they would shimmer) over a soft glow, so
// the troughs keep some depth. Where two ripples cancel, the crests jump half a ring; there the
// edge softens (by the waves' quarter-turn partner, the swell), so the jump reads as a soft
// meeting, not a cut. Ring spacing and source paths are as before.
// Knob C (gMore.x) is the distance between the sources (27 Dec 2026): pulled in to one centre at the bottom,
// as today in the middle, seven times as far out at the top, where their rings cross as a lattice. Past the
// middle each source's rings are taken back by as far as it has moved out, so the pattern opens up round the
// centre of the picture instead of racing past it.
float shapePond(vec2 q, vec2 k, float travel, float clock, float aa) {
    float sources = 2.0 + 2.0 * k.x;
    float spacing = mix(0.6, 3.0, k.y);
    float height = 0.0, side = 0.0, size = 0.0;
    for (int i = 0; i < 4; ++i) {
        float w = i < 2 ? 1.0 : clamp(sources - float(i), 0.0, 1.0);
        if (w <= 0.0) continue;
        float a = float(i) * kTurn * 0.25 + 0.4 + 0.6 * loopWave(clock, 13 + 4 * i, float(i));
        vec2 s = vec2(cos(a), sin(a)) * vec2(1.2, 0.75);
        float beyond = 0.0;
        if (gMore.x != 0.5) {
            float apart = gMore.x < 0.5 ? 2.0 * gMore.x : 1.0 + 12.0 * (gMore.x - 0.5);
            beyond = max(apart - 1.0, 0.0) * length(s);
            s *= apart;
        }
        float r = length(q - s);
        float amp = w / (0.35 + r);  // nearer sources speak louder
        float phase = kTurn * (r * spacing - travel);
        if (beyond > 0.0) phase = kTurn * ((r - beyond) * spacing - travel);
        height += amp * cos(phase);
        side += amp * sin(phase);
        size += amp * amp;
    }
    float norm = inversesqrt(size);
    height *= norm;  // -1..1 near a source, up to about 2 where four agree; the same spread whatever the count
    float swell = length(vec2(height, side * norm));  // near 0 where the ripples cancel
    float edge = max(max(1.5 * aa * kTurn * spacing, 0.04), 0.5 * (1.0 - smoothstep(0.0, 0.8, swell)));
    float crest = smoothstep(0.25 - edge, 0.25 + edge, height);
    float glow = smoothstep(-1.0 - edge, 1.0 + edge, height);
    return max(crest, 0.45 * glow);
}

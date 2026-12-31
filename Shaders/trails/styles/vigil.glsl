// Vigil, loop style 12 (src/styles/vigil.inc): each pass the memory steps a small fixed way towards
// the new picture, never past it, however far away the picture is (a running median), so something
// passing through hardly moves it while something that stays is reached, and stays. A full change
// takes the time Wake takes to fall to 5% at the same amount, times the patience (knob A: a quarter
// to sixteen times, twice in the middle). Lean (knob B) tilts the up step against the down step:
// low, it remembers the darkest each part has been lately; high, the brightest. The memory never
// adds the picture, so nothing piles up; the blend lays it under the picture as for Wake. Knobs G to
// I (ghosts, hold room, reveal) since 15 Nov 2026 (docs/design/carry-vigil.md). Written for Thauma.
void styleVigil(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float fall = uKeep > 1e-6 ? clamp(log(uKeep) / log(0.05), 0.0, 1.0) : 1.0;  // log(uKeep) already carries uFrames
    float step = fall / (2.0 * exp2((uStyleKnob.x - 0.5) * 6.0));
    // Knobs C to F (13 Nov 2026; docs/design/carry-older-knobs.md), each only above 0: patches (D)
    // gives blotches a patience of their own, up to eight times shorter or longer; slope (E) makes
    // it grow across the screen, short at the left; colour lag (F) gives red, green and blue their
    // own; vanish (C) shows the still memory over the moving picture, so what moves disappears.
    // The steps only change size, never sign, so the memory still never passes the picture.
    if (uStyleKnob.w > 0.0) step *= exp2(3.0 * uStyleKnob.w * (2.0 * softNoise(gl_FragCoord.xy / 90.0, 0x7du) - 1.0));
    if (uStyleKnobEF.x > 0.0) step *= exp2(3.0 * uStyleKnobEF.x * (1.0 - 2.0 * vUV.x));
    // Hold room (knob H, 15 Nov 2026; docs/design/carry-vigil.md): the step shrinks to nothing at the
    // top, so the room stops learning and stays as it was; whatever moves or turns up after stands out.
    if (uStyleKnobGHI.y > 0.0) step *= 1.0 - uStyleKnobGHI.y;
    vec3 steps = vec3(2.0 * step);
    if (uStyleKnobEF.y > 0.0) steps *= exp2(2.0 * uStyleKnobEF.y * vec3(1.0, 0.0, -1.0));
    vec3 up = steps * uStyleKnob.y, down = steps * (1.0 - uStyleKnob.y);
    vec3 carried = min(m, vec3(uLimit));
    vec3 still = mask * (carried + clamp(n - carried, -down, up));
    memory = still;
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) shown += uBlendW[i] * shownBlend(uBlend[i], still, n);
    if (uStyleKnob.z > 0.0) shown = mix(shown, still, uStyleKnob.z);
    // Reveal (I) and ghosts (G), 15 Nov 2026: both read only how far the new picture is from the
    // still memory this pass, and change only what is shown, never the memory, so nothing feeds back
    // and a flash shows no more often than the picture itself flashes. Reveal fades the room to black
    // and keeps only what differs from it, in its own colours. Ghosts lays a pale, cool-tinted,
    // see-through veil wherever the picture differs from the room, brighter where the new picture is
    // light, faint (a third) where it is dark, so a mover that just left glows faintly too; screened
    // over what is shown, so it only ever lightens and never passes white unless the picture already
    // does. With vanish up it is all that is left of the movers.
    if (uStyleKnobGHI.x > 0.0 || uStyleKnobGHI.z > 0.0) {
        vec3 gap = abs(n - still);
        float moving = smoothstep(0.03, 0.25, max(gap.r, max(gap.g, gap.b)));
        if (uStyleKnobGHI.z > 0.0) shown = mix(shown, n * moving, uStyleKnobGHI.z);
        if (uStyleKnobGHI.x > 0.0) {
            float light = clamp(dot(n, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
            vec3 ghost = vec3(0.70, 0.86, 1.0) * (0.35 + 0.65 * light) * (0.75 * moving * uStyleKnobGHI.x);
            shown = max(shown, 1.0 - (1.0 - clamp(shown, 0.0, 1.0)) * (1.0 - ghost));
        }
    }
}

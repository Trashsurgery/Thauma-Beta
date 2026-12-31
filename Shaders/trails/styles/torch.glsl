// Torch, loop style 20 (src/styles/torch.inc): the live picture carries a lamp through a dark hall
// of stored past. The lamp is the new picture's lightness softened over the reach (knob A: 2% to
// 50% of the screen's height, read from the engine's soft copy of the new picture at the level of
// that size, one read); the past is shown only under it. Freeze (knob B) is how well the past is
// kept: at zero it fades as Classic's does (the memory is then exactly Wake's), at the top nothing
// fades, lit or not, so a hall of everything that happened waits in the dark for the lamp to find
// it. Burn (knob C, rests at 0) makes the lit past die fast whatever freeze holds (up to seven
// times Classic's fade under the lamp, keep^(1 - freeze + 6 burn) where the lamp is full) and
// glow hot on its way out: the light that dies this pass is shown once as flame colour, never kept,
// so nothing can run away. Smoke (knob D, rests at 0) reads the lit memory from below itself, up to
// 0.012 screen heights a pass, so what burns rises off the lights. Shadow (knob E, rests at 0) shows
// the past under the lamp as its negative: a lit field with the trails cut dark out of it. The lamp is
// the present's own light softened, so it rises and falls only when the present does: Torch can make
// a change the source makes bigger, never add one. Written for Thauma.
// 15 Nov 2026 (1.1, docs/design/carry-torch.md), three more knobs in the loop's slots 7 to 9, each
// resting at 0 where Torch is exactly as before. Colour (7): the past takes the colour of the light
// that falls on it (white where the beam lights a dark part). Beam (8): a round searchlight, its radius
// 0.12 to 0.6 screen heights as the reach grows, drifts slowly round the screen on its own (a figure
// of two swings, about 22 and 28 seconds long on the loop's clock), so the past turns up even under a
// dark or still picture; it is itself faintly seen (0.12 of the trails' limit, moving too slowly to
// flash).
// Flicker (9): the lamp licks and wavers like a flame: two slow waves (0.41 and 0.57 a second at
// Yin-Yang's middle, under 1.5 at its top of 2.5) bend its reach and where it ends; the whole lamp
// never pulses, so no flash is added. With burn up, the lit past's fade follows those waves too (it
// only ever fades). Colour at its top tints burn's flame as well.
void styleTorch(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    float reach = mix(0.02, 0.50, uStyleKnob.x * uStyleKnob.x);
    float freeze = uStyleKnob.y, burn = uStyleKnob.z, smoke = uStyleKnob.w, shadow = uStyleKnobEF.x;
    float colour = uStyleKnobGHI.x, beam = uStyleKnobGHI.y, flicker = uStyleKnobGHI.z;
    vec2 p = toPlane(vUV);
    // Flicker: two slow travelling waves bend the lamp's reach and edge (rates in 1024ths so the
    // wrap of the loop's clock never jumps).
    float waver = flicker > 0.0 ? flicker * (0.6 * sin(9.0 * p.x - 13.0 * p.y + kTurn * uTime * (584.0 / 1024.0)) +
                                             0.4 * sin(-7.0 * p.x - 17.0 * p.y + kTurn * uTime * (420.0 / 1024.0) + 2.0))
                                : 0.0;
    vec3 light = max(softPicture(vUV, reach * (1.0 + 0.5 * waver)), vec3(0.0));
    float lamp = linearToLab(light).x;
    float lit = smoothstep(0.02, 0.15, lamp * (1.0 + waver));
    float haze = 0.0;  // the beam itself, faintly seen, as a torch's light in dusty air
    if (beam > 0.0) {
        vec2 at = vec2(0.4 * uAspect * sin(kTurn * uTime * (47.0 / 1024.0)), 0.32 * sin(kTurn * uTime * (37.0 / 1024.0) + 1.0));
        float radius = mix(0.12, 0.6, uStyleKnob.x) * (1.0 + 0.25 * waver);
        haze = beam * (1.0 - smoothstep(0.45 * radius, radius, length(p - at)));
        lit = max(lit, haze);
    }
    // Smoke: under the lamp the memory is read from below, so what burns rises; at rest, here.
    float rise = 0.012 * smoke * lit * uFrames;
    vec3 past = rise > 0.0 ? texture(uMemory, vUV - vec2(0.0, rise)).rgb : m;
    // log(uKeep) already carries uFrames, so a power of uKeep fades alike at any copy rate.
    float power = (1.0 - freeze) + 6.0 * burn * lit;
    float keep = uKeep > 0.0 ? pow(uKeep, power) : 0.0;
    vec3 kept = mask * uLevel * keep * past;
    // The flame: what burn takes off the lit past this pass, shown once in hot colours.
    vec3 flame = burn * lit * lum(past) * max(0.0, uKeep - keep) * vec3(1.0, 0.55, 0.2) * mask * uLevel;
    vec3 seen = kept * lit + flame + vec3(0.12 * uLimit * haze * mask * uLevel);
    // Shadow: the lit field at half the trails' limit, with the past cut dark out of it at twice
    // its strength, so a trail at a quarter of the limit is already black.
    vec3 negative = lit * max(vec3(0.5 * uLimit) - 2.0 * kept, vec3(0.0));
    seen = mix(seen, negative, shadow);
    // Colour: what is shown is lit in the lamp's own colour (as white things under a coloured light),
    // never brighter than its brightest part was; where the lamp is too dark to have a colour (the
    // beam over a dark part), the light is white.
    if (colour > 0.0) {
        float top = max(light.r, max(light.g, light.b));
        vec3 tint = mix(vec3(1.0), light / max(top, 1e-4), smoothstep(0.02, 0.1, lamp));
        seen = mix(seen, max(seen.r, max(seen.g, seen.b)) * tint, colour);
    }
    memory = vec3(0.0);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) {
        memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown += uBlendW[i] * shownBlend(uBlend[i], seen, n);
    }
}

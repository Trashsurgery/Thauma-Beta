// Galaxy, loop style 22 (src/styles/galaxy.inc), the join: Wake's. The style's whole work is in
// the carry (galaxy-point.glsl), where the old memory turns; the memory then fades and joins the
// new picture exactly as Classic does, so Galaxy at swirl zero is Classic. Written for Thauma.
//
// Star colour (knob I, 15 Nov 2026, rests at 0 where it changes nothing): what is SHOWN of the
// memory takes the colours of a galaxy by age, its age read from its brightest colour channel
// against the trails' limit (not its lightness, so a fresh deep blue or violet still counts as
// fresh): the freshest trails keep their own colour, older ones turn gold, then rose, then blue,
// the oldest violet. The lightness stays as it was, and the memory itself is never tinted, so nothing
// builds up pass after pass and it cannot add a flash.
void styleGalaxy(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    vec3 kept = mask * survivor(0, m, n);  // Wake's faded memory, Auto level included
    vec3 seen = kept;
    if (uStyleKnobGHI.z > 0.0) {
        float light = lum(kept);
        float age = 1.0 - clamp(max(kept.r, max(kept.g, kept.b)) / max(uLimit, 1e-3), 0.0, 1.0);
        // Gold, rose, blue, violet: neighbours round the colour wheel, so the walk never passes grey.
        float t = 3.0 * age;
        vec3 hue = t < 1.0 ? mix(vec3(1.0, 0.6, 0.1), vec3(1.0, 0.3, 0.6), t)
                 : t < 2.0 ? mix(vec3(1.0, 0.3, 0.6), vec3(0.15, 0.35, 1.0), t - 1.0)
                           : mix(vec3(0.15, 0.35, 1.0), vec3(0.6, 0.1, 1.0), t - 2.0);
        seen = mix(kept, light * hue / max(lum(hue), 1e-3), uStyleKnobGHI.z * smoothstep(0.02, 0.15, age));
    }
    memory = vec3(0.0);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) {
        memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown += uBlendW[i] * shownBlend(uBlend[i], seen, n);
    }
}

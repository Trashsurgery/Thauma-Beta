// Pockets, loop style 19 (src/styles/pockets.inc): the memory joins and is shown as Wake's; what
// makes Pockets is where it is read from (pockets_point.glsl). Written for Thauma.
void stylePockets(vec3 m, vec3 n, float mask, out vec3 memory, out vec3 shown) {
    vec3 kept = mask * survivor(0, m, n);  // fades as Wake's (0), so a later number change needs no edit here
    memory = vec3(0.0);
    shown = vec3(0.0);
    for (int i = 0; i < uBlendCount; ++i) {
        memory += uBlendW[i] * loopBlend(uBlend[i], kept, n);
        shown += uBlendW[i] * shownBlend(uBlend[i], kept, n);
    }
}

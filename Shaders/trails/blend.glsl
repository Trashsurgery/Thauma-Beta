// Contrast blends in perceptual lightness, as in the shape mixer. Explicit endpoint rules
// keep dodge/burn finite even at black/white. These modes never run inside the memory loop.
vec3 toBlendLightness(vec3 y) {
    vec3 cube = 1.16 * pow(max(y, vec3(0.0)), vec3(1.0 / 3.0)) - 0.16;
    return mix(9.033 * y, cube, step(vec3(0.008856), y));
}
vec3 fromBlendLightness(vec3 l) {
    vec3 t = (l + 0.16) / 1.16;
    return mix(l / 9.033, t * t * t, step(vec3(0.08), l));
}
vec3 contrastBlend(int mode, vec3 under, vec3 over) {
    vec3 u = toBlendLightness(clamp(under, 0.0, 1.0)), o = toBlendLightness(clamp(over, 0.0, 1.0)), r;
    for (int i = 0; i < 3; ++i) {
        if (mode == 9) r[i] = u[i] < 0.5 ? 2.0 * u[i] * o[i] : 1.0 - 2.0 * (1.0 - u[i]) * (1.0 - o[i]);
        else if (mode == 19) r[i] = o[i] < 0.5 ? 2.0 * u[i] * o[i] : 1.0 - 2.0 * (1.0 - u[i]) * (1.0 - o[i]);
        else if (mode == 10) r[i] = (1.0 - 2.0 * o[i]) * u[i] * u[i] + 2.0 * o[i] * u[i];
        else if (mode == 11) r[i] = u[i] <= 0.0 ? 0.0 : (o[i] >= 1.0 ? 1.0 : min(1.0, u[i] / (1.0 - o[i])));
        else r[i] = u[i] >= 1.0 ? 1.0 : (o[i] <= 0.0 ? 0.0 : max(0.0, 1.0 - (1.0 - u[i]) / o[i]));
    }
    return fromBlendLightness(r) + max(under - vec3(1.0), vec3(0.0));
}

vec3 blendTrails(int mode, vec3 under, vec3 over) {
    mode = mode % 23;
    vec3 u = min(under, vec3(1.0)), o = clamp(over, 0.0, 1.0);
    if (mode == 0) return under + over;
    if (mode == 1) return under + o - u * o;
    if (mode == 2) return max(under, over);
    if (mode == 3) return mix(under, over, smoothstep(0.02, 0.25, lum(over)));
    if (mode == 4) return abs(under - over);
    if (mode == 5) return max(under + o - 2.0 * u * o, vec3(0.0));
    if (mode == 6) return max(under - over, vec3(0.0));
    if (mode == 7) return under * over;
    if (mode == 8) return min(under, over);
    if (mode <= 12 || mode == 19) return contrastBlend(mode, under, over);
    vec3 lu = linearToLab(max(under, vec3(0.0))), lo = linearToLab(max(over, vec3(0.0)));
    if (mode == 13) return max(labToLinear(vec3(lu.x, lo.yz * min(1.0, lu.x / max(lo.x, 1e-4)))), vec3(0.0));
    if (mode == 14) return max(labToLinear(vec3(lo.x, lu.yz * min(1.0, lo.x / max(lu.x, 1e-4)))), vec3(0.0));
    if (mode == 15) return under * clamp(lo.x, 0.0, 1.0);
    if (mode == 16) return mix(under, over, smoothstep(0.35, 0.65, lo.x));
    if (mode == 17) return mix(under, over, clamp(lo.x, 0.0, 1.0));
    if (mode == 20) {
        float chroma = length(lo.yz);
        vec2 ab = chroma > 1e-6 ? lo.yz * length(lu.yz) / chroma : lu.yz;
        return mix(under, labToLinear(vec3(lu.x, ab)), smoothstep(0.02, 0.06, chroma));
    }
    if (mode == 21) return under * (1.0 + 2.0 * lum(min(over, vec3(1.0))));
    return over;  // over and mix
}


// What the trails read where the memory has moved past the picture's edge. Joined between
// common.glsl and carry.glsl or stage.glsl only for an edge other than black (or a fade between
// edges); the black programs are built without this file, so a black edge reads exactly as it
// did before the edge control. Inside the picture every edge reads the same as black.
//   0 black: nothing (the picture's outside is black)
//   1 fold:  mirrored back at each edge line, so the edge pixel shows twice and there is no seam
//   2 tile:  wraps round to the other side
//   3 smear: the nearest edge pixel
// The rule is applied to the read point and to every texel a read takes, so a read that straddles
// the edge never mixes in black.

uniform float uEdgeW[4];  // how much of each edge shows: one of them, or several while a change fades

// A picture coordinate (0..1 inside) brought back inside by edge `e`; inside it is left alone.
float edgeCoord(float u, int e) {
    if (u >= 0.0 && u <= 1.0) return u;
    if (e == 1) return 1.0 - abs(1.0 - mod(u, 2.0));
    if (e == 2) return fract(u);
    return clamp(u, 0.0, 1.0);
}

vec2 edgeUV(vec2 uv, int e) { return vec2(edgeCoord(uv.x, e), edgeCoord(uv.y, e)); }

// A texel number along a side of `n` texels brought back inside by edge `e`.
int edgeTexel(int c, int n, int e) {
    if (c >= 0 && c < n) return c;
    if (e == 1) {
        int m = c % (2 * n);
        if (m < 0) m += 2 * n;
        return m < n ? m : 2 * n - 1 - m;
    }
    if (e == 2) {
        int m = c % n;
        return m < 0 ? m + n : m;
    }
    return clamp(c, 0, n - 1);
}

vec4 edgeTexelFetch(sampler2D t, ivec2 c, ivec2 size, int e) {
    return texelFetch(t, ivec2(edgeTexel(c.x, size.x, e), edgeTexel(c.y, size.y, e)), 0);
}

// The smooth read by one edge. Where its four texels are all inside, the card reads it as before.
vec4 edgeSmoothRead(sampler2D t, vec2 uv, int e) {
    if (e == 0) return fetch(t, uv);
    uv = edgeUV(uv, e);
    ivec2 size = textureSize(t, 0);
    vec2 halfTexel = 0.5 / vec2(size);
    if (all(greaterThanEqual(uv, halfTexel)) && all(lessThanEqual(uv, 1.0 - halfTexel))) return texture(t, uv);
    vec2 f = uv * vec2(size) - 0.5;
    vec2 cell = floor(f);
    vec2 w = f - cell;
    ivec2 b = ivec2(cell);
    vec4 a00 = edgeTexelFetch(t, b, size, e), a10 = edgeTexelFetch(t, b + ivec2(1, 0), size, e);
    vec4 a01 = edgeTexelFetch(t, b + ivec2(0, 1), size, e), a11 = edgeTexelFetch(t, b + ivec2(1, 1), size, e);
    return mix(mix(a00, a10, w.x), mix(a01, a11, w.x), w.y);
}

// The sharp read (as sharpFetch in common.glsl) by one edge.
vec4 edgeSharpRead(sampler2D t, vec2 uv, int e) {
    if (e == 0) return sharpFetch(t, uv);
    uv = edgeUV(uv, e);
    ivec2 size = textureSize(t, 0);
    vec2 f = uv * vec2(size) - 0.5;
    vec2 cell = floor(f);
    vec2 frac = f - cell;
    ivec2 base = ivec2(cell);
    float wx[6], wy[6];
    float sx = 0.0, sy = 0.0;
    for (int i = 0; i < 6; ++i) {
        wx[i] = sincWeight(frac.x - float(i - 2));
        wy[i] = sincWeight(frac.y - float(i - 2));
        sx += wx[i];
        sy += wy[i];
    }
    vec4 sum = vec4(0.0), lo = vec4(1e9), hi = vec4(-1e9);
    for (int j = 0; j < 6; ++j) {
        for (int i = 0; i < 6; ++i) {
            vec4 v = edgeTexelFetch(t, base + ivec2(i - 2, j - 2), size, e);
            sum += wx[i] * wy[j] * v;
            if ((i == 2 || i == 3) && (j == 2 || j == 3)) {
                lo = min(lo, v);
                hi = max(hi, v);
            }
        }
    }
    return clamp(sum / (sx * sy), lo, hi);
}

vec4 edgeFetch(sampler2D t, vec2 uv) {
    vec4 s = vec4(0.0);
    for (int e = 0; e < 4; ++e)
        if (uEdgeW[e] > 0.0) s += uEdgeW[e] * edgeSmoothRead(t, uv, e);
    return s;
}

vec4 edgeSharpFetch(sampler2D t, vec2 uv) {
    vec4 s = vec4(0.0);
    for (int e = 0; e < 4; ++e)
        if (uEdgeW[e] > 0.0) s += uEdgeW[e] * edgeSharpRead(t, uv, e);
    return s;
}

// The carry and stage passes below read through the edge without being changed themselves.
#define fetch(t, uv) edgeFetch(t, uv)
#define sharpFetch(t, uv) edgeSharpFetch(t, uv)

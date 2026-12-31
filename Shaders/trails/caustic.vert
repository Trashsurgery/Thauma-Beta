#version 330 core
// Caustic's light mesh (26 Oct 2026, docs/design/feedback-modes.md): the light on a pool floor
// under a wavy surface, drawn forwards. The memory's brightness, softened, is the surface (with a
// slow ripple of its own on top). A grid of light cells covers the picture; each corner is moved
// by how the surface's slope bends the light through it, and carries how much the cells there
// were squeezed together (1 / |det(I - depth x curvature)|, the area before over the area after,
// up to the focus limit). The cells are drawn added together (engine_trails.cpp causticSide), so
// light that lands in the same place adds up, light squeezed into a line is brighter, and no light
// is made: what a cell carries is what it had before it moved, spread over where it lands.
// No vertex data: gl_VertexID picks the cell and its corner, six to a cell. vUV is where the light
// came from (picture coordinates) and vLight how squeezed its triangle is.
out vec2 vUV;
flat out float vLight;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uPyramid;  // the memory's pyramid (half size, with mipmaps)
uniform ivec2 uGrid;         // cells across and down
uniform float uAspect;       // width / height
uniform float uMargin;       // screen heights the grid reaches past each edge
uniform float uSoft;         // screen heights the surface is softened over
uniform float uDepth;        // how far the floor lies below the surface (screen heights of bend for a slope of 1)
uniform float uLimit;        // the focus limit: the most a cell's light is squeezed
uniform float uTime;         // seconds, for the ripple
uniform float uRipple;       // the ripple's height, in the memory's brightness

const ivec2 kCorner[6] = ivec2[6](ivec2(0, 0), ivec2(1, 0), ivec2(0, 1), ivec2(0, 1), ivec2(1, 0), ivec2(1, 1));
const vec3 kLumaV = vec3(0.2126, 0.7152, 0.0722);

// The surface: the memory's brightness softened over four wave sizes, so the trails' shapes tilt
// and swell the water but the fine nets of light they gather do not become waves themselves (fed
// back, that made the light gather tighter pass after pass, into a maze of stripes); and on it a
// ripple of its own, eight wave sizes long, which the nets come from. The pyramid is read through a cubic B-spline (four smooth reads, Sigg and
// Hadwiger 2005), so the surface's slope and curves are smooth across its texels too: a plain
// read is flat inside each texel and kinked at its edges, and the kinks would feed back as stripes.
float surface(vec2 p) {
    vec2 uv = p / vec2(uAspect, 1.0) + 0.5;
    float lod = floor(max(0.0, log2(4.0 * uSoft * float(textureSize(uPyramid, 0).y))) + 0.5);
    int l = int(lod);
    vec2 n = vec2(textureSize(uPyramid, l));
    vec2 st = clamp(uv, 0.0, 1.0) * n - 0.5, i = floor(st), f = st - i;
    vec2 w0 = (1.0 - f) * (1.0 - f) * (1.0 - f) / 6.0, w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    vec2 w3 = f * f * f / 6.0, w2 = 1.0 - w0 - w1 - w3;
    vec2 g0 = w0 + w1, g1 = w2 + w3;
    vec2 a = (i + 0.5 + w1 / g0 - 1.0) / n, b = (i + 0.5 + w3 / g1 + 1.0) / n;
    vec3 c = g0.y * (g0.x * textureLod(uPyramid, a, lod).rgb + g1.x * textureLod(uPyramid, vec2(b.x, a.y), lod).rgb) +
             g1.y * (g0.x * textureLod(uPyramid, vec2(a.x, b.y), lod).rgb + g1.x * textureLod(uPyramid, b, lod).rgb);
    // The ripple: five slow trains of waves across one another, about eight wave sizes long, their
    // lengths and speeds out of step so the net never settles into a lattice.
    float k = 6.28318530718 / (8.0 * uSoft);
    float r = 0.0;
    for (int w = 0; w < 5; ++w) {
        float a = 0.6 + 1.37 * float(w) + 0.3 * float(w * w);
        float len = 0.75 + 0.13 * float((w * 3) % 5);
        r += sin(k / len * dot(p, vec2(cos(a), sin(a))) - (0.6 + 0.17 * float(w)) * uTime + 1.9 * float(w));
    }
    return dot(c, kLumaV) + uRipple * r / 4.0;
}

// Where the light through grid point c lands: bent by depth x the surface's slope there (a
// softening either side), at most three softenings.
vec2 lands(ivec2 c, vec2 reach) {
    vec2 p = (vec2(c) / vec2(uGrid) * 2.0 - 1.0) * reach;
    float d = uSoft;
    vec2 slope = vec2(surface(p + vec2(d, 0.0)) - surface(p - vec2(d, 0.0)), surface(p + vec2(0.0, d)) - surface(p - vec2(0.0, d))) / (2.0 * d);
    vec2 bend = -uDepth * slope;
    return p + bend * min(1.0, 3.0 * d / max(length(bend), 1e-6));
}

void main() {
    int cell = gl_VertexID / 6, corner = gl_VertexID % 6, first = corner < 3 ? 0 : 3;
    ivec2 c0 = ivec2(cell % uGrid.x, cell / uGrid.x);
    vec2 reach = vec2(0.5 * uAspect, 0.5) + uMargin;  // the grid's half size, screen heights
    // The whole triangle's corners, so its light is its area before over its area after, exactly:
    // what lands is what left.
    vec2 q0 = lands(c0 + kCorner[first], reach), q1 = lands(c0 + kCorner[first + 1], reach), q2 = lands(c0 + kCorner[first + 2], reach);
    vec2 cellSize = 2.0 * reach / vec2(uGrid);
    float before = 0.5 * cellSize.x * cellSize.y;
    float after = 0.5 * abs((q1.x - q0.x) * (q2.y - q0.y) - (q1.y - q0.y) * (q2.x - q0.x));
    vLight = min(before / max(after, 1e-12), uLimit);
    ivec2 c = c0 + kCorner[corner];
    vUV = (vec2(c) / vec2(uGrid) * 2.0 - 1.0) * reach / vec2(uAspect, 1.0) + 0.5;
    vec2 q = corner == first ? q0 : (corner == first + 1 ? q1 : q2);
    gl_Position = vec4(q / vec2(0.5 * uAspect, 0.5), 0.0, 1.0);
}

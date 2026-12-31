// Draws the finished output picture into the window (after common.glsl). A window bigger than the
// picture (a 1920 x 1080 picture on a 2560 x 1440 screen) stretches it with a sharp read: six by
// six texels with a windowed-sinc weight, as the loops read their memory, kept between the
// darkest and brightest of the four nearest texels so an edge never rings, and the picture's own
// edge repeated past its border. Plain smooth reading spread every hard edge over two screen
// pixels. A window the picture's size or smaller reads it plainly.
out vec4 fragColor;

uniform sampler2D uPicture;
uniform int uSharp;
uniform ivec2 uMirror;  // 1 flips that axis: the output's mirror (left-right, up-down, or both for a half turn)
// The output's corner pin (output_map.h): off draws the picture as always. On, the pass covers the
// whole window and each window pixel is taken back to the place in the picture it shows.
uniform int uMapOn;
uniform mat3 uMapBack;   // a place on the output (in the picture's fitted area, 0..1, y down) to the picture (0..1, y down)
uniform vec4 uMapArea;   // the fitted area on the window: left, top (pixels from the window's top), width, height
uniform float uWindowH;  // the window's height in pixels
uniform vec4 uCrop;      // the slice's part of the picture: left, top, right, bottom (0..1, y down)
// The slice's mask (output_map.h): 0 points shows the whole slice; else the outline in the
// slice's square (y down) and the soft edge, faded inward from the outline.
uniform int uMaskCount;
uniform int uMaskOut;   // a black-out shape: the inside dark, the rest shown
uniform vec2 uMask[32];  // kMaskMost
uniform float uFeather;
// Edge blend (projection mapping stage 5): the fade's width on the slice's left, top, right and
// bottom (0 = none), the projector's gamma, and the black lift outside the fades.
uniform vec4 uBlend;
uniform float uBlendGamma;
uniform float uBlendLift;
// How much of the slice lies over what is under it, and its picture's turn (quarter turns clockwise)
// and flip inside its corners (output_map.h handledPlace is the same sum; step F8).
uniform float uOpacity;
uniform int uTurn;
uniform ivec2 uFlip;
vec2 handled(vec2 p) {
    if (uTurn == 1) p = vec2(p.y, 1.0 - p.x);
    else if (uTurn == 2) p = 1.0 - p;
    else if (uTurn == 3) p = vec2(1.0 - p.y, p.x);
    return vec2(uFlip.x != 0 ? 1.0 - p.x : p.x, uFlip.y != 0 ? 1.0 - p.y : p.y);
}

// Bend grid (projection mapping stage 6): uMeshCols x uMeshRows points (0: none), row by row,
// each where that point of the picture lands in the slice's square; a Catmull-Rom curve through
// them (output_map.h meshApply is the same sum).
uniform int uMeshCols;
uniform int uMeshRows;
uniform vec2 uMesh[81];

vec2 meshGrid(int i, int j) { return uMesh[clamp(j, 0, uMeshRows - 1) * uMeshCols + clamp(i, 0, uMeshCols - 1)]; }

// The grid's point (i, j), carried on in a straight line past the edges.
vec2 meshPoint(int i, int j) {
    int ii = clamp(i, 0, uMeshCols - 1), jj = clamp(j, 0, uMeshRows - 1);
    vec2 p = meshGrid(ii, jj);
    if (i < 0) p += p - meshGrid(1, jj);
    else if (i > uMeshCols - 1) p += p - meshGrid(uMeshCols - 2, jj);
    if (j < 0) p += meshGrid(ii, 0) - meshGrid(ii, 1);
    else if (j > uMeshRows - 1) p += meshGrid(ii, uMeshRows - 1) - meshGrid(ii, uMeshRows - 2);
    return p;
}

void crWeights(float t, out vec4 w, out vec4 d) {
    float t2 = t * t, t3 = t2 * t;
    w = 0.5 * vec4(-t3 + 2.0 * t2 - t, 3.0 * t3 - 5.0 * t2 + 2.0, -3.0 * t3 + 4.0 * t2 + t, t3 - t2);
    d = 0.5 * vec4(-3.0 * t2 + 4.0 * t - 1.0, 9.0 * t2 - 10.0 * t, -9.0 * t2 + 8.0 * t + 1.0, 3.0 * t2 - 2.0 * t);
}

// Where the picture's point uv lands in the slice, and how that place moves with u (ju) and v (jv).
vec2 meshApply(vec2 uv, out vec2 ju, out vec2 jv) {
    vec2 g = uv * vec2(float(uMeshCols - 1), float(uMeshRows - 1));
    int i0 = clamp(int(floor(g.x)), 0, uMeshCols - 2), j0 = clamp(int(floor(g.y)), 0, uMeshRows - 2);
    vec4 wx, dx, wy, dy;
    crWeights(g.x - float(i0), wx, dx);
    crWeights(g.y - float(j0), wy, dy);
    vec2 p = vec2(0.0);
    ju = vec2(0.0);
    jv = vec2(0.0);
    for (int b = 0; b < 4; ++b)
        for (int a = 0; a < 4; ++a) {
            vec2 q = meshPoint(i0 - 1 + a, j0 - 1 + b);
            p += wx[a] * wy[b] * q;
            ju += dx[a] * wy[b] * q;
            jv += wx[a] * dy[b] * q;
        }
    ju *= float(uMeshCols - 1);
    jv *= float(uMeshRows - 1);
    return p;
}

// The picture's point that lands at s: Newton's method from s. Off the grid (or where it folds)
// it comes back outside 0..1, which the edge test then blacks out.
vec2 meshInverse(vec2 s) {
    vec2 uv = s;
    for (int k = 0; k < 8; ++k) {
        vec2 ju, jv;
        vec2 e = meshApply(uv, ju, jv) - s;
        float det = ju.x * jv.y - jv.x * ju.y;
        if (abs(det) < 1e-9) return vec2(-1.0);
        uv -= vec2(jv.y * e.x - jv.x * e.y, -ju.y * e.x + ju.x * e.y) / det;
        uv = clamp(uv, vec2(-0.5), vec2(1.5));
    }
    vec2 ju, jv;
    return length(meshApply(uv, ju, jv) - s) < 1e-3 ? uv : vec2(-1.0);
}

// One side's fade: t from 0 at the slice's edge to 1 where the fade ends; an S curve in light
// (half way: half the light) sent through the gamma, so the middle sends about 0.73 at 2.2.
float fadeSignal(float t) {
    t = clamp(t, 0.0, 1.0);
    float light = t < 0.5 ? 0.5 * (2.0 * t) * (2.0 * t) : 1.0 - 0.5 * (2.0 * (1.0 - t)) * (2.0 * (1.0 - t));
    return pow(light, 1.0 / uBlendGamma);
}

// How far `p` is inside the outline (negative outside), in the slice's units: the distance to the
// nearest edge, its sign from counting the edges a line to the right of `p` crosses.
float insideOutline(vec2 p) {
    float d = 1e9;
    bool inside = false;
    for (int i = 0, j = uMaskCount - 1; i < uMaskCount; j = i, ++i) {
        vec2 a = uMask[j], b = uMask[i];
        vec2 e = b - a, w = p - a;
        float t = clamp(dot(w, e) / max(dot(e, e), 1e-12), 0.0, 1.0);
        d = min(d, length(w - e * t));
        if ((a.y > p.y) != (b.y > p.y) && p.x < a.x + (p.y - a.y) * e.x / e.y) inside = !inside;
    }
    return inside ? d : -d;
}
// The mapping editor's test grid over the picture (set up only): eight by eight lines, a border,
// a cross through the middle, and the four corners marked red, green, blue and yellow (top-left,
// top-right, bottom-right, bottom-left), as the Output page's handles are.
// 1 is that grid; the others (output_map.h TestPattern): 2 sixteen by nine numbered squares, 3 a crosshair,
// 4 colour bars, 5 white.
uniform int uGrid;
// `s`: the place in the slice (its border and coloured corners); `at`: the place in the whole
// picture, which the lines follow, so two projectors showing overlapping parts of the picture draw
// the same lines where they overlap (mapping review, 14 Nov 2026). A whole slice: the same place.
vec3 testGrid(vec3 c, vec2 s, vec2 at) {
    vec2 cells = at * 8.0;
    vec2 d = abs(fract(cells + 0.5) - 0.5) / max(fwidth(cells), vec2(1e-6));
    float line = 1.0 - clamp(min(d.x, d.y) - 0.5, 0.0, 1.0);
    vec2 e = min(s, 1.0 - s) / max(fwidth(s), vec2(1e-6));
    float border = 1.0 - clamp(min(e.x, e.y) - 2.5, 0.0, 1.0);
    vec3 g = mix(c * 0.6, vec3(1.0), max(line * 0.85, border));
    float m = 1.0 / 16.0;
    if (s.x < m && s.y < m) g = vec3(1.0, 0.15, 0.15);
    else if (s.x > 1.0 - m && s.y < m) g = vec3(0.15, 1.0, 0.15);
    else if (s.x > 1.0 - m && s.y > 1.0 - m) g = vec3(0.25, 0.4, 1.0);
    else if (s.x < m && s.y > 1.0 - m) g = vec3(1.0, 0.9, 0.1);
    return g;
}

// The digits and A to I as 3 by 5 dots each, top row first, the leftmost dot the highest bit.
const int kGlyph[19] = int[19](31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695,  // 0 to 9
                               11245, 27566, 14627, 27502, 31207, 31204, 14699, 23533, 29847);  // A to I
float glyph(int which, vec2 p) {  // p: 0..1 across the sign, y down
    if (which < 0 || which > 18 || p.x < 0.0 || p.y < 0.0 || p.x >= 1.0 || p.y >= 1.0) return 0.0;
    int bit = 14 - (int(p.y * 5.0) * 3 + int(p.x * 3.0));
    return float((kGlyph[which] >> bit) & 1);
}
vec3 testPattern(vec3 c, vec2 s, vec2 at) {
    if (uGrid == 5) return vec3(1.0);
    if (uGrid == 4) {  // white, yellow, cyan, green, magenta, red, blue, black; under them black to white in steps
        int i = clamp(int(at.x * 8.0), 0, 7);
        if (at.y > 0.75) return vec3(floor(at.x * 11.0) / 10.0);
        i = 7 - i;
        return vec3(float((i >> 1) & 1), float((i >> 2) & 1), float(i & 1));
    }
    vec2 px = max(fwidth(at), vec2(1e-6));
    if (uGrid == 3) {
        vec2 mid = abs(at - 0.5) / px, edge = min(s, 1.0 - s) / max(fwidth(s), vec2(1e-6));
        float line = 1.0 - clamp(min(min(mid.x, mid.y) - 1.0, min(edge.x, edge.y) - 2.5), 0.0, 1.0);
        vec2 r = (at - 0.5) / px;  // a ring a quarter of the picture high, round on a picture of square dots
        line = max(line, 1.0 - clamp(abs(length(r) - 0.25 / px.y) - 1.0, 0.0, 1.0));
        return vec3(line);
    }
    // Numbered squares: 1 to 16 across, A to I down.
    vec2 cells = at * vec2(16.0, 9.0), inCell = fract(cells);
    ivec2 cell = clamp(ivec2(floor(cells)), ivec2(0), ivec2(15, 8));
    vec3 g = mix(c * 0.6, vec3(0.5), float((cell.x + cell.y) & 1) * 0.35);
    vec2 d = abs(fract(cells + 0.5) - 0.5) / max(fwidth(cells), vec2(1e-6));
    vec2 e = min(s, 1.0 - s) / max(fwidth(s), vec2(1e-6));
    float ink = max((1.0 - clamp(min(d.x, d.y) - 0.5, 0.0, 1.0)) * 0.85, 1.0 - clamp(min(e.x, e.y) - 2.5, 0.0, 1.0));
    int n = cell.x + 1, signs = n > 9 ? 3 : 2;
    float w = 0.17, x = (inCell.x - 0.5) / w + float(signs) * 0.5, k = floor(x);
    vec2 in1 = vec2((x - k) * 1.3, (inCell.y - 0.3) / 0.4);
    if (k >= 0.0 && k < float(signs)) {
        int which = k < 0.5 ? 10 + cell.y : signs == 2 ? n : k < 1.5 ? 1 : n - 10;
        ink = max(ink, glyph(which, in1));
    }
    g = mix(g, vec3(1.0), ink);
    // The four coloured corners, as the plain grid has them, smaller: they leave the corner squares' numbers free.
    vec2 c4 = min(s, 1.0 - s);
    if (c4.x * 16.0 + c4.y * 9.0 < 0.55)
        g = s.y < 0.5 ? (s.x < 0.5 ? vec3(1.0, 0.15, 0.15) : vec3(0.15, 1.0, 0.15)) : (s.x < 0.5 ? vec3(1.0, 0.9, 0.1) : vec3(0.25, 0.4, 1.0));
    return g;
}

vec3 stretched(vec2 uv) {
    ivec2 size = textureSize(uPicture, 0);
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
    vec3 sum = vec3(0.0), lo = vec3(1e9), hi = vec3(-1e9);
    for (int j = 0; j < 6; ++j) {
        for (int i = 0; i < 6; ++i) {
            vec3 v = texelFetch(uPicture, clamp(base + ivec2(i - 2, j - 2), ivec2(0), size - 1), 0).rgb;
            sum += wx[i] * wy[j] * v;
            if ((i == 2 || i == 3) && (j == 2 || j == 3)) {
                lo = min(lo, v);
                hi = max(hi, v);
            }
        }
    }
    return clamp(sum / (sx * sy), lo, hi);
}

// The window's colour match (window_trim, copy_trim): red, green and blue gains, used only when on.
uniform int uTrimOn;
uniform vec3 uTrim;
// The mapping editor's cross and points (Engine::drawMapOverlay), in window pixels from the
// bottom-left as gl_FragCoord counts them. Off (0) in every ordinary draw.
uniform int uOverlay;
uniform vec2 uOverlayPts[32];  // kMaskMost
uniform int uOverlayCount;
uniform int uOverlayClosed;
uniform int uOverlayPicked;
uniform vec3 uOverlayCursor;   // x, y, on
float segDist(vec2 p, vec2 a, vec2 b) {
    vec2 e = b - a, w = p - a;
    float t = clamp(dot(w, e) / max(dot(e, e), 1e-6), 0.0, 1.0);
    return length(w - e * t);
}
// Yellow lines with a dark rim, round yellow points, the picked one ringed white, and a white
// cross with a dark rim for the mouse: alpha by distance, about a pixel soft.
vec4 overlayColour(vec2 p) {
    vec3 col = vec3(0.0);
    float a = 0.0;
    float line = 1e9;
    int n = uOverlayCount;
    for (int i = 0; i + 1 < n; ++i) line = min(line, segDist(p, uOverlayPts[i], uOverlayPts[i + 1]));
    if (n >= 3 && uOverlayClosed != 0) line = min(line, segDist(p, uOverlayPts[n - 1], uOverlayPts[0]));
    if (n >= 1 && uOverlayClosed == 0 && uOverlayCursor.z > 0.5) line = min(line, segDist(p, uOverlayPts[n - 1], uOverlayCursor.xy));
    float lineRim = clamp(3.5 - line, 0.0, 1.0), lineCore = clamp(2.0 - line, 0.0, 1.0);
    a = max(a, lineRim * 0.8);
    col = mix(col, vec3(1.0, 0.85, 0.1), lineCore);
    for (int i = 0; i < n; ++i) {
        float d = length(p - uOverlayPts[i]);
        if (i == uOverlayPicked) {
            float ring = clamp(2.0 - abs(d - 11.0), 0.0, 1.0);
            col = mix(col, vec3(1.0), ring);
            a = max(a, ring);
        }
        float pt = clamp(7.0 - d, 0.0, 1.0), ptRim = clamp(9.0 - d, 0.0, 1.0);
        col = mix(col, vec3(0.0), ptRim * (1.0 - pt));
        col = mix(col, vec3(1.0, 0.85, 0.1), pt);
        a = max(a, ptRim);
    }
    if (uOverlayCursor.z > 0.5) {
        vec2 d = abs(p - uOverlayCursor.xy);
        float arm = 16.0, gap = 4.0;
        float cr = min(max(d.x - 1.5, 0.0) + max(gap - d.y, 0.0) + max(d.y - arm, 0.0),
                       max(d.y - 1.5, 0.0) + max(gap - d.x, 0.0) + max(d.x - arm, 0.0));
        float crRim = clamp(2.5 - cr, 0.0, 1.0), crCore = clamp(1.0 - cr, 0.0, 1.0);
        col = mix(col, vec3(0.0), crRim * (1.0 - crCore));
        col = mix(col, vec3(1.0), crCore);
        a = max(a, crRim);
    }
    return vec4(col, a);
}
void main() {
    if (uOverlay != 0) {
        fragColor = overlayColour(gl_FragCoord.xy);
        return;
    }
    vec2 at = vUV;
    vec2 place = vec2(vUV.x, 1.0 - vUV.y);  // the picture's own place, y down: the grid's corners keep their colours under a mirror
    float keep = 1.0;
    vec2 gridAt = place;
    if (uMapOn != 0) {
        vec2 q = vec2((gl_FragCoord.x - uMapArea.x) / uMapArea.z, (uWindowH - gl_FragCoord.y - uMapArea.y) / uMapArea.w);
        vec3 p = uMapBack * vec3(q, 1.0);
        vec2 s = p.z > 1e-6 ? p.xy / p.z : vec2(-1.0);
        if (uMeshCols >= 3 && uMeshRows >= 3 && p.z > 1e-6) s = meshInverse(s);
        // Black past the pinned picture's edges, which are smoothed over about one screen pixel.
        vec2 inside = min(s, 1.0 - s) / max(fwidth(s), vec2(1e-6));
        keep = p.z > 1e-6 ? clamp(min(inside.x, inside.y) + 0.5, 0.0, 1.0) : 0.0;
        if (uMaskCount >= 3) {
            // The soft edge fades over `uFeather`, never narrower than about a screen pixel.
            float px = max(length(fwidth(s)), 1e-6);
            float inMask = clamp(insideOutline(s) / max(uFeather, px) + (uFeather > px ? 0.0 : 0.5), 0.0, 1.0);
            keep *= uMaskOut != 0 ? 1.0 - inMask : inMask;
        }
        place = clamp(s, 0.0, 1.0);
        vec2 inPicture = mix(uCrop.xy, uCrop.zw, handled(place));
        gridAt = inPicture;
        at = vec2(inPicture.x, 1.0 - inPicture.y);
    }
    vec2 uv = vec2(uMirror.x != 0 ? 1.0 - at.x : at.x, uMirror.y != 0 ? 1.0 - at.y : at.y);
    vec3 c = uSharp != 0 ? stretched(uv) : texture(uPicture, uv).rgb;
    if (uGrid > 1) c = testPattern(c, place, gridAt);  // before the colour match, so white can be matched by eye
    if (uTrimOn != 0) c = min(c * uTrim, vec3(1.0));
    if (uGrid == 1) c = testGrid(c, place, gridAt);
    if (uMapOn != 0 && (any(greaterThan(uBlend, vec4(0.0))) || uBlendLift > 0.0)) {
        // Each side with a fade dims toward its edge; where two fades meet (a corner) they multiply.
        vec4 t = vec4(place.x, place.y, 1.0 - place.x, 1.0 - place.y) / max(uBlend, vec4(1e-6));
        float f = 1.0, nearest = 1e6;
        for (int i = 0; i < 4; ++i)
            if (uBlend[i] > 0.0) {
                f *= fadeSignal(t[i]);
                nearest = min(nearest, t[i]);
            }
        // The black lift only past every fade, its edge smoothed over about a screen pixel.
        float past = nearest - 1.0;
        float clear = nearest > 1e5 ? 1.0 : clamp(past / max(fwidth(past), 1e-6) + 0.5, 0.0, 1.0);
        float lift = uBlendLift * clear;
        c = lift + c * f * (1.0 - lift);
    }
    // A slice is laid over what is drawn already (later slices over earlier), its edge by `keep`.
    fragColor = uMapOn != 0 ? vec4(c, keep * uOpacity) : vec4(c, 1.0);
}

// Knead's dough (26 Oct 2026, docs/design/feedback-modes.md): a kept copy of the loop, kneaded one
// fold at a time by a shuffle that keeps every area (each part of the dough goes somewhere, and no
// two parts go to the same place), with a share of the memory stirred in at each fold. The
// stage pass fades from the dough before the fold to the dough after it, so nothing jumps.
// Joined after common.glsl. The dough wraps round at its edges like a doughnut (top to bottom,
// left to right). Drawn only at a fold, by engine_trails.cpp kneadFold. Uniforms: uSide (the dough
// before this fold), uMemory (the carried memory), uFlavour (0 Baker, 1 Cat, 2 Islands, 3
// Horseshoe), uKnob (the stage's knobs, -2..2: B the chaos), uKnobC (the stir), uGrid (Cat's
// grid, cells each way), uStart (1: no dough yet, take the memory as it is).
// Knob D tiles (stage rework, 15 Nov 2026; docs/design/stage-rework/knead.md): up, the dough is
// kneaded in tiles, each its own small dough (2 by 2 from just past the middle, 3 by 3 from a third of
// the way up, 4 by 4 from two thirds); down, one big fold off the middle: the strips are cut lopsided
// (at the end each a third as wide as the one before), Islands' push leans to one side, and Cat's
// shuffle turns about a point off the corner (it still comes home in the same number of folds).
// Every fold still keeps every area, so nothing gets brighter; at rest the lines below run exactly
// as before.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSide;
uniform sampler2D uMemory;
uniform int uFlavour;
uniform vec2 uKnob;
uniform float uKnobC;
uniform int uGrid;
uniform int uStart;

// Where the dough now at `q` (0..1 each way) was before the fold: each map run backwards.
vec2 before(vec2 q) {
    float b = uKnob.y;
    if (uFlavour == 0) {
        // Baker: stretched n times as wide, cut into n strips and stacked.
        float n = clamp(floor(3.0 + b + 0.5), 2.0, 5.0);
        float j = floor(q.y * n);
        return vec2((q.x + j) / n, q.y * n - j);
    }
    if (uFlavour == 2) {
        // Islands: the standard map (x the place, y the momentum); chaos K, near 1 where the
        // islands and the chaotic sea share the dough.
        float k = 0.97 * exp2(0.7 * b);
        float x = fract(q.x - q.y);
        float p = fract(q.y - k / kTurn * sin(kTurn * x));
        return vec2(x, p);
    }
    // Horseshoe: stretched, cut into n strips, every other strip turned over and stacked, so the
    // dough is folded back on itself rather than cut.
    float n = clamp(floor(2.0 + 0.5 * b + 0.5), 2.0, 3.0);
    float j = floor(q.y * n);
    float w = q.y * n - j;
    bool odd = mod(j, 2.0) > 0.5;
    float u = odd ? 1.0 - q.x : q.x;
    return vec2((j + u) / n, odd ? 1.0 - w : w);
}

// Knob D: how many tiles each way (up only).
int kneadTiles() { return uKnobDE.x > 0.0 ? min(4, 2 + int(floor(1.5 * uKnobDE.x))) : 1; }

// Knob D off the middle (Baker, Islands, Horseshoe): `before` run inside each tile (up), or the
// fold made lopsided (down).
vec2 beforeD(vec2 q) {
    if (uKnobDE.x > 0.0) {
        float t = float(kneadTiles());
        return (floor(q * t) + fract(before(fract(q * t)))) / t;
    }
    float s = min(-uKnobDE.x, 2.0);
    float b = uKnob.y;
    if (uFlavour == 2) {
        // Islands: the push sin(x) skewed to one side (still a shear, so it keeps every area).
        float k = 0.97 * exp2(0.7 * b);
        float x = fract(q.x - q.y);
        float th = kTurn * x;
        float p = fract(q.y - k / kTurn * sin(th + min(0.9, 0.55 * s) * sin(th)));
        return vec2(x, p);
    }
    // Baker and Horseshoe: the same strips, each r times as wide as the one before (r = 1 at rest).
    float n = uFlavour == 0 ? clamp(floor(3.0 + b + 0.5), 2.0, 5.0) : clamp(floor(2.0 + 0.5 * b + 0.5), 2.0, 3.0);
    float r = exp2(-0.8 * s);
    float total = 0.0, w = 1.0;
    for (int j = 0; j < 5; ++j) {
        if (float(j) < n) total += w;
        w *= r;
    }
    float y0 = 0.0;
    w = 1.0 / total;
    for (int j = 0; j < 5; ++j) {
        if (q.y < y0 + w || float(j) >= n - 1.0) {
            float local = clamp((q.y - y0) / w, 0.0, 1.0);
            bool odd = uFlavour == 3 && j % 2 == 1;
            return vec2(y0 + w * (odd ? 1.0 - q.x : q.x), odd ? 1.0 - local : local);
        }
        y0 += w;
        w *= r;
    }
    return q;
}

// Knob D off the middle (Cat): the cell that lands on `c`. Up, the shuffle on each tile's own grid
// (the few cells past the last whole tile stay put); down, the shuffle turned about a point off the
// corner (x -> A x + b: it still comes home, since the sum of A^i b over a full return is 0).
ivec2 catFromD(ivec2 c) {
    int g = uGrid;
    if (uKnobDE.x > 0.0) {
        int t = kneadTiles();
        int m = max(1, g / t);
        ivec2 tile = c / m;
        if (tile.x >= t || tile.y >= t) return c;
        ivec2 l = c - tile * m;
        return tile * m + ivec2((l.x - l.y + m) % m, (2 * l.y - l.x + m) % m);
    }
    float s = min(-uKnobDE.x, 2.0);
    ivec2 b = ivec2(floor(vec2(0.31, 0.17) * s * float(g) + 0.5)) % g;
    ivec2 v = (c - b + g) % g;
    return ivec2((v.x - v.y + 2 * g) % g, (2 * v.y - v.x + 2 * g) % g);
}

void main() {
    float stir = clamp(0.2 + 0.2 * uKnobC, 0.0, 1.0);
    if (uFlavour == 1) {
        // Cat: an exact shuffle of the grid's cells, (x, y) to (2x + y, x + y) round the grid, so
        // after a fixed number of folds every cell is home again.
        ivec2 c = ivec2(floor(gl_FragCoord.xy));
        vec2 uv = (vec2(c) + 0.5) / float(uGrid);
        vec3 mem = texture(uMemory, uv).rgb;
        if (uStart != 0) {
            fragColor = vec4(mem, 1.0);
            return;
        }
        ivec2 from;
        if (uKnobDE.x != 0.0) {
            from = catFromD(c);
        } else {
            from = ivec2((c.x - c.y + 2 * uGrid) % uGrid, (2 * c.y - c.x + 2 * uGrid) % uGrid);
        }
        vec3 was = texelFetch(uSide, from, 0).rgb;
        fragColor = vec4(mix(was, mem, stir), 1.0);
        return;
    }
    vec3 mem = texture(uMemory, vUV).rgb;
    if (uStart != 0) {
        fragColor = vec4(mem, 1.0);
        return;
    }
    vec3 was;
    if (uKnobDE.x != 0.0) {
        was = texture(uSide, fract(beforeD(vUV))).rgb;
    } else {
        was = texture(uSide, fract(before(vUV))).rgb;
    }
    fragColor = vec4(mix(was, mem, stir), 1.0);
}

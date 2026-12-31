// Pool (vignette and follow-spot): a pool of picture in a soft shape, everything outside it going
// dark and out of focus, as a vignette, a spotlight or a soft star. The shape is measured as a
// distance from its edge (signed distance shapes: an oval matched to the screen's shape, a circle,
// a box with rounded corners, a five-pointed star), and the picture fades from sharp inside to
// blurred (Veil's blur, about 1.5% of the screen's height) and darkened to 15% outside over the
// feather, half way on the edge itself. The follow knob lets the pool drift towards the brightest part of the picture, like a
// follow-spot operator: its centre is the brightness-weighted middle of a softened copy of the
// whole picture, found once a frame in the engine's gather step (below), so it glides with the
// light. Knob A shape (oval, circle,
// box, star), knob B size (0.1 to 1.5 screen heights), knob C feather (sharp, to a screen's height
// soft), knob D follow (stays in the middle, to following the brightest part). The amount is the
// depth of the darkening. Thauma's own maths (signed distance shapes) from the project's own
// written description; no other code read.
const float kPoolBlur = 16.0;   // the outside's blur, in pixels of a 1080-line picture
#define kPoolDark (0.3 * uDetail)   // what is left of the outside's light

// A regular five-pointed star of outer radius r, its inner corners at 0.382 of that (the classic
// star): the angle is folded into half of one point, where the edge is the line from the tip to the
// inner corner, and the distance to that line is signed by its side.
float poolStar(vec2 p, float r) {
    const float sector = 6.28318530718 / 5.0;
    float a = abs(mod(atan(p.x, p.y) + 0.5 * sector, sector) - 0.5 * sector);
    vec2 q = length(p) * vec2(sin(a), cos(a));
    vec2 tip = vec2(0.0, r), inner = 0.381966 * r * vec2(sin(0.5 * sector), cos(0.5 * sector));
    vec2 edge = inner - tip;
    float t = clamp(dot(q - tip, edge) / dot(edge, edge), 0.0, 1.0);
    vec2 out_ = normalize(vec2(-edge.y, edge.x));
    if (dot(out_, tip) < 0.0) out_ = -out_;
    return length(q - tip - t * edge) * sign(dot(q - tip, out_));
}

const float kPoolPower = 12.0;  // the brightest parts lead: a light's share goes as its lightness to this power

uniform int uGatherStep;  // 1 and 2 in the engine's two gather passes, 0 when the effect itself is drawn

// The gather step: where the light is, as a place on the picture (0 to 1 each way) and how much
// there is to follow (0 on a black picture, where the pool stays in the middle), looked for over
// the whole picture (effects review, finding pool-1, 11 Nov 2026). It was 24 single reads, 320
// pixels apart on a copy softened by 48, so a small light was seen only when it stood on one of
// them: the pool stuck there, lurched to the next and fell back to the middle in between. Now the
// reads are closer together than the softened light is wide. Pass 1: each cell keeps its brightest
// read and the sums of its reads' share (relative to that), and their places; pass 2 (one
// texel): the cells put together by the brightest cell's measure, so a dim picture counts as
// much as a bright one.
vec3 poolGather() {
    if (uGatherStep == 1) {
        ivec2 at2 = ivec2(vUV * vec2(2 * kGatherCells.x, kGatherCells.y));  // each cell is two texels wide
        ivec2 cell = ivec2(at2.x / 2, at2.y);
        float most = 0.0;
        float lit[kGatherReads * kGatherReads];
        vec2 where[kGatherReads * kGatherReads];
        for (int j = 0; j < kGatherReads; ++j)
            for (int i = 0; i < kGatherReads; ++i) {
                vec2 at = (vec2(cell) + (vec2(i, j) + 0.5) / float(kGatherReads)) / vec2(kGatherCells);
                float l = lum(blurTopRead(at));
                lit[j * kGatherReads + i] = l;
                where[j * kGatherReads + i] = at;
                most = max(most, l);
            }
        vec3 sum = vec3(0.0);  // the share, and its places across and up
        for (int k = 0; k < kGatherReads * kGatherReads; ++k) {
            float w = most > 0.0 ? pow(lit[k] / most, kPoolPower) : 0.0;
            sum += w * vec3(1.0, where[k]);
        }
        // The first texel of a cell: its brightest read and its share; the second: where, on the whole, it is.
        if (at2.x % 2 == 0) return vec3(most, sum.x, 0.0);
        return vec3(sum.x > 0.0 ? sum.yz / sum.x : vec2(0.5), 0.0);
    }
    float most = 0.0;
    for (int j = 0; j < kGatherCells.y; ++j)
        for (int i = 0; i < kGatherCells.x; ++i) most = max(most, texelFetch(uExtra, ivec2(2 * i, j), 0).r);
    vec3 total = vec3(0.0);  // the share, and its places, over every cell
    for (int j = 0; j < kGatherCells.y; ++j)
        for (int i = 0; i < kGatherCells.x; ++i) {
            vec2 c = texelFetch(uExtra, ivec2(2 * i, j), 0).rg;
            float w = most > 0.0 ? pow(c.x / most, kPoolPower) * c.y : 0.0;
            total += w * vec3(1.0, texelFetch(uExtra, ivec2(2 * i + 1, j), 0).rg);
        }
    // Any light worth the name is followed whole; under a hundredth of white the pool eases home.
    return vec3(total.x > 0.0 ? total.yz / total.x : vec2(0.5), smoothstep(0.002, 0.01, most));
}

vec3 runEffect(vec2 uv) {
    if (uGatherStep > 0) return poolGather();
    vec3 base = texture(uPicture, uv).rgb;
    // The centre: the middle, or where the light is.
    vec3 found = texelFetch(uExtra, ivec2(0), 0).rgb;
    vec2 centre = uKnob.w * found.z * toPlane(found.xy);
    vec2 p = toPlane(uv) - centre;
    // Turn (knob 6, effect upgrades train E, 13 Nov 2026): the pool's shape turned, up to a
    // quarter turn either way (a half turn would bring the oval and the box back onto themselves);
    // Stretch (knob 7): the shape drawn out sideways at the right, upward at the left, to twice its
    // width. As before at the middles.
    if (abs(uKnob2.x - 0.5) > 1e-4) p = turn(p, (uKnob2.x - 0.5) * kHalfTurn);
    if (abs(uKnob2.y - 0.5) > 1e-4) p.x *= exp2((0.5 - uKnob2.y) * 2.0);
    float size = mix(0.1, 1.5, uKnob.y * uKnob.y);
    int shape = uChoice.x;
    float d;
    if (shape == 0) {
        // Oval matched to the screen: the distance in the stretched space, scaled back by its
        // shorter radius (close to the true distance near the edge, which is all the feather needs).
        vec2 r = vec2(size * uAspect, size);
        d = (length(p / r) - 1.0) * size;
    } else if (shape == 1) {
        d = length(p) - size;
    } else if (shape == 2) {
        vec2 half_ = vec2(size * uAspect, size);
        float round_ = 0.15 * size;
        vec2 q = abs(p) - half_ + round_;
        d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - round_;
    } else {
        d = poolStar(p, size);
    }
    float feather = max(uKnob.z, 1.0 / 1080.0);
    float m = 1.0 - smoothstep(-0.5 * feather, 0.5 * feather, d);  // half dark on the shape's edge
    vec3 outside = kPoolDark * blurredBy(kPoolBlur * uPixelScale, uv, base);
    vec3 full = mix(outside, base, m);
    return fadeIn(base, full, uAmount);
}

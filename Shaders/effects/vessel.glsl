// Vessel (picture poured into a shape): the whole picture squeezed to fill a circle, a triangle, a
// square, a hexagon or a five-pointed star in the middle of the screen. Along each direction from
// the middle, the frame's edge is moved in to the shape's edge and everything between is squeezed
// to match, so the whole frame is still there, only bent. Knob A shape, knob B morph (from the
// plain frame at nothing to fully the shape, so the frame melts into it; a mover on it breathes on
// the beat), knob C size (0.3 to 1.2 times half the screen height), knob D outside (outside the
// shape a dim, soft copy of the picture at nothing, darker as it turns up, black at the top). The
// amount fades it in. Thauma's own maths, built from a study note, with the idea of pouring the
// picture into a circle or a triangle after Vidvox Circle Warp and Triangle Warp (MIT); no code
// taken from them.
const float kVesselStarInner = 0.45;  // the star's inner corners, a share of its points
#define kVesselOutsideLight (0.6 * (2.0 * uDetail))  // outside the shape at nothing: this share of the light
const float kVesselSoft = 0.01;  // the outside copy's softening, a share of the screen height

// How far the frame's edge is from the middle along direction `d` (a unit vector).
float vesselFrame(vec2 d) {
    vec2 half_ = vec2(0.5 * uAspect, 0.5);
    return min(half_.x / max(abs(d.x), 1e-5), half_.y / max(abs(d.y), 1e-5));
}

// How far the shape's edge is from the middle at angle `a`, for a shape of size `s`.
float vesselShape(int shape, float a, float s) {
    if (shape == 0) return s;
    if (shape <= 3) {
        // A regular polygon of n sides standing on a flat side.
        float n = shape == 1 ? 3.0 : (shape == 2 ? 4.0 : 6.0);
        float side = kTurn / n;
        float turn = -0.25 * kTurn - 0.5 * side;
        return s * cos(0.5 * side) / cos(mod(a - turn, side) - 0.5 * side);
    }
    // A five-pointed star, one point up: ten corners, alternately out and in; the edge between the
    // two corners either side of this direction.
    float step = kTurn / 10.0;
    float rel = mod(a - 0.25 * kTurn, kTurn);
    float k = floor(rel / step);
    float a0 = 0.25 * kTurn + k * step, a1 = a0 + step;
    bool out0 = mod(k, 2.0) < 0.5;
    vec2 v0 = vec2(cos(a0), sin(a0)) * s * (out0 ? 1.0 : kVesselStarInner);
    vec2 v1 = vec2(cos(a1), sin(a1)) * s * (out0 ? kVesselStarInner : 1.0);
    vec2 d = vec2(cos(a), sin(a));
    vec2 e = v1 - v0;
    return (v0.x * e.y - v0.y * e.x) / (d.x * e.y - d.y * e.x);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    // Knob 6 Spin (effect upgrades train J, 13 Nov 2026): the vessel turns with its contents. Still
    // in the middle; to either side the shape and the picture poured into it stand turned by up to a
    // quarter turn and go round, one way at the left and the other at the right. The outside copy
    // stays where it is. Since Athron's test notes (15 Nov 2026) the engine adds up the turning
    // (engine_effects.cpp): uPhase is how far round it has gone, in turns, its speed smooth from
    // still at the middle to 3/8 of a turn a second at the ends, so turning the knob never jumps;
    // back at the middle it glides home to straight.
    float spin = (uKnob2.x - 0.5) * 0.5 * kHalfTurn + kTurn * uPhase;
    if (abs(spin) > 1e-6) p = turn(p, -spin);
    float r = length(p);
    if (r < 1e-5) return base;  // the middle stays where it is
    vec2 d = p / r;
    float a = atan(p.y, p.x);
    float frame = vesselFrame(d);
    float s = 0.5 * mix(0.3, 1.2, uKnob.z);
    float edge = mix(frame, vesselShape(uChoice.x, a, s), uKnob.y);
    float u = r / edge;
    // The shape's edge softened over three pixels just outside it, so at no morph the frame's own
    // edge is untouched.
    float pixel = 1.0 / (1080.0 * uPixelScale);
    float w = 3.0 * pixel / max(edge, 1e-4);
    float in_ = 1.0 - smoothstep(1.0, 1.0 + w, u);
    // Inside: the whole frame squeezed into the shape.
    vec3 full = in_ > 0.0 ? mirrored(toUV(d * min(u, 1.0) * frame)) : vec3(0.0);
    if (in_ < 1.0) {
        // Outside: the picture where it is, softened and dimmed.
        vec2 soft = vec2(kVesselSoft / uAspect, kVesselSoft);
        vec3 outside = texture(uPicture, uv + vec2(soft.x, 0.0)).rgb + texture(uPicture, uv - vec2(soft.x, 0.0)).rgb +
                       texture(uPicture, uv + vec2(0.0, soft.y)).rgb + texture(uPicture, uv - vec2(0.0, soft.y)).rgb;
        outside *= 0.25 * kVesselOutsideLight * (1.0 - uKnob.w);
        full = mix(outside, full, in_);
    }
    return fadeIn(base, full, uAmount);
}

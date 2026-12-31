// Pebble (ripple rings): rings spreading out from a point, as from a pebble dropped in still water;
// each ring pushes the picture outwards and back as it passes. Knob A where the point sits (left to
// right), knob B how wide a ring is (0.06 to 0.48 screen heights, even by ratio), knob C how hard
// it pushes (at the middle as hard as pixi-filters' own starting ring, which folds the picture
// back on itself inside the ring), knob D speed (its own clock: 0.05 to 1.6 new rings a second,
// even by ratio). Four rings are always under way, each growing from nothing as it leaves the
// point and gone to nothing by the time it passes the farthest corner, so a ring never pops in or
// out. The amount fades the rippled picture in.
const int kPebbleRings = 4;

// From pixi-filters shockwave.frag (https://github.com/pixijs/filters), MIT, Copyright (c)
// 2013-2025 Mathew Groves, Chad Engler. Changed for Thauma: the ring repeats on the effect's own
// clock, four at a time, each eased in from nothing and out to nothing; no change of brightness;
// sizes in screen heights; still at the point itself; the plane folded back at the edges.
vec2 ringPush(vec2 d, float dist, float age, float halfWidth, float push, float reach) {
    float diff = (dist - age * reach * exp2((uDetail - 0.5) * 2.0)) / halfWidth;
    if (abs(diff) >= 1.0) return vec2(0.0);
    float fade = smoothstep(0.0, 0.1, age) * (1.0 - age * age);
    float p = 1.0 - diff * diff;
    return d / dist * 1.25 * sin(diff * kHalfTurn) * p * push * fade;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 centre = vec2((0.1 + 0.8 * uKnob.x - 0.5) * uAspect, 0.0);
    vec2 p = toPlane(uv);
    vec2 d = p - centre;
    float dist = length(d);
    float halfWidth = 0.03 * pow(8.0, uKnob.y);
    float push = 0.75 * halfWidth * uKnob.z;
    // A ring is gone by the time its inner edge reaches the farthest corner.
    float reach = length(vec2(0.5 * uAspect + abs(centre.x), 0.5)) + halfWidth;
    vec2 offset = vec2(0.0);
    if (dist > 0.0) {
        // Each ring lives four of the clock's steps: ring k is k steps older than the newest.
        float young = fract(uPhase);
        for (int k = 0; k < kPebbleRings; ++k)
            offset += ringPush(d, dist, (young + float(k)) / float(kPebbleRings), halfWidth, push, reach);
        offset *= smoothstep(0.0, halfWidth, dist);
    }
    vec3 rippled = mirrored(toUV(p + offset));
    // Height (knob 6, effect upgrades train D, 13 Nov 2026): the rings catch light. To the right
    // each ring's leading slope is lit and its trailing slope shaded, as a wave under a lamp; to
    // the left every slope darkens, a ring of shadow on the water. Flat at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4 && dist > 0.0) {
        float h = abs(uKnob2.x - 0.5) * 2.0;
        float slopeOut = dot(offset, d) / (dist * max(push, 1e-5));  // the ring's push outward, about -1.25 to 1.25
        float lift = uKnob2.x > 0.5 ? h * 0.6 * slopeOut : -h * 0.5 * abs(slopeOut);
        rippled *= max(1.0 + lift, 0.0);
    }
    return fadeIn(base, rippled, uAmount);
}

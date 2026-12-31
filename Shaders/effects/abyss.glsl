// Abyss (black hole): a black hole over the picture. What lies behind it is bent round it into a
// thin bright ring (the Einstein ring), a second, flipped copy of the scene sits just inside the
// ring, and the middle is a true black void; spin drags the picture round the hole, most near it.
// Far away the picture is all but untouched. The bend is the point-mass lens equation: a point at
// distance r from the hole shows what lies behind it at r - rE^2 / r (rE the ring's radius), which
// passes through the hole inside the ring and so gives the flipped second image. Knob A mass (the
// ring 0.05 to 0.3 screen heights across the middle), knob B spin, knob C place (the middle; the
// picture's light, followed slowly by the Measures part's follower on the processor; or a slow
// orbit, once in 40 seconds), knob D ring glow (the light of what is behind the hole, warm, on the
// ring). The amount fades it in. Thauma's own maths from the textbook: the point-mass gravitational
// lens, and frame dragging as a twist. Knobs 6 to 9: disc, whirl, x and y (each still in its middle).
const float kAbyssHorizon = 0.47;          // the void's radius, a share of the ring's
const float kAbyssOrbit = 0.2;             // screen heights from the middle
#define kAbyssRingWidth (0.12 * exp2((uDetail - 0.5) * 3.0))        // the ring's glow, a share of its radius
const vec3 kAbyssWarm = vec3(1.0, 0.75, 0.45);

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 c = vec2(0.5);
    if (uChoice.z == 1) c = uFollow.xy;
    else if (uChoice.z == 2) c = 0.5 + kAbyssOrbit * vec2(cos(kTurn * uPhase), sin(kTurn * uPhase)) / vec2(uAspect, 1.0);
    // X and Y (knobs 8 and 9, Athron's test notes, 15 Nov 2026): the hole moved from where Place puts
    // it, up to half the screen each way (left and down at the left, right and up at the right); none
    // in the middle. A mover on each gives the hole any path.
    c += vec2(uKnob2.z - 0.5, uKnob2.w - 0.5);
    vec2 d = (uv - c) * vec2(uAspect, 1.0);
    float r2 = dot(d, d), r = sqrt(r2);
    float rE = mix(0.05, 0.3, uKnob.x);
    float rH = kAbyssHorizon * rE;
    // Whirl (knob 7, Athron's test notes, 15 Nov 2026): either side of the middle, the flipped image
    // inside the ring and the disc's streaks wheel round the hole, left one way and right the other,
    // and Spin's drag turns to follow: the left eases it round to the other way. uFollow.z carries how
    // far round the whirl has gone, in turns, added up by the engine (engine_effects.cpp), so turning
    // the knob never jumps; back at the middle it glides home. Still in the middle, as it always was.
    float whirlSide = uKnob2.y - 0.5;
    float whirl = kTurn * uFollow.z;
    float dragWay = whirlSide < 0.0 ? 1.0 - 2.0 * smoothstep(0.0, 0.15, -whirlSide) : 1.0;
    vec2 src = d * (1.0 - rE * rE / max(r2, 1e-5));
    src = turn(src, dragWay * uKnob.y * 1.2 * rE * rE / max(r2, rE * rE * 0.25));
    vec3 full = mirrored(c + src / vec2(uAspect, 1.0));
    if (abs(whirl) > 1e-6) {
        // Inside the ring the image turns whole (a whole turn of the clock looks the same, so its wrap
        // never jumps); just outside it fades back to the unturned picture under the ring's glow.
        float inside = 1.0 - smoothstep(rE, 1.15 * rE, r);
        if (inside > 0.0) full = mix(full, mirrored(c + turn(src, whirl) / vec2(uAspect, 1.0)), inside);
    }
    full *= smoothstep(rH, 1.15 * rH, r);
    // The ring: the light of what lies behind the hole (the picture there, softened), and a floor.
    float behind = lum(texture(uBlur3, c).rgb) + 0.2;
    float q = (r - rE) / (kAbyssRingWidth * rE);  // squared by multiplying: pow of a negative is undefined
    float ring = exp(-q * q);
    full = addLight(full, kAbyssWarm * (ring * uKnob.w * 2.0 * behind));
    // Disc (knob 6, effect upgrades train E, 13 Nov 2026): an accretion disc round the hole, from
    // just outside the ring to three ring radii, brighter toward the hole and streaked round it.
    // To the right it glows with the light of what lies behind the hole, warm; to the left it is a
    // dark dust lane that dims the picture there. Nothing at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float band = smoothstep(rE, 1.3 * rE, r) * (1.0 - smoothstep(2.2 * rE, 3.0 * rE, r));
        float ang = atan(d.y, d.x);
        float streaks = 0.6 + 0.4 * sin(7.0 * (ang - whirl) + 30.0 * r / rE);  // seven arms: a whole whirl looks the same
        float disc = band * streaks * rE * rE / max(r * r, 1e-5);
        float t = abs(uKnob2.x - 0.5) * 2.0;
        if (uKnob2.x > 0.5) full = addLight(full, kAbyssWarm * (t * 3.0 * disc * behind));
        else full *= 1.0 - t * 0.85 * min(disc * 1.5, 1.0);
    }
    return fadeIn(base, full, uAmount);
}

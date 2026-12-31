// Puppet (the picture hung from its lights): the picture hangs from its brightest places like
// cloth from pegs, sagging between them. The Measures part finds the four brightest places; the
// processor keeps a peg on a spring for each (damped at 0.7, so it swings after a light that moves
// and settles with a small bounce) and how much each peg holds: how far its light stands above the
// picture's mean, so an evenly lit picture has no pegs and barely changes. Near a peg the cloth is
// held up and gathered toward it a little; away from every peg it falls by the sag; a fast-moving
// peg lifts and drops the whole cloth a little more. The folds, where the sag changes fastest,
// darken. Knob A sag (0 to 0.15 screen heights), knob B spring (slow, about two seconds, to fast,
// a third of a second, on the processor), knob C reach (how far a peg holds the cloth up, 0.2 to
// 0.8 screen heights), knob D shade (folds up to 20% darker), the fifth control pleats. Edges fold back as mirrors. The
// amount fades it in. Thauma's own maths (a sag between supports; damped springs on the supports).
//
// The marionette (Athron's test notes, 15 Nov 2026: "subtle, not obvious, I don't really understand
// what it's doing"; docs/design/effects-i6-measures.md). Knobs 6 to 9, each at 0 the picture above:
// knob 6 grip (the four brightest places hold however dim the picture, so it always hangs, and each
// holds a wider patch round it firm), knob 7
// strings (the rig shows: a string from the top edge down to each peg, a bead where it holds, its
// shadow on the cloth, and a dark stage where the cloth has fallen away from the top), knob 8 tug
// (every string pulled up, lifting the cloth round its peg up to 0.15 screen heights; each peg's
// lift is a spring on the processor, so a mover on it makes the puppet jerk and bounce, the four
// pegs a little out of step) and knob 9 weight (heavier cloth: up to three times the sag, and the
// pegs swing slower, wider and longer). Nothing new shows while the sag is at 0, so a look with no sag is unchanged.

uniform vec4 uPuppetLift;  // each peg's tug spring: how far it is from where the tug knob puts it, screen heights

const float kPuppetLift = 0.15;  // the tug at full: screen heights each string lifts its peg (0.2 until 16 Nov 2026, flash)

// Each peg's hold: what the processor measured, raised toward full by the grip; none for a peg not
// yet placed (the processor sends -1 until its first numbers arrive).
float puppetHold(int i) { return uPegs[i].z < 0.0 ? 0.0 : mix(uPegs[i].z, 1.0, uKnob2.x); }
// Each peg's lift by the tug, with its spring's swing.
float puppetLift(int i) {
    return uKnob2.z * kPuppetLift + (i == 0 ? uPuppetLift.x : i == 1 ? uPuppetLift.y : i == 2 ? uPuppetLift.z : uPuppetLift.w);
}

// The cloth's fall at p (screen-height units, up positive) and its pull toward the pegs.
vec3 puppetFall(vec2 p, float sag, float reach) {
    float held = 0.0, weights = 0.0, lifted = 0.0;
    vec2 pull = vec2(0.0);
    for (int i = 0; i < 4; ++i) {
        float w = puppetHold(i);
        if (w <= 0.0) continue;
        vec2 to = toPlane(uPegs[i].xy) - p;
        float r = length(to);
        // 0 at the peg, 1 beyond its reach; the grip holds a wider patch round the peg firm.
        float h = smoothstep(0.35 * uKnob2.x * reach, reach, r);
        held += w * h;
        weights += w;
        // Gathered toward each peg within its reach, fading to nothing at the peg itself and at
        // the reach's edge, so the pulls of two pegs meet without a crease.
        pull += w * (1.0 - h) * to / max(r, 0.05);
        // Its string's tug lifts the cloth round it, most at the peg.
        lifted += min(w, 1.0) * (1.0 - h) * puppetLift(i);
    }
    if (weights <= 1e-5) return vec3(0.0);
    float strength = clamp(weights, 0.0, 1.0);  // weak pegs hold little: the cloth barely hangs
    float fall = sag * strength * held / weights - lifted;
    return vec3(0.3 * sag * strength * pull / weights, fall);
}

// A thin line of light across d (screen heights from its middle), `wide` across, a pixel soft.
float puppetLine(float d, float wide) {
    float px = 1.0 / (1080.0 * max(uPixelScale, 0.1));
    return 1.0 - smoothstep(0.5 * wide, 0.5 * wide + 1.5 * px, abs(d));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float sag = 0.15 * uKnob.x * (1.0 + 2.0 * uKnob2.w);  // the weight: up to three times the sag
    float reach = mix(0.2, 0.8, uKnob.z);
    // The pegs' mean speed up, for the bob (a fast light lifts and drops the cloth).
    float bob = 0.0, weights = 0.0;
    for (int i = 0; i < 4; ++i) {
        bob += puppetHold(i) * uPegs[i].w;
        weights += puppetHold(i);
    }
    bob = weights > 1e-5 ? clamp(bob / weights, -2.0, 2.0) : 0.0;
    vec2 p = toPlane(uv);
    vec3 f = puppetFall(p, sag, reach);
    float fall = f.z - 0.1 * sag * bob;  // the bob the fifth control gave at its middle
    // Pleats (the fifth control since 12 Nov 2026, puppet-2; as Bob Depth it showed nothing): none
    // at its middle; either way from it the falling cloth gathers into upright folds where it
    // hangs, wide ones to the left, fine ones to the right. Where the pegs hold it there are none.
    float pleats = abs(uDetail - 0.5) * 2.0;
    float across = uDetail < 0.5 ? 8.0 : 24.0;  // folds a screen height
    float hang = sag > 1e-5 ? clamp(f.z / sag, 0.0, 1.0) : 0.0;
    float wave = sin(kTurn * across * p.x);
    float pleat = pleats * hang * wave;
    // The cloth fell: this pixel shows what hung above it, and what the pegs gathered in.
    vec2 at = toUV(p - f.xy + vec2(0.012 * pleat / across * 8.0, fall));
    vec3 c = mirrored(at);
    c *= 1.0 - 0.18 * pleats * hang * (0.5 + 0.5 * cos(kTurn * across * p.x));
    // Folds: the slope of the fall, measured a step away each way.
    const float kStep = 0.01;
    float fx = puppetFall(p + vec2(kStep, 0.0), sag, reach).z - f.z;
    float fy = puppetFall(p + vec2(0.0, kStep), sag, reach).z - f.z;
    float slope = length(vec2(fx, fy)) / kStep;
    c *= 1.0 - 0.2 * uKnob.w * clamp(slope / 0.25, 0.0, 1.0);

    // The rig (knob 7), shown as far as the cloth hangs: none with no sag.
    float rig = uKnob2.y * smoothstep(0.0, 0.1, uKnob.x);
    if (rig > 0.0) {
        // The stage: where the cloth has fallen away from the top edge it shows the dark behind,
        // the picture's own top dimmed to a sixth, with a shadow just under the cloth's hem.
        float over = (at.y - 1.0) * 1080.0 * max(uPixelScale, 0.1);  // pixels past the top edge
        float stage = smoothstep(-1.0, 1.0, over);
        float hem = (1.0 - stage) * smoothstep(0.975, 1.0, at.y);
        c *= 1.0 - rig * 0.35 * hem;
        c = mix(c, c * 0.16, rig * stage);
        // The strings: straight up from each peg (lifted by its tug) to the top edge, pale, with a
        // shadow on the cloth below and to the right, and a bead where each holds.
        float wide = 0.0026, top = 0.5;
        vec3 strings = vec3(0.0);
        float shade = 0.0;
        for (int i = 0; i < 4; ++i) {
            float w = clamp(puppetHold(i), 0.0, 1.0);
            if (w <= 0.02) continue;
            vec2 peg = toPlane(uPegs[i].xy) + vec2(0.0, puppetLift(i));
            float along = smoothstep(peg.y - 0.002, peg.y + 0.004, p.y) * step(p.y, top);
            strings += w * along * puppetLine(p.x - peg.x, wide) * vec3(0.95, 0.88, 0.74);
            vec2 q = p - vec2(0.007, -0.005);
            shade = max(shade, w * (1.0 - stage) * smoothstep(peg.y - 0.002, peg.y + 0.004, q.y) * puppetLine(q.x - peg.x, 2.5 * wide));
            float bead = length(p - peg);
            shade = max(shade, w * puppetLine(bead, 0.026));
            strings += w * puppetLine(bead, 0.016) * vec3(1.0, 0.93, 0.8);
        }
        c *= 1.0 - rig * 0.55 * shade;
        c = addLight(c, rig * strings);
    }
    return fadeIn(base, c, uAmount);
}

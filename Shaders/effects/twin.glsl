// Twin (what the mirror agrees with): only what the picture shares with its own reflection
// survives; the parts that differ from their mirror image fade to a dim ghost. Fold draws a
// mirror; Twin judges the picture against one and keeps what is symmetric, copying nothing. A face
// centred on the axis stays, most of a background ghosts, and a picture with no symmetry at all
// comes out almost all ghost. Where a part and its reflection agree, a tenth of the reflection is
// added, sealing the pair. Knob A axis position (a fifth to four fifths of the way across), knob B
// axis angle (level at the left, upright in the middle, on round to 162 degrees; the last tenth
// sets it turning, once in 40 seconds), knob C tolerance (how different a part may be from its
// reflection and still count as agreeing), knob D ghost (what does not agree goes dark grey, to
// faintly in its own colours). The amount fades it in. Thauma's own maths (reflection about a
// line, and the colour distance between a point and its reflection).

// Twin's 1.1 lift (15 Nov 2026, Athron's "pimp this out"): knob 7 mirrors (one mirror line, or
// two, three or four through the same point, evenly turned: a kaleidoscope judge; a part is held
// against every reflection and agrees as far as it agrees with them on average), knob 8 glow (the
// parts that agree light up in rainbow colours that follow the mirrors and flow outward once in
// four bars, with a bright seam along each mirror line and a rim round each agreeing shape),
// knob 9 clash (what does not agree burns with the clash between the picture and its reflections,
// a bright difference in turning colours, instead of fading to the ghost). Each at 0 (one mirror,
// no glow, no clash) draws exactly the old picture.

// One rainbow colour, linear light, lifted toward the same lightness at every hue but never past
// 1.5 in any channel (a pure blue cannot be made as light as a yellow without blowing out).
vec3 twinHue(float h) {
    vec3 c = 0.5 + 0.5 * cos(kTurn * (h + vec3(0.0, -1.0 / 3.0, 1.0 / 3.0)));
    c *= c;
    return min(c / max(lum(c), 0.15) * 0.4, vec3(1.5));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    vec2 c = vec2((mix(0.2, 0.8, uKnob.x) - 0.5) * uAspect, 0.0);
    // The knob's angle (162 degrees by nine tenths), and on top the clock's: the engine holds the
    // clock at nothing under nine tenths and runs it from there above, so the turning starts from
    // where the knob left the line (finding twin-1, 11 Nov 2026).
    float theta = (min(uKnob.y, 0.9) * 0.5 + uPhase) * kTurn;
    vec2 q = p - c;
    // Each mirror line through c, turned evenly over half a turn; the first is the old one. Each
    // reflection is judged on square-rooted light so dark parts count as fairly as bright ones.
    int lines = clamp(uChoice2.y, 0, 3) + 1;
    float tol = mix(0.05, 0.6, uKnob.z);
    float agreeSum = 0.0, seamDist = 1e9;
    vec3 sealSum = vec3(0.0), twinSum = vec3(0.0);
    for (int k = 0; k < 4; ++k) {
        if (k >= lines) break;
        float a = theta + float(k) * kTurn * 0.5 / float(lines);
        vec2 axis = vec2(cos(a), sin(a));
        // The reflection about the line through c along the axis.
        vec2 mirrored_ = c + 2.0 * dot(q, axis) * axis - q;
        vec3 twin = mirrored(toUV(mirrored_));
        float apart = length(sqrt(max(base, vec3(0.0))) - sqrt(max(twin, vec3(0.0))));
        float agreeK = smoothstep(0.0, 1.0, 1.0 - clamp(apart / tol, 0.0, 1.0));
        agreeK = pow(agreeK, exp2((uDetail - 0.5) * 3.0));
        agreeSum += agreeK;
        sealSum += agreeK * twin;
        twinSum += twin;
        seamDist = min(seamDist, abs(dot(q, vec2(-axis.y, axis.x))));
    }
    float n = float(lines);
    float agree = agreeSum / n;
    float l = lum(base);
    vec3 ghost = mix(vec3(l) * 0.25, base * 0.45, uKnob.w);
    // Clash (knob 9): what does not agree shows how it differs from its reflections, the
    // difference lifted and turned through the colours by where it lies round the mirror point.
    float clash = uKnob2.w;
    float spokes = atan(q.y, q.x + 1e-7) - theta;  // never atan(0, 0), on the mirror point itself
    float sector = kTurn * 0.5 / n;
    float folded = abs(mod(spokes, 2.0 * sector) - sector) / sector;  // 0..1, the same in every reflection
    float flow = (uBarCount + uBarPhase) * 0.25;                       // once round in four bars
    if (clash > 0.0) {
        vec3 diff = abs(base - twinSum / n);
        float d = length(diff);
        vec3 burn = min(mix(diff, twinHue(folded * 0.5 + length(q) * 1.5 + flow) * d, 0.5) * 3.0, vec3(max(2.0, maxChannel(base))));
        ghost = mix(ghost, burn, clash);
    }
    vec3 full = mix(ghost, base, agree) + 0.1 * sealSum / n;
    // Glow (knob 8): rainbow light on what agrees, rings flowing out from the mirror point over the
    // bar, a seam of light down each mirror line where it agrees, and a rim round each agreeing
    // shape (how fast agreement changes from pixel to pixel).
    float glow = uKnob2.z;
    if (glow > 0.0) {
        vec3 hue = twinHue(folded * 0.35 + length(q) * 1.2 - flow);
        float seam = exp(-pow(seamDist / (0.006 + 0.01 * glow), 2.0)) * agree;
        float rim = smoothstep(0.2, 1.0, fwidth(agree) * 3.0);  // soft: grain flipping agreement pixel to pixel lights little
        full += hue * glow * (agree * agree * (0.3 + 1.2 * l) + 0.8 * rim) + vec3(1.0, 0.95, 0.9) * 1.2 * seam * glow;
    }
    // Show (knob 6, effect upgrades train E, 13 Nov 2026): the judge made readable. To the right
    // the parts that agree are washed green, to the left the parts that do not are washed red,
    // each as strongly as the knob is turned; nothing at the middle.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float show = abs(uKnob2.x - 0.5) * 2.0;
        if (uKnob2.x > 0.5) full = mix(full, vec3(0.1, 0.9, 0.2) * (0.2 + l), show * agree);
        else full = mix(full, vec3(0.9, 0.1, 0.1) * (0.2 + l), show * (1.0 - agree));
    }
    full = min(full, vec3(max(7.5, maxChannel(base))));  // the seal never lifts light past the guards' ceiling
    return fadeIn(base, full, uAmount);
}

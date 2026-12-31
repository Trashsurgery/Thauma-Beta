// Daub (reworked 15 Nov 2026, Athron's test notes: "not just colored blobs on the screen ... blobs
// that distort the image underneath ... no flat colors, no overlay images ... an FX"): on the beat a
// painter's knife lands on the picture and drags its paint. Nothing is added: every colour on the
// screen is the picture's own. Where the knife lands it picks up the picture under it and carries
// it along its stroke, so the stroke shows the picture stretched into streaks behind a moving
// mound of it; the paint piles up into a ridge round its edge, and the ridge, the bristle grooves
// and the wet sheen are lit from the upper left, so the smear stands up off the glass. After the
// stroke the wet paint goes on creeping a little; at the end of its life it flows back to the
// picture, never a pop. Later daubs drag the paint the earlier ones left.
// Daubs belong to beats, not to the count: beat b of the 64 in the bar clock's round always has the
// same spot, size, way and life, and the count only says which beats get one (every 2 bars: the
// first beat of every second bar; every bar adds the other first beats; every 2 beats adds the
// third beats; every beat adds the rest), so turning the count never moves what is on the glass.
// Nothing is kept: every frame the engine works each daub out afresh from the bar clock, so a
// daub's age is the time since its beat.
// Knob A size, knob B count, knob C run (how far a stroke drags: a short press to a long drag),
// knob D gloss (flat bend to thick wet paint); knob 6 push (how much of the picture the knife
// carries), knob 7 way (which way the strokes go), knob 8 twist (the stroke curls into a hook),
// knob 9 bristle (a clean knife to a coarse dry brush); the fifth control is lasting (how long a
// daub stays). Thauma's own maths.
// The knife's plan for each daub alive (where it lands, which way, how far it has got, how much
// of it is still there) is the same at every pixel, so the engine works it out once a frame
// (src/daub_plan.h) and sends it here, youngest first, seven rows a daub:
//   0 the middle of the part travelled (x, y), how far its paint can reach from there, its radius
//   1 where the stroke starts (x, y), its way (x, y)
//   2 the middle of its curl (x, y), the curl's radius (signed by its turn; 0 when straight), the
//     mound's spin
//   3 the head now (x, y), how far it has gone, the knife's radius now
//   4 the curl's middle way (x, y), the turn there, the bristle grooves' phase
//   5 the knife's lobes (sine parts), its age in bars
//   6 the knife's lobes (cosine parts), its life in bars
// (How much of it is there and how wet it is are worked out here from its age, with the bar's
// length: the same sums as the plan's.)
const int kDaubRows = 7;
uniform vec4 uDaub[16 * kDaubRows];
uniform int uDaubCount;
const float kDaubLandSeconds = 0.12;  // the knife comes down over this long, never a one-frame pop

// The knife's edge in the direction `u` (a unit vector), as a share of its radius: soft lobes 2, 3
// and 5 a round, built up from u by doubling and adding angles.
float daubLobes(vec2 u, vec3 sn, vec3 cs) {
    vec2 a2 = vec2(u.x * u.x - u.y * u.y, 2.0 * u.x * u.y);
    vec2 a3 = vec2(a2.x * u.x - a2.y * u.y, a2.y * u.x + a2.x * u.y);
    vec2 a5 = vec2(a3.x * a2.x - a3.y * a2.y, a3.y * a2.x + a3.x * a2.y);
    return 1.0 + dot(sn, vec3(a2.y, a3.y, a5.y)) + dot(cs, vec3(a2.x, a3.x, a5.x));
}

// The paint's height at `s` rim widths inside its edge, and its slope: a rounded bead standing
// up at the edge, settling lower in the middle.
vec2 daubBead(float s) {
    float u = clamp(s / 0.55, 0.0, 1.0);
    float up = u * u * (3.0 - 2.0 * u);
    float upSlope = s > 0.0 && s < 0.55 ? 6.0 * u * (1.0 - u) / 0.55 : 0.0;
    float v = clamp((s - 0.55) / 1.85, 0.0, 1.0);
    float settle = 1.0 - 0.45 * v * v * (3.0 - 2.0 * v);
    float settleSlope = s > 0.55 && s < 2.4 ? -0.45 * 6.0 * v * (1.0 - v) / 1.85 : 0.0;
    return vec2(up * settle, upSlope * settle + up * settleSlope);
}

vec2 daubTurn(vec2 v, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float pixel = 1.0 / (1080.0 * uPixelScale);   // a pixel, in screen heights
    float gloss = uKnob.w;
    float push = uKnob2.x;
    float bristle = uKnob2.w;
    float carryMost = mix(0.3, 1.0, push);                // the share of its stroke the picture is carried
    // Lasting, the fifth control: toward the top a daub keeps its whole hold longer, flowing back
    // in the last tenth of its life, not the last three tenths (its life itself is in the plan).
    float fadeShare = mix(0.3, 0.1, clamp(2.0 * uDetail - 1.0, 0.0, 1.0));

    const vec3 light = vec3(-0.56, 0.61, 0.56);           // from the upper left, toward the glass
    const vec3 halfway = vec3(-0.31, 0.34, 0.89);         // between the light and the eye

    // Youngest first: the youngest paint lies on top, and what it carried is the picture as the
    // older daubs left it, so the point read moves on through each in turn.
    vec2 q = p;
    vec2 slope = vec2(0.0);    // the paint's slope, all daubs together (lights the ridges)
    float wetShine = 0.0;      // how wet and glossy the top paint is here
    float shadow = 0.0;        // the paint's shadow on what lies beside it
    float relief = 0.0;        // how much the slope lights the picture here
    float through = 1.0;       // how much of the older paint's relief still shows
    int count = min(uDaubCount, 16);
    for (int i = 0; i < count; ++i) {
        int at = i * kDaubRows;
        // First, cheaply: every point of its paint lies within its reach of the stroke's middle.
        vec4 midRow = uDaub[at];
        vec2 mq = q - midRow.xy;
        if (dot(mq, mq) > midRow.z * midRow.z) continue;
        float r = midRow.w;
        vec4 startRow = uDaub[at + 1], curlRow = uDaub[at + 2], headRow = uDaub[at + 3], turnRow = uDaub[at + 4];
        vec2 s0 = startRow.xy, d = startRow.zw, o = curlRow.xy, h = headRow.xy;
        float l = headRow.z, rg = headRow.w;
        bool bent = curlRow.z != 0.0;
        float rr = abs(curlRow.z), sg = curlRow.z < 0.0 ? -1.0 : 1.0;

        float a, side;   // how far along the path this point lies, and how far from it
        float across;    // the same distance, signed (the grooves run along it, never mirrored)
        vec2 acrossWay;  // and the way it grows
        vec2 wv = q - o;
        if (bent) {
            float wl = max(length(wv), 1e-5);
            // The angle round `o` from the path's middle, so the turn where the angle wraps
            // lies across the circle from the paint, never in it.
            vec2 mv = turnRow.xy;
            a = (atan(sg * (mv.x * wv.y - mv.y * wv.x), dot(mv, wv)) + turnRow.z) * rr;
            across = wl - rr;
            acrossWay = wv / wl;
        } else {
            vec2 v = q - s0;
            a = dot(v, d);
            across = dot(v, vec2(-d.y, d.x));
            acrossWay = vec2(-d.y, d.x);
        }
        side = abs(across);
        vec2 out2 = across < 0.0 ? -acrossWay : acrossWay;   // the way out from the path here
        vec2 hq = q - h;
        float hl = max(length(hq), 1e-5);
        // Second, still cheaply: past the trail's widest (1.06 of the knife) and the lobes' furthest
        // (1.45), by more than the soft edge reaches (0.45 radii, and the join's 0.075 inside it),
        // nothing of this daub shows here.
        vec2 e = a < 0.0 ? q - s0 : hq;
        float capsule = (a < 0.0 || a > l) ? length(e) : side;
        if (min(capsule - 1.06 * rg, hl - 1.45 * rg) > 0.55 * r) continue;

        float ac = clamp(a, 0.0, l);
        float trailShare = l > 1e-5 ? ac / l : 1.0;
        // The trail's edge: narrower toward where it started, a little uneven along it, and under
        // a coarse brush its tail breaks into separate hairs.
        float grooveAt = turnRow.w;
        float groove = 0.0, grooveSlope = 0.0;
        if (bristle > 0.0) {
            float g1 = across * (23.0 / r) + grooveAt, g2 = across * (41.0 / r) + 2.3 * grooveAt;
            groove = 0.6 * sin(g1) + 0.4 * sin(g2);
            grooveSlope = (0.6 * 23.0 * cos(g1) + 0.4 * 41.0 * cos(g2)) / r;
        }
        float trailR = rg * mix(0.7, 1.0, trailShare) * (1.0 + 0.06 * sin(ac * (3.1 / r) + grooveAt));
        trailR -= bristle * r * 0.35 * (1.0 - trailShare) * (0.5 + 0.5 * groove);
        float dTrail;
        vec2 gTrail;
        if (a < 0.0 || a > l) {
            float el = max(length(e), 1e-5);
            dTrail = el - trailR;
            gTrail = e / el;
        } else {
            dTrail = side - trailR;
            gTrail = out2;
        }
        // The mound of paint the knife pushes ahead: its own lobed edge, joined smoothly on.
        vec4 sinRow = uDaub[at + 5], cosRow = uDaub[at + 6];
        // The knife comes down over a tenth of a second; in the last of its life it all flows back.
        float ageBars = sinRow.w, lifeShare = clamp(ageBars / cosRow.w, 0.0, 1.0);
        float down = smoothstep(0.0, kDaubLandSeconds, ageBars * uBarSeconds);
        float fade = 1.0 - smoothstep(1.0 - fadeShare, 1.0, lifeShare);
        float hold = down * fade * fade * (3.0 - 2.0 * fade);
        float wet = 1.0 - smoothstep(0.0, 0.6, lifeShare);
        float dHead = hl - rg * daubLobes(hq / hl, sinRow.xyz, cosRow.xyz);
        float k = 0.3 * r;
        float join = clamp(0.5 + 0.5 * (dTrail - dHead) / k, 0.0, 1.0);   // 1: the head's
        float dist = mix(dTrail, dHead, join) - k * join * (1.0 - join);
        vec2 grad = normalize(mix(gTrail, hq / hl, join) + vec2(1e-6, 0.0));

        // The drag: the picture is read from back along the stroke, carried furthest at the head;
        // under a brush each hair carries a different share, so the paint streaks.
        float w = clamp(0.5 - dist / (0.9 * r), 0.0, 1.0);
        w = w * w * (3.0 - 2.0 * w) * hold;
        if (w <= 0.0 && dist > 0.35 * r) continue;
        float hairs = (1.0 - join) * bristle;
        float carry = carryMost * (1.0 - 0.45 * hairs * (0.5 + 0.5 * groove)) * ac;
        vec2 from = bent ? o + daubTurn(wv, -sg * carry / rr) : q - carry * d;
        // The mound is squeezed out from under the knife.
        float inHead = clamp(1.0 - hl * hl / (rg * rg), 0.0, 1.0);
        from -= hq * (0.3 * push * inHead * inHead);
        // What the curl could not take, the knife's turn takes: the mound swirls as it goes.
        float spin = curlRow.w * inHead;
        if (abs(spin) > 1e-4) from = h + daubTurn(from - h, -spin);

        // The paint's height and slope: the bead at the edge, thicker toward the head, with the
        // bristle grooves down the trail.
        float rim = max(0.22 * r, 2.5 * pixel);
        float inside = -dist / rim;
        float beadSlope = daubBead(inside).y;
        float thick = mix(0.5, 1.0, trailShare);
        float grooveDeep = 0.2 * hairs * step(0.0, inside) * smoothstep(0.0, 1.2, inside);
        vec2 hSlope = thick * (beadSlope * (-grad / rim) + grooveDeep * grooveSlope * acrossWay);
        // The paint is a little lens: it bends what it carries along its slope.
        from -= hSlope * r * r * 0.05 * gloss * hold;

        q = mix(q, from, w);
        float cover = smoothstep(-0.5, 0.5, inside) * hold;
        // (Younger paint lies on top; the older's ridges still show a little through it.)
        slope += through * cover * hSlope * r;
        relief += through * cover;
        wetShine += through * cover * wet;
        through *= 1.0 - 0.7 * cover;
        // Its shadow, cast down and right by the light, on whatever lies just outside its edge.
        vec2 drop = r * 0.1 * vec2(0.7, -0.7);
        float sh = 1.0 - smoothstep(0.0, 0.18 * r, dist - dot(grad, drop));
        shadow = max(shadow, sh * step(0.0, dist) * hold * (0.15 + 0.25 * gloss));
    }

    vec3 col = mirrored(toUV(q));
    relief = min(relief, 1.0);
    if (relief > 0.0 || shadow > 0.0) {
        // Lit from the upper left: gloss raises the paint's relief and its wet shine.
        float steep = mix(0.12, 0.42, gloss);
        vec3 normal = normalize(vec3(-slope * steep, 1.0));
        float lit = dot(normal, light) / light.z;
        col *= clamp(mix(1.0, lit, mix(0.35, 0.9, gloss) * relief), 0.35, 1.7);
        float facing = max(dot(normal, halfway), 0.0);
        float f2 = facing * facing, f4 = f2 * f2, f8 = f4 * f4, f32 = f8 * f8 * f8 * f8;
        float shine = f32 * f32;                          // a sharp, small highlight (the 64th power)
        col = addLight(col, vec3(0.8 * shine * wetShine * mix(0.1, 1.4, gloss)));
        col *= 1.0 - shadow * (1.0 - relief);
    }
    return fadeIn(base, col, uAmount);
}

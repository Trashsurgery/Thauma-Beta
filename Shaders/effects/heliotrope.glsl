// Heliotrope (the picture leans to its light): the picture leans toward where its own light sits,
// as a plant leans to the sun. The Measures part finds where the light sits (lightness squared, so
// the bright parts lead) and a slow follower on the processor eases toward it (uFollow: its offset
// from the middle), so the lean is always slow and smooth and never jumps. Lean: the picture plane
// tilts toward the light, the side toward it coming forward (larger) and the far side falling away
// (smaller and a little darker), a perspective lean. Tip: the frame instead rocks about a pin, at
// the bottom middle or the middle, tipping toward the heavier (brighter) side like a balance, the
// light's height lifting it slightly. A light an eighth of the screen off the middle gives the full
// lean (Leaning, the fifth control, moves that); a picture lit evenly barely moves. Knob A lean (0 to 0.4), knob B follow (0.3 to 5 seconds, on the
// processor), knob C shade and pin (0 to 0.5: how much the far side darkens; past 0.5 also moves the
// tip's pin to the middle), knob D mode (lean, tip). Edges fold back as mirrors. The amount fades
// it in. Thauma's own maths (an image's brightness centroid; a projective lean; a turn about a pin).
#define kHelioMostTip (0.5236 * exp2((uDetail - 0.5) * 2.0))  // 30 degrees
// Leaning, the fifth control (effect upgrades, 12 Nov 2026; Tilt Limit before, which Lean never
// read): in Lean, which way and how hard the picture leans to its light. At the middle as it always
// was: toward the light, a light an eighth of the screen off giving the full lean. To the right it
// leans harder (up to three times) and sooner (the full lean by a twenty-fourth of the screen). To
// the left it leans the other way, away from its light as a shade plant does: no lean at all a
// quarter of the way, and at the end one and a half times the lean away. Both halves show whatever
// the light's place, which a reach alone could not (a light past the reach already had all the
// lean). The lean's strength is held under 0.85, where the far side would fold through itself; the
// old maths never passed 0.56. In Tip it still sets how far the frame may tip, as before.
#define kHelioReach (uDetail > 0.5 ? 0.12 * exp2((0.5 - uDetail) * 3.0) : 0.12)
#define kHelioGain (abs(uDetail - 0.5) < 1e-4 ? 1.0 : uDetail < 0.5 ? 1.0 - (0.5 - uDetail) * 5.0 : 1.0 + (uDetail - 0.5) * 4.0)

// Knobs 6 to 9 (the rework, 15 Nov 2026; docs/design/effects-heliotrope-rework.md: Athron's test note
// "too subtle overall, not obvious what it really does"). Each rests at 0, where the picture is as
// it always was, so his saved looks play unchanged. They follow the sun: the brightest places in the
// picture (uPegs[1], eased on the processor at the Follow knob's pace), which wander right across
// the frame where the centre of all the light barely leaves the middle; uPegs[2] trails the sun
// two and a half times slower, so far cards turn after near ones.
//   Turn (6): the picture becomes a card standing back in the dark that turns in space to face its
//     sun, up to 55 degrees each way, in true perspective.
//   Sun (7): a warm sun glows where the light is and lights a pool around it, the rest dimming, so
//     the eye sees what the picture turns to.
//   Field (8): one card, or a field of 2 to 12 rows of small cards, each turning from where it
//     stands to face the sun, like a field of sunflowers (with Turn at 0 they still turn 60%).
//   Sway (9): the card, or each card of the field, sways on its stem, a swing a bar with a slower
//     swing over two bars, the field's cards in a wave like wind across a field.
#define kHelioTurnMost 0.96   // 55 degrees
#define kHelioEye 1.7         // the eye's distance from the screen, in screen heights
#define kHelioGap 0.86        // a field card's share of its cell
#define kHelioSunWarm vec3(1.0, 0.72, 0.38)

// Where screen point q (plane units) lands on a card centred on screen at c, half size h, turned to
// face the sun by yaw (toward +x) and pitch (toward +y), pushed back so it looks k times smaller at
// rest (so its near edge, turned toward the eye, still fits the screen): the place on the card from
// its centre, in plane units (xy), and how far behind the card's centre that place is (z).
vec3 helioCard(vec2 q, vec2 c, float yaw, float pitch, float k) {
    vec3 n = vec3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch));  // toward the eye, turned
    vec3 ex = normalize(cross(n, vec3(0.0, 1.0, 0.0)));
    vec3 ey = cross(ex, n);
    vec3 eye = vec3(0.0, 0.0, -kHelioEye);
    vec3 centre = vec3(c * k, kHelioEye * (k - 1.0));
    vec3 ray = vec3(q, kHelioEye);
    float facing = min(dot(ray, n), -1e-4);  // a ray that would meet the card edge-on or from behind lands far off it (cover 0), never at a NaN
    vec3 hit = eye + ray * (dot(centre - eye, n) / facing) - centre;
    return vec3(dot(hit, ex), dot(hit, ey), hit.z);
}

// The sway: a swing a bar and a slower one over two bars (both whole in the 16-bar count, so the
// wrap is seamless), never resting at the bar's start; `lag` puts a card later in the wave.
float helioSway(float lag) {
    float t = uBarCount + uBarPhase - lag;
    return sin(6.2832 * t + 0.9) + 0.4 * sin(3.1416 * t + 1.3);
}

// One card's share of screen point q: where on the picture it shows there (xy), how much of the
// pixel the card covers (z, soft over one pixel) and how lit it is there (w: the side
// turned away falls into shade, the near side a little brighter, so each card reads as turned). The card is centred at c with half size
// h and shows the picture under its cell (cellHalf, its half size on screen before the gap).
vec4 helioOnCard(vec2 q, vec2 c, vec2 h, vec2 cellHalf, float turnBy, float k, float reach, bool field) {
    vec2 sunNear = toPlane(uPegs[1].xy), sunFar = toPlane(uPegs[2].xy);
    // In a field, a card near the sun follows it at once; further off it follows the slower trail.
    vec2 sun = field ? mix(sunNear, sunFar, smoothstep(0.1, 0.9, length(sunNear - c))) : sunNear;
    vec2 to = sun - c;
    float yaw = kHelioTurnMost * turnBy * clamp(to.x / reach, -1.0, 1.0);
    float pitch = 0.75 * kHelioTurnMost * turnBy * clamp(to.y / reach, -1.0, 1.0);
    float sway = uKnob2.w * helioSway(field ? 0.35 * (c.x / uAspect + 0.5) + 0.1 * (c.y + 0.5) : 0.0);
    vec3 hit = helioCard(q, c, yaw + 0.3 * sway, pitch, k);
    vec2 on = hit.xy;
    // The sway also rocks the card about the foot of its stem, the middle of its bottom edge.
    vec2 foot = vec2(0.0, -h.y);
    vec2 at = foot + turn(on - foot, -0.16 * sway);
    vec2 edge = h - abs(at);
    float cover = clamp(min(edge.x, edge.y) * (1080.0 * uPixelScale) + 0.5, 0.0, 1.0);
    float lit = clamp(1.0 - 0.65 * hit.z / h.x, 0.35, 1.15);
    return vec4(toUV(c + at * (cellHalf / h)), cover, lit);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // Knobs 6, 8 and 9: where this pixel lands on its card (src), and how much of it a card covers
    // (onCard; off the cards is the dark they stand in). All at 0 they are skipped and src is uv,
    // the old picture.
    vec2 src = uv;
    float onCard = 1.0, cardLit = 1.0;
    int rows = uChoice2.z == 0 ? 1 : uChoice2.z == 1 ? 2 : uChoice2.z == 2 ? 3 : uChoice2.z == 3 ? 4 : uChoice2.z == 4 ? 6 : uChoice2.z == 5 ? 8 : 12;
    if (uKnob2.x > 0.0 || uKnob2.w > 0.0 || rows > 1) {
        vec2 q = toPlane(uv), halfFrame = 0.5 * vec2(uAspect, 1.0);
        if (rows == 1) {
            vec4 on = helioOnCard(q, vec2(0.0), halfFrame, halfFrame, uKnob2.x, 1.0 + 0.45 * uKnob2.x, 0.2, false);
            src = on.xy;
            onCard = on.z;
            cardLit = on.w;
        } else {
            // A turned or swaying card can reach a little past its own cell (never half a cell), so the
            // pixel's own cell and the three on its nearer sides are asked; the one covering it most shows.
            float cols = max(1.0, floor(uAspect * float(rows) + 0.5));
            vec2 cell = vec2(uAspect / cols, 1.0 / float(rows));
            vec2 inCells = (q + halfFrame) / cell, home = floor(inCells);
            vec2 side = vec2(fract(inCells.x) < 0.5 ? -1.0 : 1.0, fract(inCells.y) < 0.5 ? -1.0 : 1.0);
            onCard = 0.0;
            for (int j = 0; j <= 1; ++j)
                for (int i = 0; i <= 1; ++i) {
                    vec2 ij = home + side * vec2(i, j);
                    if (ij.x < 0.0 || ij.y < 0.0 || ij.x >= cols || ij.y >= float(rows)) continue;
                    vec2 c = (ij + 0.5) * cell - halfFrame;
                    vec4 on = helioOnCard(q, c, 0.5 * cell * kHelioGap, 0.5 * cell, 0.6 + 0.4 * uKnob2.x, 1.0, 0.22, true);
                    if (on.z > onCard) {
                        onCard = on.z;
                        src = on.xy;
                        cardLit = on.w;
                    }
                }
        }
    }
    vec2 f = uFollow.xy - 0.5;  // where the light sits, from the middle, followed slowly
    float len = length(f);
    float pull = smoothstep(0.0, kHelioReach, len);  // an eighth of the screen off the middle (at the middle of Leaning): all the lean
    vec2 dir = len > 1e-5 ? f / len : vec2(0.0);
    float shade = clamp(2.0 * uKnob.z, 0.0, 1.0);
    vec3 c;
    if (uChoice.w == 0) {
        // The plane tilted toward the light: s > 0 on the near side (read closer to the middle,
        // so it is larger), s < 0 on the far side.
        // The lean is 0 to 0.4 by knob A: the frame's edge toward the light is read that much closer
        // to the middle (larger), the far edge that much further out.
        vec2 d = src - 0.5;
        float lean = 0.4 * uKnob.x;
        float s = clamp(lean * pull * kHelioGain * dot(2.0 * d, dir), -0.85, 0.85);  // gain 1.0 and no clamping at the middle: the old maths
        vec2 at = 0.5 + d / (1.0 + s);
        c = mirrored(at);
        c *= 1.0 - 0.15 * shade * clamp(-s / max(lean, 1e-3), 0.0, 1.0);
    } else {
        // Tipped about the pin toward the brighter side; the light's height lifts it a little.
        vec2 pin = uKnob.z > 0.5 ? vec2(0.0) : vec2(0.0, -0.5);
        float a = uKnob.x * kHelioMostTip * clamp(f.x / 0.12, -1.0, 1.0);
        float grow = 1.0 + 0.1 * uKnob.x * clamp(f.y / 0.12, -1.0, 1.0);
        vec2 p = toPlane(src) - pin;
        vec2 at = toUV(pin + turn(p, a) / grow);  // a light on the right turns the frame clockwise
        c = mirrored(at);
        // The side that goes down darkens a little, as a far side.
        float side = sign(a) * toPlane(src).x / (0.5 * uAspect);
        c *= 1.0 - 0.15 * shade * clamp(side, 0.0, 1.0) * abs(a) / kHelioMostTip;
    }
    c *= onCard * cardLit;  // off the card: the dark it stands in
    // Knob 7: the sun, a warm pool of light round it with the far parts dimmed, and its glow.
    if (uKnob2.y > 0.0) {
        float sunK = uKnob2.y;
        vec2 d = toPlane(uv) - toPlane(uPegs[1].xy);
        float r2 = dot(d, d);
        c *= mix(1.0, 0.3 + 1.3 * exp(-r2 / 0.16), sunK);
        c = addLight(c, kHelioSunWarm * sunK * (2.5 * exp(-r2 / 0.0025) + 0.5 * exp(-r2 / 0.04)));
    }
    return fadeIn(base, c, uAmount);
}

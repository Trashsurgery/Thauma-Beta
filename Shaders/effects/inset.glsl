// Inset (a second picture laid over the first): one copy of the picture, scaled about a centre
// point, turned and mirrored about it, its edges fading softly to nothing, laid over the picture
// so it reads as a ghostly second image. The copy shows the picture at
// q = c + T (p - c) / scale, in screen heights so turning keeps shapes round.
// Knob A scale (half size to double, the same size at the middle). Knob B mirror: none and
// across turn one way, down and both the other, so all four stay apart while the copy spins and
// each is the plain flip when the turn is zero. Knob C spin (the effect's own clock; at zero the
// copy stands upright). Knob D centre (from the middle out towards the lower left). The fifth
// control turns the copy's hue, none at the middle, a quarter turn either way at the ends.
// Laid on by lighten, eased softly, with a little screen on top, so dark parts of the copy never
// darken the picture. How much of the copy is laid each place depends on how much it stands out:
// a colour that covers much of the frame (a flat sky, wall or pale ground) is background and is
// laid only at kInsetFloor, while rarer colours (the shapes) and the copy's own edges are laid
// whole, so the copy reads as a ghost of the picture's shapes, never a frosted pane. The share of
// the frame is counted from sixteen reads that are the same for every place, so it is one smooth
// function of the copy's colour and gives no ring, echo or outline of its own. Same size,
// upright and unmirrored, the picture comes back exactly.

const float kInsetLift = 1.2;             // the copy's lift is eased towards this as it grows
const float kInsetScreen = 1.0;           // the screen's share on top of lighten
const float kInsetScreenCap = 0.12;       // the screen's lift beyond lighten is held softly near this
const float kInsetRound = 2.75;           // the copy's outline: a rounded square in its own frame
const float kInsetFade = 0.3;             // the soft edge, a share of the way from middle to edge
const float kInsetFloor = 0.2;           // a background colour of the copy is laid at this share
const vec2 kInsetCommon = vec2(0.1, 0.4);  // the share of the frame from which a colour is background
const float kInsetLike = 15.0;            // how alike two colours must be to count together
const float kInsetNear = 0.008;           // the edge reads, screen heights round q
const vec2 kInsetEdge = vec2(0.02, 0.1);  // how sharp an edge of the copy must be to be laid at
const float kInsetEdgeShare = 0.4;        // this share
// Small fixed nudges for the sixteen counting reads so they never line up with a grid picture.
const vec2 kInsetJitter[16] = vec2[16](
    vec2(0.3, -0.6), vec2(-0.8, 0.2), vec2(0.5, 0.9), vec2(-0.1, -0.4),
    vec2(0.9, 0.4), vec2(-0.5, -0.9), vec2(0.1, 0.6), vec2(-0.7, -0.2),
    vec2(-0.3, 0.8), vec2(0.7, -0.3), vec2(-0.9, 0.5), vec2(0.4, -0.8),
    vec2(-0.6, 0.1), vec2(0.2, 0.7), vec2(0.8, -0.7), vec2(-0.2, -0.1));
const float kInsetRampTo = 0.15;          // spin knob where the turn becomes plain whole turns
const vec2 kInsetFar = vec2(-0.32, -0.17);  // the centre's far end, screen heights from the middle

// The turn for the clock's angle a: plain a once the spin knob passes kInsetRampTo; below that
// the copy turns faster past upside down than past upright, exactly upright at zero.
// Continuous through the clock's wrap (a = 0 and a whole turn give the same turn) for every g.
float insetAngle(float a, float g) {
    if (g <= 0.0) return 0.0;
    if (g >= 1.0) return a;
    return 2.0 * atan(g * sin(0.5 * a), cos(0.5 * a));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float scale = exp2(mix(-1.0, 1.0, uKnob.x));
    vec2 c = kInsetFar * uKnob.w;
    float s = clamp(uKnob.z / kInsetRampTo, 0.0, 1.0);
    float angle = insetAngle(uPhase * kTurn, 1.0 - (1.0 - s) * (1.0 - s));
    vec2 d = toPlane(uv) - c;
    // none: turn by a; across: flip x, turn by a; down: flip y, turn by -a; both: a half turn,
    // turn by -a.
    if (uChoice.y == 1) d.x = -d.x;
    else if (uChoice.y == 2) d.y = -d.y;
    else if (uChoice.y == 3) d = -d;
    vec2 qp = c + turn(d, uChoice.y >= 2 ? -angle : angle) / scale;
    vec2 q = toUV(qp);

    // The soft edge: a rounded square inside the copy's frame, faded over the outer fifth of the
    // way from its middle, so the copy's frame never reads as a panel or a straight band.
    // Outside it, nothing.
    vec2 r = abs(qp) / vec2(0.5 * uAspect, 0.5);
    float n = pow(pow(r.x, kInsetRound) + pow(r.y, kInsetRound), 1.0 / kInsetRound);
    if (n >= 1.0) return base;
    float edge = smoothstep(1.0, 1.0 - kInsetFade, n);

    // Shrunk below the picture's own size, four reads in a turned square about a screen pixel's
    // footprint keep thin lines whole at every angle instead of breaking into dashes.
    vec3 copy;
    float shrink = clamp((1.0 / scale - 1.0) * 1.5, 0.0, 1.0);
    if (shrink > 0.0) {
        vec2 px = shrink / (scale * vec2(textureSize(uPicture, 0)));
        copy = 0.25 * (texture(uPicture, q + px * vec2(0.125, 0.375)).rgb +
                       texture(uPicture, q + px * vec2(-0.375, 0.125)).rgb +
                       texture(uPicture, q + px * vec2(-0.125, -0.375)).rgb +
                       texture(uPicture, q + px * vec2(0.375, -0.125)).rgb);
    } else {
        copy = texture(uPicture, q).rgb;
    }

    // How much the copy stands out: a colour that covers much of the picture (a flat sky, wall or
    // pale ground) is background and is laid only at kInsetFloor; a rarer colour (a shape) and the
    // copy's own edges are laid whole. The share is counted over sixteen reads spread over the
    // whole frame, the same for every place, so it is one smooth function of the copy's colour
    // with no outline, ring or echo of its own; the edges come from four reads a few pixels round.
    // Each counting read sits on a texel corner so it averages four texels, steadier on grain.
    vec3 look = sqrt(max(copy, vec3(0.0)));
    vec2 size = vec2(textureSize(uPicture, 0));
    float share = 0.0;
    for (int i = 0; i < 16; ++i) {
        vec2 at = (vec2(float(i & 3), float(i >> 2)) + 0.5 + 0.3 * kInsetJitter[i]) * 0.25;
        at = floor(at * size + 0.5) / size;
        vec3 d = sqrt(max(texture(uPicture, at).rgb, vec3(0.0))) - look;
        share += exp(-dot(d, d) * kInsetLike);
    }
    share *= 1.0 / 16.0;
    vec2 nx = vec2(kInsetNear, 0.0), ny = vec2(0.0, kInsetNear);
    vec3 near = 0.25 * (sqrt(max(texture(uPicture, toUV(qp + nx)).rgb, vec3(0.0))) +
                        sqrt(max(texture(uPicture, toUV(qp - nx)).rgb, vec3(0.0))) +
                        sqrt(max(texture(uPicture, toUV(qp + ny)).rgb, vec3(0.0))) +
                        sqrt(max(texture(uPicture, toUV(qp - ny)).rgb, vec3(0.0))));
    float stand = max(1.0 - smoothstep(kInsetCommon.x, kInsetCommon.y, share), kInsetEdgeShare *
                      smoothstep(kInsetEdge.x, kInsetEdge.y, maxChannel(abs(look - near))));
    float shape = mix(kInsetFloor, 1.0, stand);

    // A copy bigger than the picture is laid lighter, so its broad sweep never pulses the frame.
    float weight = edge * shape * (1.0 - 0.35 * clamp(scale - 1.0, 0.0, 1.0));

    float hue = (uDetail - 0.5) * kTurn;  // half a turn each way, the whole wheel, since Athron's test notes (15 Nov 2026; a quarter before)
    if (abs(hue) > 1e-4) copy = turnHue(copy, hue);

    // Lighten, eased softly: the copy's lift over the picture (its brightest channel) passes
    // whole while small and is eased smoothly as it grows, keeping its colour. The easing only
    // ever grows with the lift, so a shape's soft edge never comes out brighter than the shape. A little screen on top
    // (held softly near kInsetScreenCap) lifts dark over dark like two exposures. The whole copy
    // fades as it comes to the identity (same size, upright, unmirrored: one number for the
    // whole picture), so the identity gives the picture back exactly.
    vec3 lift = max(copy - base, vec3(0.0));
    vec3 laid = base + lift / (1.0 + maxChannel(lift) / kInsetLift);
    vec3 screened = base + copy - min(base, vec3(1.0)) * copy;
    vec3 extra = max(screened - max(base, copy), vec3(0.0));
    laid += (kInsetScreen / max(scale, 1.0)) * extra / (1.0 + extra / kInsetScreenCap);
    float away = abs(log2(scale)) + 2.0 * abs(sin(0.5 * angle)) + (uChoice.y != 0 ? 1.0 : 0.0);
    vec3 result = mix(base, laid, weight * smoothstep(0.0, 0.2, away));
    return fadeIn(base, result, uAmount);
}

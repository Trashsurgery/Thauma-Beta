// Carousel (copies of the picture riding round a tilted ring): N upright cards of the picture sit
// evenly round a circle in a plane tilted towards the viewer, and the ring turns. Each card always
// faces the viewer, is sized by plain perspective (one over its distance) and dims as it goes round
// the back. Each card keeps its own age (15 Nov 2026, Athron's test notes): card 0 is live and the
// card opposite it is the oldest, the rest in step with how far round the ring they sit from card 0,
// so a card does not change its moment as it rides round.
// Every pixel visits the cards front to back, looking only at each one's rectangle (sums only, no
// reads) and stopping once the rest are hidden; it keeps the nearest two that cover it, and reads
// only what shows of those: the front one over the one behind over the background, so at most
// twelve history reads a pixel and mostly one or two. Two cards passing at the same depth share
// their overlap along an upright line that sweeps across, so a pair never swaps all at once. Each
// card has a soft edge, a thin warm rim, and casts a light soft shadow on the cards behind it, so
// overlapping cards read as separate cards. Behind the ring lies the live picture, very dark and
// soft.
// Knob A copies (2 to 24; 3, 5, 7, 9 or 12 before 15 Nov 2026), knob B tilt (a low side-on ring to a
// three-quarter view; the low end lifts as the ring fills), knob C spin (the clock: each turn of it brings
// a whole number of turns of the ring, so every card is back in its own place at the wrap and never jumps:
// one turn for four or more cards, two for three, three for two), knob D time (how much older the cards
// furthest from the live one are, none to
// three seconds, bent so its lower half stays under a second on the sharp fast ring). The fifth
// control is the ring's size against the cards: small crowds them together, large spreads them
// out, and a ring of many cards never shrinks so far that neighbours hide more than half a card.
// Knob 6 the backdrop, knob 7 the shape of the path (carouselPath). The amount fades it in.
// Thauma's own maths.
const int kCarouselCounts[13] = int[13](2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 16, 20, 24);
const float kCarouselCardH = 0.5;      // a card's half height, in ring units (half width x aspect)
const float kCarouselOldest = 3.0;     // seconds the card opposite card 0 is behind it at full time
const float kCarouselUnder = 0.15;     // the live picture behind the ring
const float kCarouselBackLight = 0.18; // a card's light at the back of the ring, the front's being 1
const float kCarouselShade = 0.45;     // how much a card's shadow darkens the card behind it
const float kCarouselTie = 0.06;       // depth over which a card's shadow comes and goes on another
const float kCarouselMeet = 0.15;      // depth gap under which two overlapping cards share the overlap

// The live picture, read over `foot` (the card's span of one screen pixel, in picture
// coordinates) so a card drawn smaller than the picture keeps thin lines whole instead of
// breaking them into dashes: one read when a pixel spans little more than a texel, a diagonal
// pair up to two and a half, four beyond (only the small cards of a crowded ring).
vec3 carouselLive(vec2 uv, vec2 foot) {
    float texels = foot.y * float(textureSize(uPicture, 0).y);
    if (texels < 1.25) return texture(uPicture, uv).rgb;
    vec2 o = 0.25 * foot;
    vec3 c = texture(uPicture, uv + o).rgb + texture(uPicture, uv - o).rgb;
    if (texels < 2.5) return 0.5 * c;
    o.y = -o.y;
    return 0.25 * (c + texture(uPicture, uv + o).rgb + texture(uPicture, uv - o).rgb);
}

// The picture `ago` seconds back: the fast ring (this frame being slice 0, read live) while it
// reaches, the slow ring beyond, crossfaded so a card going round never jumps. The slow ring
// gives its nearest slice alone (counted from when each slice was really taken), with a
// crossfade under a frame long as one hands over to the next, so a moving picture never shows
// two moments an eighth of a second apart laid over each other; and across the handover the
// fast ring is read at the very moment that slice shows, so the two never disagree either.
vec3 carouselPast(vec2 uv, vec2 foot, float ago) {
    float rate = max(uFastRate, 1.0);
    float reach = float(max(uFastSlices - 1, 1)) / rate;
    float slow = uSlowFilled > 1 ? smoothstep(0.75 * reach, 0.95 * reach, ago) : 0.0;
    vec3 s = vec3(0.0);
    float shown = ago;
    if (slow > 0.0) {
        float sRate = max(uSlowRate, 1.0);
        float at = clamp((ago - uSlowSince) * sRate, 0.0, float(max(uSlowFilled - 1, 0)));
        int i = int(floor(at));
        float w = smoothstep(0.45, 0.55, at - float(i));
        if (w < 1.0) s = historySlice(uSlow, uSlowSlices, uSlowHead, uv, i);
        if (w > 0.0) s = mix(s, historySlice(uSlow, uSlowSlices, uSlowHead, uv, i + 1), w);
        shown = mix(ago, uSlowSince + (float(i) + w) / sRate, slow);
    }
    vec3 f = vec3(0.0);
    if (slow < 1.0) {
        float at = clamp(shown * rate, 0.0, float(max(uFastFilled - 1, 0)));
        int i = int(floor(at));
        float w = at - float(i);
        f = i == 0 ? carouselLive(uv, foot) : historySlice(uFast, uFastSlices, uFastHead, uv, i);
        if (w > 0.0) f = mix(f, historySlice(uFast, uFastSlices, uFastHead, uv, i + 1), w);
    }
    return mix(f, s, slow);
}

// A card's age in seconds, fixed to the card for as long as it rides the ring (15 Nov 2026,
// Athron's test notes: the back cards played backwards or raced, because a card's age came from its
// place round the ring and changed as it travelled). Card 0 is live; the others are older by how
// many cards round from it they sit, either way, up to the full delay for the card opposite it. So
// every card plays at plain speed, and with card 0 in front the ring looks as it always did: live
// in front, older round the back. The knob bends (its square), so its lower half, up to about three
// quarters of a second for the oldest card, stays on the sharp fast ring.
float carouselAge(float id, int count) {
    float j = mod(id, float(count));
    float apart = min(j, float(count) - j);
    return apart / float(max(count / 2, 1)) * uKnob.w * uKnob.w * kCarouselOldest;
}

// Shape (knob 7, knobs set A, 15 Nov 2026): the path the cards ride, from a card's place round the
// ring (cos, sin of its angle from the front): across, toward the viewer (in the ring's plane) and
// up off the plane, in ring units. 0 a square, 1 a wide shallow oval, 2 the ring (never asked for
// here: the ring keeps its old sums to the bit), 3 a figure eight lying front to back (the cards
// cross in the middle), 4 the ring riding up and down three times round, like a switchback. In each
// the depth falls the same way as the angle grows either side of the front, so the cards are still
// visited front to back.
vec3 carouselPath(vec2 place, int shape) {
    float c = place.x, s = place.y;
    if (shape == 0) {
        float m = max(abs(c), abs(s));
        return vec3(0.85 * s / m, 0.85 * c / m, 0.0);
    }
    if (shape == 1) return vec3(1.35 * s, 0.6 * c, 0.0);
    if (shape == 3) return vec3(1.8 * s * c, c, 0.0);
    return vec3(s, c, 0.3 * (3.0 * s - 4.0 * s * s * s));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    // Since Athron's test notes (15 Nov 2026; look format 19 moves old looks): 2 to 24 copies (3, 5, 7, 9
    // or 12 before), the tilt from edge-on to straight down (old 14 to 45 degrees in the middle half of
    // the knob), and the ring from 0.6 to 4 (old 1.15 to 2.2 in the middle half). More copies cost more.
    int count = kCarouselCounts[clamp(uChoice.x, 0, 12)];
    float tiltOld = clamp((uKnob.y - 0.3) / 0.5, 0.0, 1.0);
    float ringOld = clamp((uDetail - 0.25) / 0.5, 0.0, 1.0);
    // The low end lifts as the ring fills, so a crowded ring still shows a band of every card
    // round the back instead of a stack of card tops.
    float lowTilt = mix(14.0, 28.0, clamp(float(count - 3) / 9.0, 0.0, 1.0));
    float tiltDeg = uKnob.y < 0.3 ? lowTilt * uKnob.y / 0.3 : (uKnob.y > 0.8 ? mix(45.0, 90.0, (uKnob.y - 0.8) / 0.2) : mix(lowTilt, 45.0, tiltOld));
    float tilt = radians(tiltDeg);
    float sinT = sin(tilt), cosT = cos(tilt);
    float hh = kCarouselCardH, hw = kCarouselCardH * uAspect;
    // The ring, in card half heights x 2: never narrower than a card and a third, and wide enough
    // that neighbours at the front hide at most half of each other.
    float crowd = 0.5 * hw / sin(kHalfTurn / float(count));
    float ring = uDetail < 0.25 ? mix(0.6, 1.15, uDetail / 0.25) : (uDetail > 0.75 ? mix(2.2, 4.0, (uDetail - 0.75) / 0.25) : mix(1.15, 2.2, ringOld));
    float radius = max(ring, crowd * mix(1.0, 1.35, ringOld));
    // The camera's distance to the ring's middle: nearer as the ring tips up, so the steep view
    // keeps a strong front-to-back size change and reads as a ring seen from above, not a dial.
    float cam = (2.2 + 1.3 * radius) * mix(1.0, 0.82, tiltOld);
    // Fit the ring to the screen: its widest (the cards at the sides, a little forward) and its
    // tallest (the front card's foot to the back card's or a side card's top).
    float zFront = cam - radius * cosT, zBack = cam + radius * cosT;
    float wide = (radius + hw) / (cam - 0.35 * radius * cosT);
    float top = max((radius * sinT + hh) / zBack, hh / cam);
    float foot = (radius * sinT + hh) / zFront;
    float focal = min(0.94 / (top + foot), 0.47 * uAspect / wide);
    float lift = 0.5 * (foot - top) * focal;           // centres the ring up and down
    int shape = uChoice2.y;
    if (shape != 2) {
        // The fit again for the path's own reach: across (and how far forward that widest place
        // sits), toward the viewer, and up and down off the plane.
        float across = shape == 0 ? 0.85 : (shape == 1 ? 1.35 : (shape == 3 ? 0.9 : 1.0));
        float forward = shape == 0 ? 0.85 : (shape == 1 ? 0.21 : (shape == 3 ? 0.71 : 0.35));
        float deep = shape == 0 ? 0.85 : (shape == 1 ? 0.6 : 1.0);
        float rise = shape == 4 ? 0.3 * radius * cosT : 0.0;
        zFront = cam - radius * deep * cosT;
        zBack = cam + radius * deep * cosT;
        wide = (radius * across + hw) / (cam - forward * radius * cosT);
        top = max((radius * deep * sinT + rise + hh) / zBack, (rise + hh) / cam);
        foot = (radius * deep * sinT + rise + hh) / zFront;
        focal = min(0.94 / (top + foot), 0.47 * uAspect / wide);
        lift = 0.5 * (foot - top) * focal;
    }

    vec2 p = toPlane(uv);
    float px = 1.0 / float(textureSize(uPicture, 0).y);  // one screen pixel, in screen heights
    // Whole turns of the ring a turn of the clock (three for two cards, two for three, else one), so each card is
    // back on its own place, carrying its own age, when the clock wraps.
    float places = float(count) * max(1.0, floor(5.0 / float(count) + 0.5));
    float spin = kTurn * fract(uPhase) * places / float(count);
    float step = kTurn / float(count);
    // The cards are visited front to back: the one in the front slot (`lead` round from the
    // front, within half a step), then its neighbours either way in turn, the nearer side first.
    // Going outward each way keeps their places in order of depth, so nothing needs sorting.
    float lead = mod(spin + 0.5 * step, step) - 0.5 * step;
    float side = lead < 0.0 ? 1.0 : -1.0;
    vec2 turnStep = vec2(cos(step), side * sin(step));  // a step round, to the nearer side first
    vec2 near = vec2(cos(lead), sin(lead)), far = near;
    // Which card each is: card j sits at spin + j steps round, so a step to the nearer side is the
    // next card that way.
    float idFront = mod(floor((lead - spin) / step + 0.5), float(count));
    float idNear = idFront, idFar = idFront;

    // The nearest two cards covering this pixel: depth, coverage, place round the ring (cos, sin),
    // middle and half height on the screen, place in the picture, rim and shadow on it. Cards
    // further back keep only their coverage (cC). A card's shadow falls on the cards behind it,
    // which come later, so the strongest shadow so far is kept (the last card's apart, which
    // fades in over a small depth gap, so a pair passing at one depth never pops).
    float zA = 1e9, zB = 1e9, cA = 0.0, cB = 0.0, cC = 0.0, sA = 1.0, sB = 1.0, rimA = 0.0, rimB = 0.0;
    float shadeA = 0.0, shadeB = 0.0, shadeOld = 0.0, shadeLast = 0.0, zLast = 0.0;
    vec2 aA = vec2(1.0, 0.0), aB = vec2(1.0, 0.0), mA = vec2(0.0), mB = vec2(0.0);
    vec2 qA = vec2(0.5), qB = vec2(0.5);
    float idA = 0.0, idB = 0.0;
    for (int k = 0; k < 24; ++k) {
        if (k >= count) break;
        vec2 here = near;
        float id = idFront;
        if (k > 0 && (k & 1) == 1) {
            near = vec2(near.x * turnStep.x - near.y * turnStep.y, near.x * turnStep.y + near.y * turnStep.x);
            here = near;
            idNear += side;
            id = idNear;
        } else if (k > 0) {
            far = vec2(far.x * turnStep.x + far.y * turnStep.y, far.y * turnStep.x - far.x * turnStep.y);
            here = far;
            idFar -= side;
            id = idFar;
        }
        vec3 path = shape == 2 ? vec3(0.0) : carouselPath(here, shape);
        float z = shape == 2 ? cam - radius * here.x * cosT : cam - radius * path.y * cosT;
        // Everything further back is hidden once the nearest card covers the pixel wholly and
        // no card at about its depth shares it, or the nearest two both cover it wholly.
        if (cA >= 1.0 && (cB >= 1.0 || min(zB, z) - zA > 0.5 * kCarouselMeet)) break;
        float s = focal / z;                           // perspective: one over the distance
        vec2 centre = shape == 2 ? vec2(radius * here.y, lift / s - radius * here.x * sinT) * s
                                 : vec2(radius * path.x, lift / s - radius * path.y * sinT + radius * path.z * cosT) * s;
        vec2 size = s * vec2(hw, hh);
        // The shadows already cast on this card, and this card's own shadow on the ones behind
        // it and on any card in hand that is a hair further back: the card's shape a little
        // down and to the right, soft.
        float shade = max(shadeOld, shadeLast * smoothstep(0.0, kCarouselTie, z - zLast));
        vec2 off = abs(p - centre - vec2(0.03, -0.05) * s * hh) - size;
        float soft = 0.07 * s * hh;
        float sh = 1.0 - smoothstep(-soft, soft, max(off.x, off.y));
        shadeA = max(shadeA, sh * smoothstep(0.0, kCarouselTie, zA - z));
        shadeB = max(shadeB, sh * smoothstep(0.0, kCarouselTie, zB - z));
        shadeOld = max(shadeOld, shadeLast);
        shadeLast = sh; zLast = z;
        vec2 d = (p - centre) / size;                  // -1..1 across the card
        // Distance inside the edge in screen pixels, feathered over two pixels.
        vec2 inside = (1.0 - abs(d)) * size / px;
        float edge = min(inside.x, inside.y);
        if (edge <= -1.0) continue;
        float cover = smoothstep(-1.0, 1.0, edge);
        if (z >= zB) { cC = max(cC, cover); continue; }
        // The rim: a warm line about one hundredth of the card's height wide, at least a pixel.
        float rimW = max(0.012 * s * hh / px, 1.0);
        float rim = 1.0 - smoothstep(rimW, rimW + 1.5, edge);
        vec2 q = 0.5 + 0.5 * d;
        cC = max(cC, cB);
        if (z < zA) {
            zB = zA; cB = cA; sB = sA; rimB = rimA; aB = aA; mB = mA; qB = qA; shadeB = shadeA; idB = idA;
            zA = z; cA = cover; sA = s; rimA = rim; aA = here; mA = centre; qA = q; shadeA = shade; idA = id;
        } else {
            zB = z; cB = cover; sB = s; rimB = rim; aB = here; mB = centre; qB = q; shadeB = shade; idB = id;
        }
    }
    // A card's age is its own (carouselAge), and its light falls towards the back (a little faster
    // than its depth, so the sides are already dimmed). One screen pixel spans `f` of its picture.
    float ageA = carouselAge(idA, count);
    float ageB = carouselAge(idB, count);
    float litA = mix(1.0, kCarouselBackLight, pow(max(0.5 - 0.5 * aA.x, 0.0), 0.75));
    float litB = mix(1.0, kCarouselBackLight, pow(max(0.5 - 0.5 * aB.x, 0.0), 0.75));
    vec2 fA = px / (2.0 * sA * vec2(hw, hh)), fB = px / (2.0 * sB * vec2(hw, hh));
    float sizeA = sA * hh;

    // Two cards passing at almost the same depth (a pair either side of the front or the back,
    // which then sit side by side at one height) share their overlap: each keeps the side towards
    // its own middle, split on an upright line that sweeps across as one comes in front, so the
    // pair never swaps all at once. A depth gap of a quarter of kCarouselMeet already moves the
    // line a card's width past their halfway, so the nearer card covers it all. The split is
    // drawn like an edge of card A: its rim on A's side, A's shadow on B's.
    float front = 1.0, seamRim = 0.0, seamShade = 0.0;
    if (cA > 0.0 && cB > 0.0) {
        float towardB = mB.x >= mA.x ? 1.0 : -1.0;
        float u = (p.x - 0.5 * (mA.x + mB.x)) * towardB;   // across from halfway, + towards B
        float split = 4.0 * (zB - zA) / kCarouselMeet * sizeA * uAspect;
        float gap = (split - u) / px;                       // pixels from the split, + on A's side
        front = clamp(gap / 1.5 + 0.5, 0.0, 1.0);
        float rimW = max(0.012 * sizeA / px, 1.0);
        seamRim = 1.0 - smoothstep(rimW, rimW + 1.5, gap);
        seamShade = 1.0 - smoothstep(0.0, 0.1 * sizeA / px + 1.0, -gap);
    }
    float wA = cA * front;
    // Where the soft edges of the nearest two cross over a third card, card B's edge stands in
    // for it, so the crossing never falls through to the dark background.
    float wB = 1.0 - (1.0 - cB) * (1.0 - cC);

    // Only what shows is read: the background where the cards leave any of it, card B where card
    // A does not cover it all, card A where it shows.
    vec3 result = vec3(0.0);
    if ((1.0 - wA) * (1.0 - wB) > 0.003) {
        // The background: the live picture very dark and soft (two reads of the fast ring's
        // newest slice, at half size, half a texel either way on a slant: closer than a texel,
        // so together they make one smooth blur a few pixels wide, never a doubled line).
        vec3 back = base;
        if (uFastFilled > 0) {
            vec2 o = 0.5 / vec2(textureSize(uFast, 0).xy);
            back = 0.5 * (historySlice(uFast, uFastSlices, uFastHead, uv + o, 0) +
                          historySlice(uFast, uFastSlices, uFastHead, uv - o, 0));
        }
        // Knob 6 Backdrop (effect upgrades train F, 13 Nov 2026): how bright the soft live picture
        // behind the ring is: black at the left, the old dim in the middle, the whole picture at the right.
        float under = uKnob2.x < 0.5 ? kCarouselUnder * uKnob2.x * 2.0 : mix(kCarouselUnder, 1.0, (uKnob2.x - 0.5) * 2.0);
        result = back * under;
    }
    vec3 rimColour = vec3(1.0, 0.84, 0.58);  // warm, so each card stands out from the next
    if (wA < 1.0 && wB > 0.0) {
        vec3 c = carouselPast(qB, fB, ageB);
        c = mix(c, rimColour * max(1.3 * lum(c), 0.6), 0.6 * rimB);
        c *= litB * (1.0 - kCarouselShade * max(shadeB, seamShade));
        result = mix(result, c, wB);
    }
    if (wA > 0.0) {
        vec3 c = carouselPast(qA, fA, ageA);
        c = mix(c, rimColour * max(1.3 * lum(c), 0.6), 0.6 * max(rimA, seamRim));
        c *= litA * (1.0 - kCarouselShade * shadeA);
        result = mix(result, c, wA);
    }
    return fadeIn(base, result, uAmount);
}

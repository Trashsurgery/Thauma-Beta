// Gunge (rebuilt 15 Nov 2026, Athron's "Rebuild"; deep rework 16 Nov 2026, real and clay): on the
// bar a heavy dollop of goo is dumped in from one edge. It lands with a jelly wobble, oozes on,
// grows teardrop drips along its front that stretch, neck and let go, carries air bubbles rising
// slowly through it, then slides off the frame leaving a wet smear, ready for the next dump.
// Real goo: the picture is seen through it, bent like a lens, softened where it is deep and murky
// (light scatters inside goo), tinted where it is thick, glowing in its own colour where it is
// thin, each drop showing a small upside-down picture, with a sharp highlight and a window-shaped
// sheen, dark rims, and a soft coloured shadow just past its edge.
// Clay: the same goo made of plasticine worked by hand, lit as a soft solid with a drop shadow:
// finger presses and drags laid over one another, parts of prints, faint streaks of colour, a
// broad waxy sheen. It moves as smoothly as the real goo: only the look is clay animation's,
// never its held frames (Athron, 16 Nov).
// It is an effect, not a layer: real goo has no picture of its own, and clay takes its colour from
// the picture under it as Murk goes down.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A pour: uKnob.x, a lip of goo along the edge with drips hanging off it, to the whole frame.
// Knob B thick: uKnob.y, runny thin goo that drips fast, to deep heavy gloop that bends hard and drips slowly.
// Knob C fingers (shown "drips"): uKnob.z, a few short drips, to many long drips that stretch and fall.
// Knob D every: uChoice.w, a dump every 1, 2 or 4 bars (at least 2 s apart).
// The fifth control, Murk: uDetail, clear goo you see straight through, to thick cloudy goo; in
// clay, clay in the picture's own colours, to clay all in the Colour knob's colour.
// Knob 6 colour: uKnob2.x, the goo's colour all round the colour circle from red; lime (0.25) at the start.
// Knob 7 wobble: uKnob2.y, goo that lands dead, to jelly that bounces on landing and shivers on each beat.
// Knob 8 bubbles: uKnob2.z, none, to many air bubbles caught in the goo, rising slowly.
// Knob 9 fall: uKnob2.w, which way the goo falls, all the way round; down at the start.
// Knob 10 style: uKnob3.x, real goo (0, the start), to goo made of clay.
// Knob 11 texture: uKnob3.y, smooth clean goo (0, the start), to gunge full of flecks, streaks and a
// wrinkled skin; in clay, sponge-smoothed clay to clay pressed, dragged and printed all over by hand.
// Knob 12 stretch: uKnob3.z, goo that slides off clean (0, the start), to goo that clings and
// stretches into a thin sheet that tears into holes and a web of strands as it goes.
// Knobs 10 to 12 at 0 are the calm settings; strobe lines also play them at the top.
// It follows the bar and has no clock of its own. A few reads a pixel, up to 9 on the goo half way.
// Thauma's own maths.

// The dump, worked out once a pixel in runEffect: in the goo's own frame x runs across and depth
// runs down from the edge it pours in at.
float gT;      // seconds since this dump
float gTop;    // the pouring edge, in the goo's frame
float gSlide;  // how far the whole mass has slid towards the far edge
float gDepth;  // how far the front lands
float gLand;   // seconds the dump takes to land
float gCreep;  // how fast the front oozes on once landed, frame heights a second
float gCell;   // how wide one drip's column is
float gEdge;   // how wide the rounded rim of the goo is
float gJig;    // the jelly wobble now, -1..1 times the Wobble knob
float gSliding;  // 0 until the mass starts sliding off, 1 as it leaves
float gSeed;   // this dump's own shape
int gPour;     // which dump this is
float gStyle;    // knob 10, 0 real .. 1 clay
float gTex;      // knob 11
float gStretch;  // knob 12
// Set by the last gungeHeight call: how much of this spot is a drip or drop (not the sheet), and
// that drip's round end (centre in the goo's frame, radius), for the drop's lens.
float gDripW;
vec3 gDripEnd;
float gD;  // and how far it was outside the mass's edge (negative inside)

float gungeSmin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// The dump's tongues at x, about -1..1: a heavy liquid running down never keeps a straight front.
// It breaks into lobes that run on at their own pace (the front's fingering), a few big ones and
// smaller ones on them, different every dump.
float gungeLobes(float x) {
    return 0.45 * sin(2.3 * x + gSeed) + 0.35 * (2.0 * softNoise(vec2(3.1 * x, gSeed), 0x4755D1u) - 1.0) + 0.2 * sin(9.7 * x + 0.9 * gSeed);
}

// How far down the front is at x: it falls faster and faster, lands with a splat that wobbles,
// then keeps oozing on, its tongues pulling ahead as it goes and its lip lumpy, more so with more
// drips.
// `lobe` is gungeLobes(x), worked out once by the caller.
float gungeFrontL(float x, float lobe) {
    float land = clamp(gT / gLand, 0.0, 1.0);
    float tl = max(gT - gLand, 0.0);
    float f = gDepth * land * land + gCreep * tl + gDepth * 0.1 * gJig * land;
    f *= max(0.12, 1.0 + (0.38 + 0.25 * uKnob.z) * lobe * (0.6 + 0.4 * land));
    float rag = 0.55 * sin(7.0 * x + gSeed) + 0.3 * sin(17.0 * x + 2.3 * gSeed) + 0.15 * sin(31.0 * x + 0.7 * gSeed);
    return f + (0.01 + 0.02 * uKnob.z) * min(1.0, 6.0 * gDepth) * rag * land;
}
float gungeFront(float x) { return gungeFrontL(x, gungeLobes(x)); }

// The drip in this column (q = across, depth below the mass's own top): how far q is from its
// edge, negative inside. Drips gather where the front's tongues hang lowest, each its own width,
// from a bead to a thick rope. A drip sags out of the lip as a broad bulge, stretches into a rope
// that thins as it gets longer (a thick liquid thins slowly, so it stays a rope, never a thread),
// swells into a long heavy end, lets go as a falling drop drawn out behind into a tail (once a
// dump), then what is left springs back and regrows a little. `sheet` is the sheet's own
// distance: deep inside the sheet the drip is not worked out. `end` gets the round end's centre
// and radius.
float gungeDripIn(vec2 q, float ci, out vec3 end) {
    end = vec3(0.0, -10.0, 0.0);
    ivec2 c = ivec2(int(ci), gPour);
    float drips = uKnob.z;
    float r1 = cellRandom(c, 0x47550Au), r2 = cellRandom(c, 0x47550Bu), r3 = cellRandom(c, 0x47550Cu), r4 = cellRandom(c, 0x47550Du);
    float xc = (ci + 0.5 + 0.5 * (r2 - 0.5)) * gCell;
    if (r1 > 0.1 + 0.75 * drips) return 1.0;  // no drip here at all (before the tongue is worked out: speed)
    float lobe = gungeLobes(xc);
    if (r1 > (0.1 + 0.75 * drips) * smoothstep(-0.7, 0.4, lobe)) return 1.0;  // drips hang off the tongues
    float top = gungeFrontL(xc, lobe);
    // Inside the sheet the sheet decides. Far enough up that the drip's rounded top (below) is
    // already well outside where the cut falls, so it never shows as a straight edge (a reader's catch).
    if (q.y < top - 0.19) return 1.0;
    float size = 0.45 + 0.9 * r4 * r4;                                       // a few big ones, many small
    float bulb = gCell * 0.2 * size;
    float v = (0.05 + 0.15 * r3) * (0.3 + drips) * mix(1.8, 0.45, uKnob.y);  // runny goo stretches faster
    float most = (0.06 + 0.25 * r4) * (0.35 + drips) * (0.7 + 0.5 * size);   // how long it gets before it lets go
    float td = max(gT - gLand * (1.0 + 0.6 * r2) - 0.1, 0.0);
    float hang = v * pow(td, 1.3);
    float tLet = pow(most / v, 1.0 / 1.3);
    // It sways a little as it hangs, more the longer it is.
    float dx = q.x - xc - 0.012 * size * sin(3.0 * td + 6.0 * r2) * min(1.0, hang / 0.1);
    float d = 1.0;
    if (td > tLet) {
        float tf = td - tLet;
        float yd = top + most + 0.6 * v * tf + 1.6 * tf * tf;  // the drop falls under its own weight
        float rd = bulb * clamp(most / (1.6 * bulb), 0.45, 1.0);
        // A falling drop is drawn out: rounder below, a tail behind that thins and goes. Round
        // all through (no ridge down its middle): its "distance" curves like a bead's own surface.
        vec2 o = vec2(dx, q.y - yd);
        vec2 oe = vec2(o.x, o.y / (o.y < 0.0 ? 1.8 : 1.1));
        d = (dot(oe, oe) - rd * rd) / (2.0 * rd);
        float tailLen = rd * 3.0 * exp(-3.0 * tf);
        float tk = clamp(-o.y / max(tailLen, 1e-4), 0.0, 1.0);
        float tw = max(rd * 0.5 * (1.0 - tk), 1e-4);
        vec2 ot = vec2(o.x, o.y + tk * tailLen);
        d = gungeSmin(d, (dot(ot, ot) - tw * tw) / (2.0 * tw), 0.3 * rd);
        end = vec3(xc, yd, rd);
        hang = min(most * (0.35 + 0.15 * exp(-5.0 * tf) * cos(20.0 * tf)) + 0.4 * v * pow(tf, 1.3), 0.95 * most);
    }
    // The hanging drip: a broad sag out of the lip, a rope that thins as it lengthens, a heavy end.
    float grown = min(1.0, hang / (0.5 * bulb + 1e-4));
    float bR = bulb * clamp(hang / (1.6 * bulb), 0.45, 1.0) * grown;  // nothing before it starts
    float y0 = top - 0.06, y1 = top + hang;
    float k = clamp((q.y - y0) / max(y1 - y0, 1e-4), 0.0, 1.0);
    float thinning = mix(0.75, 0.42, clamp(hang / max(most, 1e-4), 0.0, 1.0));
    // Its width all down it: a wide soft sag where it leaves the lip that narrows smoothly into the
    // rope (no straight cone), a slow wave along it. Round across, so it shines like a rope, not a
    // ridge.
    float sag = 1.0 - smoothstep(0.0, 0.6, k);
    float w = max(bR * (thinning + (2.1 - thinning) * sag * sag) * (1.0 + 0.12 * sin(k * 9.0 + 6.0 * r3)) * grown, 1e-4);
    float above = max(y0 - q.y, 0.0);  // above the lip the rope ends in a round top, not a flat cut
    float neck = max((dx * dx + above * above - w * w) / (2.0 * w), q.y - y1);
    vec2 to = vec2(dx, q.y - y1 + 0.35 * bR);
    to.y /= to.y < 0.0 ? 1.5 : 1.0;  // the end hangs heavy: long above, round below
    float tip = (dot(to, to) - bR * bR) / (2.0 * max(bR, 1e-4));
    float hangD = gungeSmin(neck, tip, 0.5 * bR + 1e-4);
    if (hangD < d) end = vec3(xc, y1 - 0.35 * bR, bR);
    return min(d, hangD);
}
// A big drip's sag and its join reach past its own column, so the nearer next column's drip is
// worked out too: no seam down a column's edge.
float gungeDrip(vec2 q, float sheet, out vec3 end) {
    end = vec3(0.0, -10.0, 0.0);
    if (sheet < -0.06) return 1.0;
    float k = q.x / gCell, ci = floor(k);
    vec3 e2;
    float d = gungeDripIn(q, ci, end);
    float d2 = gungeDripIn(q, ci + (k - ci < 0.5 ? -1.0 : 1.0), e2);
    if (d2 < d) end = e2;
    return min(d, d2);
}

// How far the goo's back clings behind as it slides off at x: some columns hang on in long tails.
float gungeTail(float x, float sliding) {
    float w = 0.5 + 0.3 * sin(5.0 * x + 1.7 * gSeed) + 0.2 * sin(13.0 * x + 0.4 * gSeed);
    return sliding * (0.08 + 0.3 * uKnob.z) * w * w;
}

// Stretch (knob 12): as the mass slides off, its back clings to the edge it came from and the goo
// between stretches into a thin sheet. The sheet tears at its weak spots (holes grow from them,
// each with a thick rounded rim, stretched along the pull), the holes join into a web of strands,
// and the last strands let go before the next dump. A gentle Stretch clings a little and tears
// fast; a strong one stretches all the way back to the edge and hangs on in a lacy web.
// q is the mass's own frame (depth below its top), `back` its back edge. 0 where no sheet is.
float gungeSheet(vec2 q, float back) {
    if (gStretch <= 0.0 || gSliding <= 0.0 || q.y >= back + gEdge) return 0.0;  // runs on under the mass, so no seam
    float reach = (back + gSlide) * gStretch;  // how far back towards the edge it clings
    float from = max(back - q.y, 0.0);         // how far behind the mass's back this spot is
    if (from > reach) return 0.0;
    float life = clamp(gSliding / (0.25 + 0.75 * gStretch), 0.0, 1.0);  // gentle Stretch tears sooner
    // The weak spots: two sizes of noise, stretched along the pull and moving with the goo.
    vec2 w = vec2(q.x * 9.0, (q.y + 0.6 * gSlide) * 3.0);
    float n = 0.8 * softNoise(w + gSeed, 0x475580u) + 0.2 * softNoise(2.7 * w, 0x475581u);
    float tear = mix(0.12, 1.02, life * life) + 0.25 * smoothstep(0.6 * reach, reach, from);  // thin far end tears first
    float rim = (n - tear) / 0.07;  // how far inside the goo, in rim widths
    if (rim <= 0.0) return 0.0;
    float thin = mix(0.32, 0.12, life) * (1.0 - 0.5 * from / max(reach, 1e-3));
    float bead = 0.35 * exp(-(rim - 0.6) * (rim - 0.6) * 2.5);  // the rounded rim each hole gathers
    // It fades out over the edge band where it runs on under the mass, so no line shows there
    // (a reader's catch: a beaded rim stood higher than the body's edge).
    return min(1.0, rim * 2.0) * (thin + bead) * smoothstep(reach, 0.85 * reach, from) * smoothstep(back + gEdge, back, q.y);
}

// How thick the goo is at s (the goo's frame, 0 none to about 1): a rounded rim, lumps that ride
// the sheet, drift on and sway with the wobble. Sets gDripW, gDripEnd and gD.
float gungeHeight(vec2 s) {
    vec2 q = vec2(s.x, gTop - s.y - gSlide);
    float back = -0.04 - gungeTail(q.x, gSliding);
    float lobe = gungeLobes(q.x);
    float F = gungeFrontL(q.x, lobe);
    float sheet = max(q.y - F, back - q.y);
    vec3 end;
    float drip = gungeDrip(q, sheet, end);
    float d = gungeSmin(sheet, drip, min(0.045, 0.4 * gCell));  // drips flow out of the lip, never stuck on
    gDripW = smoothstep(0.004, -0.004, drip - sheet);
    gDripEnd = end;
    // Clay: the outline wavers a hair, as a hand-made model's does.
    d += gStyle * 0.0035 * (sin(23.0 * q.x) * sin(19.0 * q.y) + 0.5 * sin(41.0 * q.x - 37.0 * q.y));
    gD = d;
    float x = clamp(-d / gEdge, 0.0, 1.0);
    float h = x * (2.0 - x);
    float m = gungeSheet(q, back);
    if (h <= 0.0 && m <= 0.0) return 0.0;
    float thick = uKnob.y;
    // Its body is no slab: like any heavy liquid running down, it piles into a thick rounded head
    // just behind its front and leaves a thinner sheet behind it; its tongues run thicker than the
    // gaps between them; and it sags in soft folds across the flow (more in clay). Drips keep
    // their own round rope.
    float behind = F - q.y;
    float headAt = 0.04 + 0.05 * thick, headW = 0.035 + 0.04 * thick;
    float head = exp(-(behind - headAt) * (behind - headAt) / (headW * headW));
    float body = (0.6 + 0.15 * thick) * (0.85 + 0.2 * lobe) + 0.45 * head;
    float folds = sin(behind * mix(30.0, 22.0, thick) + 3.0 * softNoise(vec2(q.x * 3.0, behind * 2.0), 0x4755D0u));
    body += mix(0.025, 0.12, gStyle) * folds * smoothstep(0.02, 0.12, behind) * smoothstep(0.6, 0.15, behind);
    h *= mix(min(body, 1.15), 1.0, gDripW);
    // Lumps. Real goo is pulled smooth by its own surface (big soft swells, Texture makes it
    // lumpy); clay keeps the palm's lumps, bigger and deeper.
    float lumpScale = mix(mix(3.2, 1.8, thick), mix(4.5, 2.6, thick), gStyle);
    float lumpy = mix(0.22 + 0.12 * thick + 0.35 * gTex, 0.45 + 0.15 * thick + 0.15 * gTex, gStyle);
    vec2 l = vec2(s.x + 0.035 * gJig * sin(9.0 * q.y + 3.0 * gT), q.y - 0.04 * gT) * lumpScale;
    float n = 0.65 * softNoise(l, 0x47554Fu) + mix(0.35, 0.2, gStyle) * softNoise(2.3 * l + 7.1, 0x475550u);
    h *= 1.0 - lumpy * (1.0 - n);
    return max(h, m);
}

// An air bubble caught in the goo at s, rising slowly and drawn out along the flow: its outward
// direction (xy) and how much of it is here (z), 0 outside any bubble.
vec3 gungeBubble(vec2 s, float h) {
    float many = uKnob2.z;
    if (many <= 0.0 || h < 0.35) return vec3(0.0);
    const float size = 0.11;
    vec2 q = vec2(s.x, gTop - s.y - gSlide + 0.03 * gT) / size;
    vec2 ci = floor(q);
    ivec2 c = ivec2(ci) + ivec2(0, 977 * gPour);
    if (cellRandom(c, 0x475560u) > 0.6 * many) return vec3(0.0);
    float rad = 0.12 + 0.28 * cellRandom(c, 0x475561u);
    vec2 centre = ci + 0.5 + (0.5 - rad - 0.02) * (vec2(cellRandom(c, 0x475562u), cellRandom(c, 0x475563u)) * 2.0 - 1.0);
    vec2 off = (q - centre) / rad;
    off.y *= mix(1.25, 1.0, gStyle);  // real goo draws its bubbles out along the flow a little
    float r = length(off);
    if (r >= 1.0) return vec3(0.0);
    return vec3(off.x, -off.y, smoothstep(0.35, 0.75, h));  // turned into the goo's frame (y up)
}

// Clay worked by hand (Style, more with Texture), in the mass's own frame so it rides the goo. No
// mark stands alone: the whole surface is finger-pad presses laid over one another, as kneaded
// plasticine is. Each press is a wide shallow dish tilted its own way with a low soft heap of
// pushed-up clay round it; some were pressed straight down and keep part of the print's fine
// ridges, some were dragged and leave a long burnished stroke with fine drag lines along it.
// Height change (x, about -1..1) ; sets gClayGloss (how rubbed-smooth this spot is, 0..1) and
// gClayRidge (the slope of the print's and drag's fine ridges, in qm's frame, worked out with them:
// they are too fine to take their slope from the next pixel).
float gClayGloss;
vec2 gClayRidge;
float gClayFine;  // the ridges' own part of the height
const float kGungePad = 0.13;  // one finger pad, in frame heights: the goo is seen close, like a model on a set
float gungeClay(vec2 qm) {
    vec2 q = qm / kGungePad;
    vec2 wob = q.yx * vec2(2.3, 1.9) + gSeed;
    mat2 dq = mat2(1.0, 0.16 * 1.9 * cos(wob.y), 0.16 * 2.3 * cos(wob.x), 1.0);  // how q below moves with q here (columns: per x, per y)
    q += 0.16 * sin(wob);  // no two presses the same shape
    vec2 c0 = floor(q - 0.5);  // the four presses that can reach this spot (none reaches past 0.75 of a cell)
    float hgt = 0.0, ridge = 0.0, wr = 0.0, gloss = 0.0, cover = 0.0;
    vec2 ridgeD = vec2(0.0);
    for (int k = 0; k < 4; ++k) {
        vec2 cell = c0 + vec2(k & 1, k >> 1);
        ivec2 c = ivec2(cell) + ivec2(0, 613 * gPour);
        float r1 = cellRandom(c, 0x475590u), r2 = cellRandom(c, 0x475591u), r3 = cellRandom(c, 0x475592u), r4 = cellRandom(c, 0x475593u);
        vec2 o = turn(q - cell - 0.5 - 0.5 * (vec2(r1, r2) - 0.5), kTurn * r3);
        bool drag = r4 < 0.5;
        vec2 e = o / ((drag ? vec2(0.74, 0.36) : vec2(0.62, 0.5)) * (0.82 + 0.18 * fract(r2 * 9.1)));  // no two the same size
        float d2 = dot(e, e);
        if (d2 >= 1.0) continue;
        float d = sqrt(d2);
        float w = (1.0 - d2) * (1.0 - d2);
        float deep = fract(r4 * 7.3);
        deep = 0.2 + 0.8 * deep * deep;  // most presses are light, a few deep
        // The dish: flat in the middle, a soft wall, a low heap of pushed-up clay just outside it.
        // A finger goes in at a slant: a clear ledge on the side it pushed to, with a low heap of
        // pushed-up clay past it, and no edge at all on the side it came from.
        float side = 0.5 + 0.5 * o.x / sqrt(dot(o, o) + 0.03);
        float wall = smoothstep(0.95, mix(0.15, mix(0.3, 0.72, gTex * gTex * deep), side), d);  // crisp only for a hard press in well-worked clay
        float t = smoothstep(0.6, 1.0, d);
        float heap = 4.0 * t * (1.0 - t) * side * side;
        hgt += deep * (-0.6 * wall * (0.3 + 0.7 * side) + 0.2 * heap) + 1.2 * w * dot(o, vec2(r1 - 0.5, r2 - 0.5));  // and each press tilts its own way
        // What the skin left: a print's ridges round a core off to one side (part of it only), or
        // the fine lines of a drag.
        // (With each, its slope along o, from the fast waves only: the slow fades barely tilt it.)
        float line, fade;
        vec2 lineD;
        if (drag) {
            float wa = 0.02 * sin(o.x * 9.0 + 6.0 * r1);
            float A = (o.y + wa) * 170.0, B = o.y * 97.0 + 2.0 * o.x + 6.0 * r2, C = o.y * 23.0 + 1.3 * o.x + 6.0 * r1;
            line = 0.5 * sin(A) + 0.6 * sin(B) * sin(C);
            lineD = 0.5 * cos(A) * 170.0 * vec2(0.18 * cos(o.x * 9.0 + 6.0 * r1), 1.0)
                  + 0.6 * (cos(B) * sin(C) * vec2(2.0, 97.0) + sin(B) * cos(C) * vec2(1.3, 23.0));
            fade = smoothstep(-0.9, 0.2, e.x);  // fades out where the finger lifted
        } else {
            vec2 u = o - vec2(0.5 * (r1 - 0.5), -0.55 - 0.5 * r2) + 0.05 * sin(o.yx * 6.0 + 6.0 * vec2(r1, r2));
            vec2 ue = u * vec2(1.0, 0.75);
            float lu = length(ue);
            line = sin(lu * 170.0);
            lineD = cos(lu * 170.0) * 170.0 * u * vec2(1.0, 0.5625) / max(lu, 1e-4);
            fade = smoothstep(0.35, 0.8, fract(r3 * 5.7) + 0.3 + 0.3 * sin(o.x * 5.0 + 6.0 * r4) * sin(o.y * 4.1 + 6.0 * r1));  // only part of a print takes
        }
        line *= fade;
        lineD *= fade;
        float shape = 1.0 / sqrt(line * line + 0.12);
        lineD *= 0.12 * shape * shape * shape;  // the slope of line / sqrt(line^2 + 0.12)
        line *= shape;  // skin ridges are flat-topped with narrow valleys, not a soft wave
        float w2 = w * w * (0.5 + deep);  // the deeper press wins where two overlap
        ridge += w2 * line;
        ridgeD += w2 * turn(lineD, -kTurn * r3);  // back from the press's own turn
        wr += w2;
        gloss += w * (drag ? 1.0 : 0.35);
        cover += w;
    }
    gClayGloss = clamp(gloss, 0.0, 1.0);
    // The ridges ride in the same height: fine and low, so they show where the light glances.
    // (They fade out before they get too fine for the picture's pixels to hold, so they never shimmer.)
    float fine = smoothstep(2.0, 3.4, kGungePad / 27.0 * 1080.0 * uPixelScale);
    float ridgeK = 0.014 * fine / max(wr, 0.02) * min(1.0, 3.0 * cover);
    gClayRidge = ridgeK * (transpose(dq) * ridgeD) / kGungePad;
    gClayFine = ridgeK * ridge;
    return hgt + ridgeK * ridge;
}

// The goo's colour at a hue (0..1 round the circle), never pure, in linear light.
vec3 gungeColour(float hue) {
    vec3 c = clamp(abs(fract(hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
    c = mix(vec3(0.12), c, 0.9);
    return c * c;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    gStyle = clamp(uKnob3.x, 0.0, 1.0);
    gTex = clamp(uKnob3.y, 0.0, 1.0);
    gStretch = clamp(uKnob3.z, 0.0, 1.0);
    // (1) The dump's clock: one every 1, 2 or 4 bars, at least 2 s apart.
    float tb = uBarCount + uBarPhase;
    float bs = max(uBarSeconds, 0.05);
    float N = exp2(float(clamp(uChoice.w, 0, 2)));
    for (int i = 0; i < 4; ++i) if (N * bs < 2.0 && N < 16.0) N *= 2.0;
    float m = floor(tb / N), b = mod(tb, N) / N;
    float T = N * bs;
    float tRun = b * T;
    float thick = uKnob.y;
    gLand = clamp(0.12 * T, 0.25, 0.7) * mix(0.8, 1.25, thick);
    float slideFor = clamp(0.25 * T, 0.45, 1.6) * (1.0 + 0.8 * gStretch);  // clinging goo peels away slower
    gT = tRun;
    gPour = int(m);
    gSeed = 6.0 * cellRandom(ivec2(gPour, 5), 0x475547u);
    // (2) The goo's own frame: it falls along Fall, from the edge opposite.
    float ang = kTurn * uKnob2.w;
    vec2 s = turn(p, -ang);
    gTop = 0.5 * (uAspect * abs(sin(ang)) + abs(cos(ang)));
    gDepth = mix(0.07, 2.0 * gTop + 0.05, uKnob.x);
    gCreep = mix(0.05, 0.008, thick);
    gCell = mix(0.075, 0.13, thick);
    gEdge = mix(0.015, 0.035, thick) * mix(1.0, 1.7, gStyle);
    float sliding = max(gT - (T - slideFor), 0.0) / slideFor;
    gSliding = sliding;
    gSlide = (2.0 * gTop + 0.5) * sliding * sliding * (1.0 - 0.35 * gStretch * (1.0 - sliding));  // clinging goo lets go late
    // The jelly wobble: a splat when it lands, a small shiver on each beat after.
    float tlRun = gT - gLand;
    float bp = fract(uBarPhase * 4.0);
    float beat = bp * bs * 0.25;
    float shiver = 0.3 * exp(-7.0 * beat) * sin(28.0 * beat) * (1.0 - smoothstep(0.75, 1.0, bp));  // ends at rest before the next beat
    gJig = tlRun > 0.0 ? uKnob2.y * mix(1.0, 0.5, gStyle) * (exp(-3.0 * tlRun) * sin(15.0 * tlRun) + (1.0 - gStyle) * shiver) : 0.0;  // clay is stiffer: it does not shiver on the beat
    // (3) The goo's thickness, worked out once a pixel, and its slope from how it changes to the
    // next pixel across and down (worked out once, not three more times: speed).
    float h = gungeHeight(s);
    float dripW = gDripW;
    vec3 dripEnd = gDripEnd;
    float edgeD = gD;
    mat2 toS = inverse(transpose(mat2(dFdx(s), dFdy(s))));  // a change from one pixel to the next, into the goo's frame
    vec2 g = toS * vec2(dFdx(h), dFdy(h));
    // Where the goo's shadow falls, just past its edge: light from the upper left, so the edge
    // as it is a little way back towards the light, from the edge distance and its slope.
    vec2 gEdgeD = toS * vec2(dFdx(edgeD), dFdy(edgeD));  // (outside any branch: a slope needs every pixel)
    float hShade = 0.0;
    if (h < 0.2) {
        vec2 towardLight = turn(vec2(-0.6, 0.8), -ang) * mix(0.012, 0.022, gStyle);
        float dl = edgeD + dot(gEdgeD, towardLight);
        float xl = clamp(-dl / gEdge, 0.0, 1.0);
        hShade = 0.8 * xl * (2.0 - xl);
    }
    // Each look its own slope: real goo's gentle swells, clay's deeper modelling.
    vec2 n2 = -g * mix(0.045, 0.09, thick);
    n2 *= min(1.0, 3.0 / max(length(n2), 1e-5));
    vec2 nc = -g * mix(0.07, 0.15, thick);
    nc *= min(1.0, 3.0 / max(length(nc), 1e-5));
    vec3 bub = gungeBubble(s, h);
    n2 += 0.15 * bub.xy * bub.z;  // real: a round swell over the air
    float pokeR = length(bub.xy);
    nc -= 1.6 * bub.xy * bub.z * smoothstep(0.35, 0.8, pokeR) * smoothstep(1.0, 0.85, pokeR);   // clay: a poke pushed in, steep wall, flat floor
    float on = smoothstep(0.0, 0.2, h);
    vec2 qs = vec2(s.x, gTop - s.y - gSlide);  // the mass's own frame
    // Texture, real end: a skin that wrinkles across the flow where the goo slows near its front.
    if (gTex > 0.0 && gStyle < 1.0 && on > 0.0) {
        float nearFront = smoothstep(0.25, 0.02, gungeFront(s.x) - qs.y) * on;
        float wr = sin(qs.y * 95.0 + 6.0 * softNoise(qs * vec2(12.0, 4.0), 0x4755B0u));
        n2.y += gTex * 0.12 * wr * nearFront * smoothstep(0.35, 0.65, softNoise(qs * 7.0, 0x4755B6u));
    }
    // Clay: the hand's work on the surface (presses, drags, prints).
    float mk = 0.0, gloss = 0.0, broad = 0.0;
    vec2 gm = vec2(0.0), qc = qs, ridgeS = vec2(0.0);
    if (gStyle > 0.0 && h > 0.0) {
        float work = 0.3 + 0.9 * gTex;  // sponge-smoothed clay still shows the hand a little
        // The marks are in the clay, so they go where it goes: down with the front as the dump
        // lands and bounces, on with its ooze, swaying with its wobble. (Left in place they would
        // look painted on a window the clay slides behind.)
        float landed = clamp(gT / gLand, 0.0, 1.0);
        qc = vec2(qs.x + 0.035 * gJig * sin(9.0 * qs.y + 3.0 * gT),
                  qs.y - gDepth * landed * (landed + 0.1 * gJig) - gCreep * max(gT - gLand, 0.0));
        mk = gungeClay(qc);
        gloss = gClayGloss;
        broad = (mk - gClayFine) * work;
        ridgeS = vec2(gClayRidge.x, -gClayRidge.y) * work;  // qc runs down where s runs up
        mk *= work;
    }
    // The marks' slope: the broad shapes from the next pixels (outside the branch above: a slope
    // needs every pixel), the fine ridges from their own sums.
    gm = (toS * vec2(dFdx(broad), dFdy(broad)) + ridgeS) * 0.011 * on;
    vec2 ns = turn(n2, ang);  // the slope on screen
    vec3 goo = gungeColour(uKnob2.x);
    float murk = uDetail;
    vec3 nrm = normalize(vec3(ns, 1.0));
    const vec3 L = vec3(-0.4, 0.5, 0.75) / 0.9862;
    vec3 Hv = normalize(L + vec3(0.0, 0.0, 1.0));
    float nh = max(dot(nrm, Hv), 0.0);
    // (4) Seen through it: a lens where it bulges, the other way through a bubble, a small
    // upside-down picture inside each drop, and the wet runnels it leaves as it slides away.
    vec2 offset = -ns * (0.012 + 0.03 * thick) * smoothstep(0.0, 0.1, h) + turn(bub.xy, ang) * 0.025 * bub.z;
    if (dripW > 0.0 && dripEnd.z > 0.0) {
        vec2 fromEnd = qs - dripEnd.xy;  // the mass's frame: depth runs down
        float inside = smoothstep(1.0, 0.6, length(fromEnd) / dripEnd.z);
        offset -= turn(vec2(fromEnd.x, -fromEnd.y), ang) * 2.2 * inside * dripW;
    }
    float yl = qs.y;
    float back = -0.04 - gungeTail(s.x, sliding);
    float wet = 0.0, runnel = 0.0;
    if (gSlide > 0.0 && yl < back) {
        wet = exp(-2.5 * (back - yl)) * (1.0 - smoothstep(0.6, 1.0, sliding));
        runnel = softNoise(vec2(s.x * 38.0, yl * 1.2), 0x475570u);
        offset += turn(vec2((runnel - 0.5) * 0.01 * wet, 0.0), ang);
    }
    vec3 pic = mirrored(toUV(p + offset));
    // Light scatters inside goo: the deeper and murkier, the softer the picture under it (the
    // engine's blur pictures, up to 30 pixels of a 1080-line picture).
    float depth = h * mix(0.6, 1.2, thick) * (1.0 - 0.75 * bub.z);
    vec2 seenUV = 1.0 - abs(1.0 - mod(toUV(p + offset), 2.0));  // folded back at the frame's edges, as `pic` is
    vec3 soft = pic;
    if (h > 0.0 && gStyle < 1.0)
        soft = halvedAt(halvedLevelOf((2.0 + 28.0 * murk) * min(depth, 1.0) * uPixelScale), seenUV, false);
    vec3 col = pic;
    if (gStyle < 1.0) {
        // (5) Colour: thick goo soaks up the light its colour lacks; murky goo glows with its own
        // body; texture adds streaks of deeper colour along the flow and flecks held in the goo.
        float streak = gTex * (softNoise(vec2(s.x * 14.0 + 0.8 * sin(qs.y * 5.0 + gSeed), qs.y * 1.5), 0x4755B1u) - 0.5) * 0.8;
        float dd = depth * (1.0 + streak);
        vec3 seen = mix(pic, soft, smoothstep(0.0, 0.5, depth) * (0.6 + 0.4 * murk));
        vec3 rc = seen * exp(-(1.0 - goo) * mix(0.5, 3.5, murk) * dd) * (1.0 - 0.25 * murk * dd);
        vec3 body = goo * (0.3 + 0.9 * lum(soft)) * (1.5 - 0.5 * depth);
        rc = mix(rc, body, pow(0.95 * murk, 0.7) * min(dd, 1.0)) + goo * 0.06 * depth;
        // Light that went in comes out of thin goo in the goo's own colour: rims, necks, drop tips.
        vec3 tint = goo / max(maxChannel(goo), 1e-3);
        float thinGlow = on * (1.0 - smoothstep(0.15, 0.85, depth)) * (1.0 - bub.z);
        rc += tint * lum(soft) * 0.3 * thinGlow * (0.4 + 0.6 * murk);
        // A hanging drip gathers the light that goes into it and glows with it, brightest in its
        // heavy end, as a lit drop of syrup does: never a dark bead.
        rc += tint * (0.12 + 0.35 * lum(soft)) * dripW * on * (0.5 + 0.5 * murk);
        // Flecks: small dark bits held in the goo, carried with it.
        if (gTex > 0.0 && h > 0.3) {
            vec2 fq = vec2(s.x, qs.y + 0.02 * gT) / 0.05;
            ivec2 fc = ivec2(floor(fq)) + ivec2(0, 331 * gPour);
            if (cellRandom(fc, 0x4755B2u) < 0.4 * gTex) {
                float fr = 0.04 + 0.16 * pow(cellRandom(fc, 0x4755B5u), 2.0);
                vec2 fm = vec2(fr, fr / 0.6);  // how far it reaches each way: kept inside its own cell
                vec2 fo = fract(fq) - fm - (1.0 - 2.0 * fm) * vec2(cellRandom(fc, 0x4755B3u), cellRandom(fc, 0x4755B4u));
                float fl = smoothstep(fr, fr * 0.5, length(fo * vec2(1.0, 0.6)));
                rc = mix(rc, goo * 0.15 + rc * 0.25, 0.75 * fl * smoothstep(0.3, 0.6, h));
            }
        }
        // (6) A liquid's dark rim where it curves away steeply, and round each bubble, where light
        // is bent away (a bubble is a clear window of air with a bright crescent on its far side).
        float steep = smoothstep(0.8, 2.5, length(n2)) * (1.0 - 0.7 * h) * (1.0 - 0.6 * dripW);
        float bl = length(bub.xy);
        float ring = bub.z * smoothstep(0.55, 0.95, bl);
        // Less goo where the air is, so the picture shows through clearer, still in the goo's colour.
        rc = mix(rc, mix(pic, rc, 0.45) * 1.08, 0.6 * bub.z * (1.0 - ring));
        rc *= (1.0 - 0.5 * steep) * (1.0 - 0.35 * ring);
        rc += bub.z * smoothstep(0.7, 0.88, bl) * smoothstep(1.0, 0.9, bl) * max(0.0, -dot(bub.xy / max(bl, 1e-4), turn(L.xy, -ang) / 0.64)) * 0.5 * lum(soft);
        // (7) Wet shine: a sharp hot spot, a soft window-shaped reflection drawn along the curve,
        // a broad sheen, and the picture reflected at its curves.
        vec3 R = reflect(vec3(0.0, 0.0, -1.0), nrm);
        vec2 win = turn(R.xy - 0.55 * L.xy, -0.6);
        float windowLight = smoothstep(0.22, 0.14, abs(win.x)) * smoothstep(0.14, 0.09, abs(win.y));
        // A big soft light near the camera too, so gentle swells catch glare as they move.
        vec2 box = R.xy - vec2(-0.045, 0.06);
        float near = smoothstep(0.06, 0.025, abs(box.x)) * smoothstep(0.04, 0.015, abs(box.y));
        float spec = on * (1.4 * pow(nh, 160.0) + 0.55 * windowLight + 0.35 * near + 0.1 * pow(nh, 10.0));
        vec2 lb = turn(L.xy, -ang) * 0.45;
        spec += bub.z * 0.9 * smoothstep(0.3, 0.05, length(bub.xy - lb));  // a glint on each bubble
        rc += spec * mix(vec3(1.0), tint, 0.15);
        float fresnel = (1.0 - nrm.z) * (1.0 - nrm.z);
        if (h > 0.0) rc += mirrored(toUV(p + 0.3 * ns)) * fresnel * 0.6 * h * (1.0 - bub.z);
        // (8) Its shadow just past its edge: soft, in the goo's colour, a little light focused
        // into a brighter line inside it; and the wet smear, a little darker with glints.
        float shade = smoothstep(0.0, 0.35, hShade) * (1.0 - on);
        rc *= mix(vec3(1.0), 0.55 + 0.45 * tint, 0.45 * shade);
        rc += pic * tint * 0.25 * shade * smoothstep(0.35, 0.08, hShade) * smoothstep(0.0, 0.05, hShade);
        rc = rc * (1.0 - 0.12 * wet) + 0.12 * wet * smoothstep(0.75, 0.9, runnel);
        col = rc;
    }
    if (gStyle > 0.0) {
        // Clay: opaque plasticine, lit as a soft solid. Murk low takes the picture's own colours
        // under it, pooled into flat patches as if smeared into clay; Murk high is all Colour.
        // Light goes a little way into clay before it comes back, so it never shades hard: the
        // broad light sees a softer surface than the sheen does, the shaded side keeps its colour,
        // and thin clay (rims, drips) glows a little. The sheen is wax's: broad and dim, brighter
        // only where a finger rubbed it smooth, and it is what shows the print's ridges.
        vec3 nd = normalize(vec3(turn(nc - 0.45 * gm, ang), 1.0));  // the broad light's surface
        vec3 nsp = normalize(vec3(turn(nc - gm, ang), 1.0));        // the sheen's surface, every ridge
        vec3 albedo = goo * 0.85 + 0.03;
        if (h > 0.0 && murk < 0.5) {  // only on the clay, and only where its picture shows
            vec2 nsc = turn(nc, ang);
            vec3 lab = linearToLab(max(halvedRead(4, toUV(p + 0.6 * offset + 0.05 * nsc), true), vec3(0.0)));
            lab.x = (floor(lab.x * 5.0) + smoothstep(0.3, 0.7, fract(lab.x * 5.0))) / 5.0;
            lab.yz *= 1.6;
            vec3 smeared = clamp(labToLinear(lab), vec3(0.015), vec3(0.85));
            albedo = mix(smeared, albedo, smoothstep(0.0, 0.5, murk));
        }
        // No lump of clay is one flat colour: kneading leaves faint streaks of lighter and deeper
        // colour drawn out along the flow, and pressed clay is a shade deeper than clay left alone.
        float marble = softNoise(vec2(qc.x * 5.0 + 1.6 * softNoise(qc * 1.7 + gSeed, 0x4755C1u), qc.y * 1.4), 0x4755C0u) - 0.5;
        marble += 0.3 * (softNoise(turn(qc, 0.35) * vec2(13.0, 3.5) + 3.0 * marble, 0x4755C2u) - 0.5);
        albedo = turnHue(albedo, 0.12 * marble) * exp2((0.25 + 0.25 * gTex) * marble);
        // Clay is lit from low on the upper left, as a model on a set is: a raking light is what
        // shows the hand's work.
        const vec3 Lc = vec3(-0.5, 0.6, 0.62) / 0.9975;
        // Crumbs and lint: a worked lump always carries a few, small and sharp.
        vec2 sq = qc / 0.022;
        ivec2 sc = ivec2(floor(sq)) + ivec2(0, 331 * gPour);
        float sr = cellRandom(sc, 0x4755C3u);
        if (sr < 0.05 + 0.1 * gTex) {
            vec2 so = fract(sq) - 0.2 - 0.6 * vec2(cellRandom(sc, 0x4755C4u), cellRandom(sc, 0x4755C5u));
            float dot_ = smoothstep(0.11, 0.05, length(so * vec2(1.0, 0.6 + 12.0 * sr))) * on;
            albedo *= 1.0 + dot_ * (cellRandom(sc, 0x4755C6u) < 0.65 ? -0.45 : 0.5);
        }
        // Seams: where two pieces of clay were pushed together and smeared over, a hairline crease
        // is left, wandering, in broken lengths.
        vec2 sm = turn(qc, 0.6) * 3.6 + 0.35 * sin(qc.yx * vec2(7.0, 5.3) + gSeed);
        float sn = softNoise(sm + gSeed, 0x475596u) - 0.5;
        float seamOn = smoothstep(0.6, 0.8, softNoise(sm * 0.6 - gSeed, 0x475597u)) * gTex * on;  // none in sponge-smoothed clay
        float seam = smoothstep(0.011, 0.0, abs(sn)) * seamOn;
        float lip = smoothstep(0.04, 0.011, abs(sn)) * seamOn - seam;  // the clay pushed up either side of it
        float ndl = dot(nd, Lc);
        float lit = clamp((ndl + 0.25) / 1.25, 0.0, 1.0);  // the light wraps round the form
        vec3 tintc = albedo / max(maxChannel(albedo), 1e-3);
        vec3 deep = albedo * mix(vec3(1.0), tintc * tintc, 0.7);  // shade keeps the colour, deeper
        vec3 pale = mix(albedo, vec3(lum(albedo)) * 1.1 + 0.03, 0.14);  // the lit side a touch chalky
        float sky = 0.5 + 0.5 * nd.y;
        float ao = (1.0 - 0.2 * clamp(-mk * 1.5, 0.0, 1.0)) * mix(0.75, 1.0, smoothstep(0.0, 0.35, h));
        ao *= 1.0 - 0.3 * bub.z * (1.0 - smoothstep(0.6, 1.0, pokeR));  // the bottom of a poke
        vec3 clay = pale * 1.25 * lit * lit * (1.5 - 0.5 * lit) + deep * (0.1 + 0.1 * sky) * ao;
        // Thin clay lets a little light through: rims and drips glow in the clay's own colour.
        clay += albedo * tintc * 0.1 * (1.0 - smoothstep(0.0, 0.6, h)) * (0.3 + 0.7 * lit);
        clay *= mix(1.0, ao, 0.6) * (1.0 - 0.3 * seam + 0.07 * lip);
        vec3 Hc = normalize(Lc + vec3(0.0, 0.0, 1.0));
        float nhs = max(dot(nsp, Hc), 0.0);
        float rub = clamp(0.25 + 0.75 * gloss, 0.0, 1.0);
        float sheen = 0.05 * pow(nhs, 5.0) + rub * 0.2 * pow(nhs, mix(14.0, 40.0, rub));
        sheen += 0.05 * pow(max(1.0 - nsp.z, 0.0), 3.0) * (0.5 + 0.5 * dot(nsp.xy, Lc.xy));  // a glancing sheen on the lit side
        clay += sheen * mix(vec3(1.0), albedo, 0.3) * ao;
        float cover = smoothstep(0.0, 0.05, h);
        float shadow = smoothstep(0.0, 0.3, hShade) * (1.0 - cover);
        vec3 under = base * (1.0 - 0.5 * shadow);
        vec3 cc = mix(under, clay, cover);
        col = mix(col, cc, smoothstep(0.0, 1.0, gStyle));
    }
    return fadeIn(base, col, a);
}

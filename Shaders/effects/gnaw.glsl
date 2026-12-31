// Gnaw, rebuilt 14 Nov 2026 (Athron, in order: "only 1 mouth, with more chompy-style teeth, or
// multiple types of teeth that morph with a knob ... chewing, chomping, mobile and lively"; "Make
// the cuter and nastier versions. Have a control for going between all 3"; "I want it to chomp the
// image somehow"; "Needs to be more violent"; a way to have no lips; and at last "I want the whole
// image to be chewed on by the teeth at once ... Be more abstract"; docs/design/gnaw-one-mouth.md).
// Reworked 15 Nov 2026 (his test note: "Hard to see the teeth. Find a better way to show them. The
// jaw turn parameter also sucks, make something different and better."): the teeth are lit enamel
// with a shine and a soft shadow under them; knob 7 was Drool, and since 16 Nov 2026 is Crooked.
// The screen is the mouth: a row of teeth hangs in from the top edge and one stands up from the
// bottom, and they bite the whole picture at once. Each bite draws back a little, slams shut (the
// picture jolts), grinds sideways, and lets go; the picture between the jaws is squashed toward the
// bite, crumpled and dented where the teeth press, and stays chewed for a few bites after.
// Source-only: every colour is the picture's own light, darkened, tinted or carried from elsewhere
// in the picture, never light that is not there (horror-fx-bounds).
//  Knob 1 Jaw Size: how long the teeth are. Knob 2 Teeth: the kind of teeth, morphing from flat
//  blocks (left) through round pegs (the middle) and points to crooked fangs (right). Knob 3 Chew:
//  how deep the jaws bite in (they meet in the middle near the top, and cross past it beyond) and
//  how hard they squash the picture. Knob 4 Speed: the bites, four to each turn of the effect's
//  clock. Fifth, Texture (saved as "detail"; it was Flesh until 15 Nov 2026): what the mouth is made
//  of, a morph from Cartoon (left) through Realistic (the middle, the look of 15 Nov) to Clay, like
//  stop-motion clay, moving smoothly (right). See "The three textures" below.
//  Knob 6 (saved as "mouths") Tooth Count: 6, 9, 12 (the middle), 16 or 21 teeth across a jaw.
//  Knob 7 (saved as "jaw turn") Crooked: an even row at the left; toward the right mixed sizes,
//  gaps, long fangs, teeth leaning and off their place, and a few knocked out. Knob 8 (saved as
//  "throat") Gums: none at the left (bare teeth), a band of gum along each jaw in the middle, thick at the right. Knob 9
//  Character: left cute (round teeth, a soft squishy bite that wobbles back), the middle as above,
//  right nasty (long crooked teeth, the hardest slam, the picture torn along the bite).
const float kGnawTeeth[5] = float[5](6.0, 9.0, 12.0, 16.0, 21.0);
// Knob 7, Crooked (16 Nov 2026): 0 an even row, 1 a mess of mixed sizes, gaps and fangs.
float gnawCrook = 0.0;
float gnawSq(float v) { return v * v; }  // (pow of a number below zero is not defined)

// One bite, t 0..1: 0 open, 1 biting. The jaws draw back a little, slam shut over `snap`, grind,
// then let go; open at both ends, so bites join without a jump. `wobble` (cute) lets it bounce back.
float gnawBite(float t, float snap, float wobble) {
    float shut = 0.42 + snap;
    if (t < 0.42) return -0.12 * sin(t / 0.42 * kHalfTurn);
    if (t < shut) return smoothstep(0.42, shut, t);
    if (t < 0.74) return 1.0;
    float back = (t - 0.74) / 0.26;
    return 1.0 - smoothstep(0.0, 1.0, back) + wobble * 0.18 * sin(back * kTurn) * (1.0 - back);
}

// How soft a tooth's edge is drawn: 1 as it always was; Clay brings it down for a crisp, cut-out
// outline (set from the textures' weights in runEffect).
float gnawEdgeSoft = 1.0;
// And how soft its tip is drawn: 1 as it always was; 0 fades only the last half hundredth of its
// length (Realistic, whose edge already softens round the tooth's end; see gnawSlopeAA), plus
// gnawTipAA (screen heights; about three pixels at Realistic, 0 elsewhere), so a flat or round end
// is never cut harder than that.
float gnawTipSoft = 1.0, gnawTipAA = 0.0;
// How much the tooth's edge widens where its outline turns flat (round and flat ends), so the
// softness stays a pixel and a half measured across the outline, not only sideways: Realistic's
// weight, 0 elsewhere (20 Nov 2026). gnawSpacing: one tooth spacing, in screen heights.
float gnawSlopeAA = 0.0, gnawSpacing = 0.1;
// The longest a tooth may be (screen heights), so that at the full bite it still fits the gap in
// the other row (set by the bite in runEffect; 16 Nov 2026, Athron's card pick "Shorten the long teeth").
float gnawLongest = 1e4;

// One row of teeth. x across the jaw (-1..1), depth from the gum line toward the tips (screen
// heights), along: where the row starts, in teeth. Returns how much of a tooth covers the spot,
// in .y where the spot sits across the tooth (-1 one edge, 1 the other) and in .z how far down it
// (0 the root, 1 the tip).
// The shape morph: a superellipse power (.x; big: a block; 2: round; 1: a point; below: a fang),
// the tooth's half width (.y, in tooth spacings) and its length (.z). (Also read by the bite, to
// stop the jaws where the teeth meet.)
vec3 gnawToothForm(float shape) {
    float p = shape < 0.5 ? mix(7.0, 2.0, shape * 2.0) : (shape < 0.8 ? mix(2.0, 1.05, (shape - 0.5) / 0.3) : mix(1.05, 0.75, (shape - 0.8) / 0.2));
    float wide = shape < 0.5 ? mix(0.47, 0.42, shape * 2.0) : mix(0.42, 0.33, (shape - 0.5) * 2.0);
    float longer = shape < 0.5 ? mix(0.8, 1.05, shape * 2.0) : mix(1.05, 1.15, (shape - 0.5) * 2.0);
    return vec3(p, wide, longer);
}

vec3 gnawTeeth(float x, float depth, float along, float count, float shape, float len, float nasty, uint salt) {
    float u = (x * 0.5 + 0.5) * count + along;
    float cell = floor(u), across = fract(u) - 0.5;
    float pick = cellRandom(ivec2(int(cell), 7), salt);
    vec3 form = gnawToothForm(shape);
    float p = form.x, wide = form.y, longer = form.z;
    // Toward the right end (and when nasty) the teeth grow uneven and lean: some long fangs, some short.
    float wild = max(smoothstep(0.7, 1.0, shape), 0.8 * nasty);
    longer *= (1.0 + 0.3 * nasty) * (1.0 + wild * (pick > 0.66 ? 0.5 : (pick < 0.25 ? -0.35 : 0.0)));
    longer *= 0.92 + 0.16 * pick;  // never two quite the same length
    // Crooked (knob 7): each tooth its own size, from stubs to a few long fangs; narrower ones
    // leave gaps; each leans its own way and sits a little off its place; at the top a few are gone.
    float size = cellRandom(ivec2(int(cell), 13), salt), girth = cellRandom(ivec2(int(cell), 17), salt);
    longer *= mix(1.0, size < 0.18 ? 1.55 : 0.55 + 0.6 * size, gnawCrook);
    wide *= mix(1.0, size < 0.18 ? 0.72 : 0.68 + 0.42 * girth, gnawCrook);
    // (The long ones trimmed to fit the other row's gaps, easing in so they never all end level.)
    float most = gnawLongest / max(len, 1e-3), over = max(longer - 0.8 * most, 0.0);
    longer = min(longer, 0.8 * most + over / (1.0 + over / (0.2 * most)));
    across += gnawCrook * (girth - 0.5) * 0.3;
    float s = depth / max(len * longer, 1e-3);
    across += wild * (pick - 0.5) * 0.2 * clamp(s, 0.0, 1.0);
    across += gnawCrook * (size - 0.5) * 0.45 * clamp(s, 0.0, 1.0);
    float sc = clamp(s, 0.0, 1.0), sp = pow(sc, p);
    float halfW = wide * pow(max(1.0 - sp, 0.0), 1.0 / p);
    float soft = 0.05 + 0.03 * count / 12.0;  // a soft tooth edge, in tooth spacings, as it always was
    float edge = soft * gnawEdgeSoft;
    if (gnawSlopeAA > 0.0) {
        // The outline's slope (sideways per downward, both in screen heights): halfW falls by
        // halfW * s^p / (s (1 - s^p)) per unit of s. Where it is steep the sideways edge widens by
        // sqrt(1 + k^2), never past the old soft edge.
        float k = min(halfW * sp / max(sc * (1.0 - sp), 1e-4) * gnawSpacing / max(len * longer, 1e-3), 20.0);
        edge = min(edge * (1.0 + gnawSlopeAA * (sqrt(1.0 + k * k) - 1.0)), soft);
    }
    float cover = (1.0 - smoothstep(halfW - edge, halfW + edge, abs(across))) * step(0.0, s) * (1.0 - smoothstep(0.97 + 0.025 * (1.0 - gnawTipSoft) - min(gnawTipAA / max(len * longer, 1e-3), 0.3), 1.05 - 0.05 * (1.0 - gnawTipSoft), s));
    cover *= 1.0 - smoothstep(0.55, 1.0, gnawCrook) * step(0.9, girth) * step(0.18, size);  // a tooth knocked out, never a fang
    return vec3(cover, clamp(across / max(halfW, 1e-3), -1.0, 1.0), clamp(s, 0.0, 1.0));
}

// The picture's own light gathered from sixteen places across it, leaning hard toward the brightest
// (each channel's fourth-power mean).
vec3 gnawGatherLight() {
    vec3 gather = vec3(0.0);
    for (int i = 0; i < 16; ++i) {
        float row = float(i / 4);
        vec3 s = textureLod(uPicture, vec2((float(i % 4) + 0.25 + 0.5 * mod(row, 2.0)) / 4.0, (row + 0.5) / 4.0), 0.0).rgb;
        s *= s;
        gather += s * s;
    }
    return sqrt(sqrt(gather / 16.0));
}

// The gum's edge along one row (17 Nov 2026, Athron: "gums don't scale properly with the type of
// teeth or shape of jaw"): it arches over each tooth's own root, as wide as that root (blocks
// wide, pegs a little less, points and fangs narrow, Crooked's thin and shifted teeth their own),
// comes down to a point between neighbours and fills a wide gap; over a knocked-out tooth the gum
// closes. -1 over the middle of a root, +1 between teeth. The same places and sizes as gnawTeeth
// at the root, where the lean is still nothing. (It was one even wave at the tooth spacing, so
// narrow teeth stood in wide arches and Crooked's teeth sat off their arches.)
float gnawGumArch(float x, float along, float count, float wide, uint salt) {
    float u = (x * 0.5 + 0.5) * count + along;
    float cell = floor(u), crown = 0.0;
    for (int k = -1; k <= 1; ++k) {
        float c = cell + float(k);
        float size = cellRandom(ivec2(int(c), 13), salt), girth = cellRandom(ivec2(int(c), 17), salt);
        float halfW = wide * mix(1.0, size < 0.18 ? 0.72 : 0.68 + 0.42 * girth, gnawCrook);
        float d = u - (c + 0.5) + gnawCrook * (girth - 0.5) * 0.3;
        float gone = smoothstep(0.55, 1.0, gnawCrook) * step(0.9, girth) * step(0.18, size);
        float r = d / max(halfW, 1e-3);
        crown = max(crown, smoothstep(0.0, 1.0, 1.0 - r * r / 1.3) * (1.0 - gone));  // round over the root, easing into the gum beside it
    }
    return 1.0 - 2.0 * crown;
}

// A tooth's enamel, lit from its gum side and the left like a rounded, glossy tooth: `light` is the
// brightest the tooth can be; the body sits a little under it, the edges and the root darker, and
// a shine runs down the side facing the light. Never brighter than `light`.
vec3 gnawEnamel(vec3 tooth, vec3 light, vec3 tint, float gloss, float flip) {
    float nx = tooth.y;
    vec3 n = normalize(vec3(nx, (0.35 - 0.7 * tooth.z) * flip, sqrt(max(1.0 - nx * nx, 0.0)) + 0.25));
    float lit = 0.38 + 0.62 * max(dot(n, normalize(vec3(-0.45, 0.55 * flip, 0.7))), 0.0);
    float rim = 1.0 - 0.45 * pow(abs(nx), 6.0);  // the edges turn away into shadow, softly
    float root = mix(0.5, 1.0, smoothstep(0.0, 0.3, tooth.z));
    float shine = pow(max(dot(n, normalize(vec3(-0.3, 0.35 * flip, 1.0))), 0.0), 28.0) * gloss;
    vec3 body = light * tint * (lit * rim * root * 0.9);
    return mix(body, light, clamp(shine, 0.0, 1.0) * root);
}

// ============================================================================================
// The three textures (15 Nov 2026, Athron: "Give them a deeper textural range. From Cartoon, to
// realistic, to ... clay-like ... made of clay like stop motion"; docs/design/gnaw-one-mouth.md).
// The fifth control picks the texture: 0 Cartoon, 0.5 Realistic, 1 Clay, morphing between
// neighbours. Each texture is five small functions in its own block below; one person (or
// thread) owns each block and edits only between its two marker lines, so the three never clash.
// Every texture function sees:
//   gnawCute, gnawNasty             Character's two ends (0..1 each);
//   gnawToothCell                   in Tooth only: which tooth (top row 0.., bottom row 100..);
//   gnawSeat, gnawSeatW             in Tooth and Gum: how far from the gum's edge, in rim widths
//                                   of gnawSeatW screen heights (0 the edge, + in the gum, - on the tooth);
//   p                               the jaw frame, rocking with the jaws: x across and y up from
//                                   the middle, both in screen heights (x about -0.9..0.9 wide).
// The five functions:
//   Clock(bites)   the mouth's clock in bites (four a turn); return it changed (stepped, eased).
//                  Must give the same value at bites 0 and 4 plus whole bites (clock-wrap).
//   Nudge(p)       a small offset (screen heights) added to where the teeth and gums are drawn,
//                  for lumpy or wobbling outlines. Keep it under about 0.02.
//   Skin(chewed, uv, p)  the chewed picture's surface (the whole screen between and behind).
//   Tooth(tooth, light, tint, gloss, flip, p)  one tooth's colour. tooth.x how much of a tooth
//                  covers the spot, tooth.y across it (-1..1), tooth.z root (0) to tip (1); light
//                  the brightest the picture offers; flip 1 top jaw, -1 bottom jaw.
//   Gum(ct, gumDark, gumLight, shade, p)  the gum's colour; shade 0 dark edge .. 1 lit top.
// Rules for every block: never brighter than the light the picture gives (a flat picture must
// stay that colour or darker: horror-fx-bounds); no flashing (3 a second at most); no straight
// lines on the columns w/4, w/2, 3w/4 or rows h/3, 2h/3 (fx-gnaw-no-box-lines); cheap (each
// texture runs only where its weight is above zero, at most two at once).
// ============================================================================================
float gnawCute = 0.0, gnawNasty = 0.0;
// Which tooth a Tooth call draws: a whole number, the tooth's place along its row (it moves with
// the grind on the bottom row); the bottom row's numbers start at 100 so the rows never match.
float gnawToothCell = 0.0;
vec3 gnawToothGather = vec3(0.0);  // in Tooth and Gum: the gathered light alone, with none of the picture under the tooth mixed in (for an opaque tooth)
// In Gum only (17 Nov 2026): the light a gum is lit by, the picture's gathered light with a little
// of the picture under it, the same as the teeth's (so a gum keeps its own colour on a dark picture).
vec3 gnawGumLight = vec3(0.0);
// (18 Nov 2026, for speed) How much a tooth's across and down (gnawToothDx) and a gum's shade and
// gnawSeat (gnawGumDx) change from one pixel to the next, worked out by the shared code where every
// spot runs (fwidth needs that), so the textures shade only the spots where a tooth or gum is.
vec2 gnawToothDx = vec2(1.0), gnawGumDx = vec2(1.0);
// Where the gum's edge is (16 Nov 2026), in Tooth and Gum: the distance from it in rim widths
// (gnawSeatW, screen heights), 0 at the edge, above 0 inside the gum, below 0 out on the tooth, and
// far below 0 (-10000) when there are no gums.
float gnawSeat = -1e4, gnawSeatW = 0.005;
const float kGnawPapilla = 1.25;  // how far the pointed gum between teeth reaches, against the old wave

// ---- CARTOON: begin (owned by the Cartoon texture thread) -----------------------------------
// Cartoon (15 Nov 2026): flat paint and bold ink, like a hand-drawn cartoon. Each tooth is one
// flat cream with one hard-edged shadow down its far side and one hard shine at the full light,
// ringed by a thick dark ink line; the gums are two flat tones with an ink edge; the chewed
// picture is painted in a few flat tones (its light cut into steps, always rounded down, so never
// brighter) with its colours pushed stronger; every bite waits, then snaps shut; the teeth bob in
// a slow wave and their outlines are drawn a little wobbly, as if by hand. Ink is a very dark
// warm brown, never pure black, and only on the teeth and gums, never on the picture.
// How wide the ink line is, in pixels: thicker on a bigger screen, a touch thicker when nasty.
float gnawInkPxCartoon() { return max(2.0, 0.0075 * float(textureSize(uPicture, 0).y)) * (1.0 + 0.25 * gnawNasty); }
// How much ink covers a spot `d` pixels in from an edge (soft over one pixel, so never jagged).
float gnawInkCartoon(float d) { return 1.0 - smoothstep(gnawInkPxCartoon() - 0.8, gnawInkPxCartoon() + 0.8, d); }
// A bite waits a little longer with the jaws drawn back, then snaps shut faster (a cartoon's
// "hold, then snap"). Whole bites are unchanged, so the clock still comes round smoothly.
float gnawClockCartoon(float bites) {
    float n = floor(bites), t = bites - n;
    return n + t - 0.1 * sin(t * kTurn);  // 0.1 < 1/(2 pi): it never runs backwards
}
// The outlines wobble a little, as if drawn by hand (fixed to the jaw, so it never flickers), and
// a slow wave runs along each row of teeth, so they bob like a cartoon's (twice a turn of the
// effect's clock, so it comes round smoothly; more when cute).
vec2 gnawNudgeCartoon(vec2 p) {
    float rough = 1.0 + 0.6 * gnawNasty - 0.4 * gnawCute;
    vec2 hand = 0.0035 * rough * vec2(sin(p.y * 21.0 + 1.7 * sin(p.x * 6.0)), sin(p.x * 15.0 + 0.7 + 1.3 * sin(p.y * 5.0)));
    float bob = (0.006 + 0.006 * gnawCute) * sin(kTurn * 2.0 * uPhase - p.x * 4.0);
    return hand + vec2(0.0, bob);
}
// Flat paint: the light (on a screen-like curve, so dark parts keep their steps too) cut into four
// flat tones, each rounded down; the step edges rise softly and wander a little, so they never run
// as straight lines; the deepest tone keeps a dim copy of the picture instead of going black. Then
// the colours are pushed stronger by sinking the weaker channels (only ever darker).
vec3 gnawSkinCartoon(vec3 chewed, vec2 uv, vec2 p) {
    float top = max(max(chewed.r, chewed.g), chewed.b);
    if (top <= 1e-4) return chewed;
    float l = sqrt(top);
    float v = l * 4.0 + 0.35 * (softNoise(p * 6.0, 241u) - 0.5);
    float f = floor(v);
    float q = (f + smoothstep(0.72, 1.0, v - f)) / 4.0;
    q = clamp(max(q, 0.6 * l), 0.0, l);
    vec3 paint = chewed * (q * q / top);
    paint = max(paint - 0.3 * (vec3(max(max(paint.r, paint.g), paint.b)) - paint), 0.0);
    return mix(chewed, paint, 0.85);
}
// A tooth: one flat cream, a hard shadow down the side away from the light (and a little at the
// root), a short white shine on the lit side, and the ink ring round its edge and tip.
vec3 gnawToothCartoon(vec3 tooth, vec3 light, vec3 tint, float gloss, float flip, vec2 p) {
    float across = tooth.y, down = tooth.z;
    // How many pixels each spot is from the tooth's side and from its tip.
    float fromSide = (1.0 - abs(across)) / max(gnawToothDx.x, 1e-4);
    float fromTip = (1.0 - down) / max(gnawToothDx.y, 1e-4);
    float ink = gnawInkCartoon(min(fromSide, fromTip));
    // The shadow's edge curves a little down the tooth; soft over a pixel.
    float edge = across - (0.3 + 0.2 * down);
    float shadow = smoothstep(-0.5, 0.5, edge / max(gnawToothDx.x, 1e-4));
    shadow = max(shadow, 1.0 - smoothstep(-0.5, 0.5, (down - 0.1) / max(gnawToothDx.y, 1e-4)));
    // The shine: a rounded streak on the lit side, near the root, and a small dot under it.
    float streak = length(vec2((across + 0.52) / 0.17, (down - 0.34) / 0.21));
    float dot2 = length(vec2((across + 0.52) / 0.09, (down - 0.66) / 0.07));
    float shine = (1.0 - smoothstep(0.8, 1.0, min(streak, dot2))) * clamp(0.6 + gloss, 0.0, 1.0);
    // Three flat tones: the shine at the full light, the body a step under it, the shadow well under.
    vec3 fill = light * tint * 0.8;
    vec3 col = mix(fill, light * tint * vec3(0.4, 0.42, 0.52), shadow);
    col = mix(col, light, shine * (1.0 - shadow));
    return mix(col, light * vec3(0.07, 0.04, 0.045), ink);
}
// A gum: two flat tones (lit along its middle, darker toward its edges) and an ink edge.
vec3 gnawGumCartoon(vec3 ct, vec3 gumDark, vec3 gumLight, float shade, vec2 p) {
    float w = max(gnawGumDx.x, 1e-4);
    float lit = smoothstep(-0.5, 0.5, (shade - 0.45) / w);
    vec3 tone = mix(gumLight * 0.68, gumLight, lit);
    // (17 Nov 2026) The ink runs along the gum's edge against the teeth, a set number of pixels
    // wide (gnawSeat, measured in pixels by its own change across one): it was read off `shade`,
    // which sits flat at nothing over the crease behind the rim, so the ink filled the crease as a
    // thick band with pixel steps along it, hidden while the gums went near black.
    float ink = gnawInkCartoon(max(gnawSeat, 0.0) / max(gnawGumDx.y, 1e-4));
    // (17 Nov 2026: lit by the gums' own light, gnawGumLight, like Realistic's; it tinted the picture
    // under it and went near black on a dark picture.)
    return gnawGumLight * mix(tone, gumDark * 0.4, ink);
}
// ---- CARTOON: end ---------------------------------------------------------------------------

// ---- REALISTIC: begin (owned by the Realistic texture thread) -------------------------------
// Realistic (15 Nov 2026, Athron: "Give them a deeper textural range. From Cartoon, to realistic,
// ..."; 21:54 UTC: "It's okay if a change you make changes a look that exists. I don't want that to
// get in the way of higher quality."): real teeth, real gums, real skin. Built on the lit enamel of
// 15 Nov and made real by the small things that make a mouth look alive: every tooth a slightly
// different shade, warmer and yellower toward the gum, the tip a little see-through (greyer,
// bluer), faint growth lines and three soft lobes down the face, worn tips with a spot of
// yellow-brown under the enamel, stain between the teeth and along the gum line (more when nasty,
// less when cute), and a wet glint down the lit side, broken up. The gums are stippled like orange peel,
// with fine dark veins running down to the teeth and a wet shine on their lit top. The picture
// turns to skin, a little more than the old Flesh at its middle: a lit relief, fine creases, soft
// pores and red in its shadows. Everything is the picture's own light darkened or tinted, never
// brighter (horror-fx-bounds); nothing here moves on its own, so nothing can flash.
// Sharpened 20 Nov 2026 (Athron: "realistic is just blurry and not very 'realistic'"): the teeth's
// edges and tips are cut to about a pixel and a half (kRealEdgePx, used by the shared code in
// runEffect); the wet glint is a crisp-edged satin band with a faint halo, not a soft blur; the
// sides darken where each tooth turns into the gap beside it; teeth toward the screen's sides sit
// further back round the jaw, darker; and the lobes and growth lines are a little stronger, so the
// face reads from across a room (Athron's reference photo of real teeth, 20 Nov 2026).
const float kRealEdgePx = 1.5;  // a Realistic tooth's soft edge, in pixels each side
float gnawClockRealistic(float bites) { return bites; }
// Real teeth are a little crowded: the row drifts a hair up and down and sideways along the jaw.
vec2 gnawNudgeRealistic(vec2 p) {
    float n = 0.3 * sin(p.x * 7.3 + 0.6) + 0.2 * sin(p.x * 17.9 + 2.1);
    return vec2(0.008 * n, 0.005 * sin(p.x * 5.3 + 1.7 + 6.0 * n));
}
// Smooth noise as softNoise draws it (same cells, same salt), with its slope, for the price of one.
vec3 gnawRealNoise(vec2 p, uint salt) {
    vec2 i = floor(p), f = p - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0), dw = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    ivec2 c = ivec2(i);
    float a = cellRandom(c, salt), b = cellRandom(c + ivec2(1, 0), salt);
    float d = cellRandom(c + ivec2(0, 1), salt), e = cellRandom(c + ivec2(1, 1), salt);
    float k = a - b - d + e;
    return vec3(mix(mix(a, b, w.x), mix(d, e, w.x), w.y), dw.x * (b - a + k * w.y), dw.y * (d - a + k * w.x));
}
vec3 gnawSkinRealistic(vec3 chewed, vec2 uv, vec2 p) {
    const float flesh = 0.4;  // how strongly the picture turns to skin (the old Flesh at 0.35)
    vec2 sp = uv * vec2(uAspect, 1.0);
    // The relief: soft bumps lit from the upper left (the lit side keeps the picture's light, the
    // far side darkens), from the noise's own slope.
    vec3 bump = gnawRealNoise(sp * 22.0, 91u);
    float bumps = bump.x;
    float lit = clamp(0.5 - 0.5 * dot(bump.yz, vec2(-0.7, 0.7)), 0.0, 1.0);
    // Fine creases: two sets of faint slanted grooves, nudged by the bumps, crossing in diamonds.
    float c1 = abs(sin((sp.x * 0.8 + sp.y) * 95.0 + 1.2 * bumps));
    float c2 = abs(sin((sp.x * 0.8 - sp.y) * 80.0 - 1.0 * bumps + 1.3));
    float crease = (1.0 - smoothstep(0.0, 0.3, min(c1, c2))) * (0.4 + 0.6 * bumps);
    // Pores: a small soft dark dot near a random spot of about half the cells.
    vec2 pc = sp * 70.0;
    ivec2 cell = ivec2(floor(pc));
    float r = cellRandom(cell, 93u);
    vec2 at = vec2(fract(r * 7.3), fract(r * 13.1)) * 0.6 + 0.2;
    float pore = (1.0 - smoothstep(0.05, 0.25, length(fract(pc) - at))) * step(0.5, fract(r * 29.7));
    chewed *= max(1.0 - flesh * (0.1 + 0.2 * (1.0 - lit) + 0.08 * bumps + 0.12 * crease), 0.0);
    // Blood under the skin: its shadows, creases and pores go red, not grey.
    float shadow = clamp(1.0 - lit + 0.5 * pore + 0.4 * crease, 0.0, 1.0);
    chewed = mix(chewed, chewed * vec3(0.78, 0.42, 0.4), flesh * 0.45 * shadow);
    return mix(chewed, chewed * vec3(0.5, 0.26, 0.26), flesh * 0.5 * pore);
}
vec3 gnawToothRealistic(vec3 tooth, vec3 light, vec3 tint, float gloss, float flip, vec2 p) {
    if (tooth.x <= 0.0) return vec3(0.0);  // not a tooth here: its colour is never shown
    float shade = cellRandom(ivec2(int(gnawToothCell), 41), 331u);
    float worn = fract(shade * 7.13 + 0.31), stained = fract(shade * 13.7 + 0.59);
    float across = tooth.y, z = tooth.z;
    vec3 c = gnawEnamel(tooth, light, tint, gloss, flip);
    // Each tooth its own shade, warmer and yellower down to the gum (the dentin under thin enamel).
    float warm = (0.4 + 0.6 * shade) * (1.0 - smoothstep(0.05, 0.65, z));
    c *= mix(vec3(1.0), vec3(0.9, 0.8, 0.6), warm) * (0.93 + 0.07 * shade);
    // The tip is a little see-through: greyer and bluer, the dark of the mouth showing in it.
    float thin = smoothstep(0.72, 1.0, z) * (0.6 + 0.4 * smoothstep(0.5, 1.0, abs(across)));
    // (16 Nov 2026, from dental photos) The body reaches into the clear tip as three soft fingers
    // (the mamelons), long on young (cute) teeth and worn short on nasty ones; between them the tip
    // is clear.
    float reach = mix(0.88, 0.96, gnawCute) - 0.1 * gnawNasty;
    float fingers = pow(0.5 + 0.5 * cos(across * kTurn / 0.62), 2.0);
    thin *= 1.0 - 0.8 * fingers * smoothstep(0.62, 0.74, z) * (1.0 - smoothstep(reach - 0.1, reach, z));
    c *= mix(vec3(1.0), vec3(0.66, 0.73, 0.86), thin);
    // The incisal halo: a thin, faintly amber edge right round the tip, light caught in the enamel.
    float halo = smoothstep(0.8, 0.97, abs(across)) * smoothstep(0.78, 0.93, z);
    c = mix(c, light * vec3(1.0, 0.93, 0.8), 0.45 * halo * (1.0 - 0.5 * gnawNasty));
    // The face: three soft lobes down its length, faint growth lines across it, a fine mottle.
    float lobes = 0.5 + 0.5 * cos(across * kTurn * 0.75);
    float growth = (0.5 + 0.5 * sin(z * 48.0 + across * 2.0)) * smoothstep(0.3, 0.6, z) * (1.0 - thin);
    float mottle = 0.5 + 0.25 * sin(across * 5.1 + z * 7.3 + shade * 40.0) + 0.25 * sin(z * 13.1 - across * 3.7 + worn * 40.0);
    c *= (0.9 + 0.1 * lobes) * (1.0 - 0.035 * growth) * (0.92 + 0.08 * mottle);
    // Where the tooth turns away into the gap beside it, it falls into shadow (not on the clear tip).
    c *= 1.0 - 0.3 * smoothstep(0.72, 1.0, abs(across)) * (1.0 - 0.7 * thin);
    // Wear: some tips are ground flat at a slant, showing a spot of yellow-brown dentin.
    float slant = z + 0.12 * across * (worn - 0.5) * 4.0;
    float facet = smoothstep(0.92, 0.96, slant) * (1.0 - smoothstep(0.32, 0.55, abs(across))) * step(0.55, worn);
    c *= mix(vec3(1.0), vec3(0.9, 0.78, 0.58), 0.6 * facet);
    // Stain between the teeth and along the gum line; nasty teeth are dirtier, cute ones clean.
    float dirt = (0.35 + 0.65 * stained) * (1.0 + 1.4 * gnawNasty) * (1.0 - 0.8 * gnawCute);
    float between = smoothstep(0.6, 1.0, abs(across)) * (1.0 - smoothstep(0.2, 0.7, z));
    float margin = 1.0 - smoothstep(0.0, 0.12, z);
    c *= mix(vec3(1.0), vec3(0.72, 0.58, 0.4), clamp(dirt * (0.5 * between + 0.35 * margin), 0.0, 0.9));
    // Seated in the gum (16 Nov 2026, from dental photos): just under the gum's edge the tooth is its
    // warmest; when nasty a ragged yellow-brown crust of tartar sits there; and a thin wet line of
    // spit catches the light in the corner, broken up along the jaw. (gnawSeat: 0 at the gum's edge,
    // below 0 down the tooth; far below 0 with no gums, where none of this shows.)
    float seat = min(gnawSeat, 0.0);
    float gumsOn = smoothstep(0.0, 0.1, uKnob2.z);  // eased in as the gums (knob 8) first come on
    float collar = exp(seat / 4.0) * gumsOn;
    c *= mix(vec3(1.0), vec3(0.9, 0.74, 0.54), 0.6 * collar);
    // (Its ragged edge and the wet line's breaks hang on the tooth itself, so they ride with the
    // bottom row's grind instead of crawling across it.)
    float ragged = (1.6 + 2.8 * stained) * (0.75 + 0.25 * sin(across * 2.2 + gnawToothCell * 1.7 + worn * 9.0)) + 0.6 * sin(across * 3.0 + worn * 20.0);
    float crust = (1.0 - smoothstep(ragged - 1.2, ragged + 1.2, -seat)) * gnawNasty * (0.45 + 0.55 * stained) * gumsOn;
    c *= mix(vec3(1.0), vec3(0.72, 0.56, 0.3), 0.9 * crust);
    float wl = (seat + 1.7) / 0.45;  // squared by multiplying: pow of a negative is undefined
    float meniscus = exp(-wl * wl) * smoothstep(0.2, 0.9, 0.5 + 0.5 * sin(across * 9.0 + gnawToothCell * 2.3) * sin(across * 4.1 + worn * 11.0)) * gumsOn;
    c = mix(c, light, clamp(0.75 * meniscus * gloss * (1.0 - 0.6 * crust), 0.0, 1.0));
    // A wet glint: a window of light down the face on the lit side, broken up by the mottle and
    // fading at the root and the see-through tip; up to the light, never past it.
    float sx = (across + 0.38 + 0.08 * (shade - 0.5)) / 0.11;  // squared by multiplying (pow of a negative is undefined)
    // (Crisp-edged, with a faint halo round it: wet enamel throws a sharp reflection.)
    // (Its edge never under a pixel and a half, however narrow the tooth: gnawToothDx.)
    float band = clamp(1.5 * gnawToothDx.x / 0.11, 0.25, 0.9);
    float streak = max(1.0 - smoothstep(1.0 - band, 1.0, abs(sx)), 0.3 * exp(-0.35 * sx * sx));
    float glint = streak * smoothstep(0.08, 0.3, z) * (1.0 - smoothstep(0.7, 0.92, z));
    glint *= (0.35 + 0.65 * smoothstep(0.3, 0.7, mottle)) * gloss * 0.7;
    // The row curves away round the jaw (Athron's reference photo, 20 Nov 2026): teeth toward the
    // sides of the screen sit further back, in the mouth's shade, and catch less of the light.
    float aside = smoothstep(0.35, 1.0, abs(p.x) / (0.5 * uAspect));
    c *= 1.0 - 0.3 * aside;
    glint *= 1.0 - 0.6 * aside;
    return mix(c, light, clamp(glint, 0.0, 1.0));
}
vec3 gnawGumRealistic(vec3 ct, vec3 gumDark, vec3 gumLight, float shade, vec2 p) {
    // Its patterns run down the jaw (they hang on p.x and on `shade`, across the band), so they
    // stay on the gum as the jaws move in and out.
    vec3 g = mix(gumDark, gumLight, shade);
    // Fine veins running down to the teeth, darkest where the gum is thin (its edges).
    float v = sin(p.x * 75.0 + 2.5 * sin(p.x * 11.0 + shade * 2.0) + 1.5 * shade);
    float vein = (1.0 - smoothstep(0.0, 0.12, abs(v))) * smoothstep(0.3, 0.9, 0.5 + 0.5 * sin(p.x * 9.0 + 1.0));
    // Stippled like orange peel where it is lit (crossed fine ripples, bent by the veins' wave).
    float stip = 0.5 + 0.5 * sin(p.x * 420.0 + shade * 37.0 + 9.0 * v) * sin(shade * 53.0 - p.x * 170.0 + 5.0 * v);
    // (16 Nov 2026, from dental photos) Healthy gum near the teeth is coral pink, matte and stippled;
    // further back, past a soft line, it turns to the redder, smoother lining where small vessels
    // show. Character's nasty end is sore gum: red to purple-red, reddest at the teeth, the stipple
    // gone smooth and shiny, a swollen rolled edge round each tooth, and blood beading at the edge.
    float seat = max(gnawSeat, 0.0);  // rim widths back from the tooth's edge
    float back = smoothstep(5.0, 8.0, seat);
    float margin = exp(-seat / 3.0);
    float sore = gnawNasty * (0.55 + 0.45 * margin);
    g *= 1.0 - (0.22 + 0.06 * gnawCute) * stip * shade * (1.0 - gnawNasty) * (1.0 - 0.7 * back);
    g *= mix(vec3(1.0), vec3(0.85, 0.5, 0.56), 0.7 * back);
    g = mix(g, g * vec3(0.55, 0.2, 0.26), min(0.55 * vein * (1.0 - 0.6 * shade) * (1.0 + 0.9 * back), 0.9));
    g *= mix(vec3(1.0), vec3(0.92, 0.42, 0.6), 0.7 * sore);
    // The swollen edge: the gum's rim (shared code draws its shape) goes an angry red.
    float rl = (seat - 1.2) / 1.1;  // squared by multiplying: pow of a negative is undefined
    float roll = exp(-rl * rl) * gnawNasty;
    g *= mix(vec3(1.0), vec3(1.0, 0.55, 0.6), 0.6 * roll);
    // Wet: a shine along its lit top, broken by the stipple (smooth on sore gum); up to the
    // gum's own light (gnawGumLight), never past it.
    float wet = smoothstep(0.7, 1.0, shade) * mix(0.4 + 0.6 * stip, 0.9, gnawNasty) * 0.55;  // the wetness Drool's starting place gave (the drool is gone)
    g = mix(g, vec3(1.0), clamp(wet, 0.0, 1.0));
    // Blood beading on the edge here and there, dark and filled, a little longer than wide.
    float bead = floor(p.x * 45.0), br = cellRandom(ivec2(int(bead), 5), 337u);
    vec2 bd = vec2((p.x * 45.0 - bead - 0.3 - 0.4 * br) * 1.4, (seat - 0.3 - 0.8 * fract(br * 7.3)) / 2.6);
    float blood = gnawNasty * step(0.7, br) * (1.0 - smoothstep(0.25, 0.4, length(bd)));
    // (17 Nov 2026, Athron's "Yes" to gums with a colour of their own: lit like the teeth by
    // gnawGumLight, not a tint on the picture under it, which went near black on a dark picture.)
    return gnawGumLight * mix(g, vec3(0.42, 0.02, 0.04), 0.9 * blood);
}
// ---- REALISTIC: end -------------------------------------------------------------------------

// ---- CLAY: begin (owned by the Clay texture thread) -----------------------------------------
// Clay (15 Nov 2026, Athron: "Or made of clay like stop motion"; 16 Nov: "the teeth are supposed to
// look like clay, not the entire image" and "I just want the clay texture", moving smoothly). The
// teeth and gums are modelling clay: solid, soft and lumpy, with pressed fingertips, a faint waxy
// sheen, pink smudges near the gum and a few specks, lit by the picture's gathered light; the
// chewed picture itself is left as it is. Only darkens: every shade is the picture's own light
// times a number no more than 1 (horror-fx-bounds). Its clock is the plain clock (no held poses).
const float kClayEdge = 0.3;    // how soft a clay tooth's edge is, against 1 as it was: clay is cut crisp
const float kRealEdge = 1.0;    // and Realistic's (the Gnaw thread's to change)
vec3 gnawClayNoise(vec2 p, uint salt) {  // smooth noise 0..1 (.x) and its slope (.yz)
    vec2 i = floor(p), f = p - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 dw = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    ivec2 c = ivec2(i);
    float a = cellRandom(c, salt), b = cellRandom(c + ivec2(1, 0), salt);
    float d = cellRandom(c + ivec2(0, 1), salt), e = cellRandom(c + ivec2(1, 1), salt);
    float k = a - b - d + e;
    return vec3(mix(mix(a, b, w.x), mix(d, e, w.x), w.y), dw * vec2(b - a + k * w.y, d - a + k * w.x));
}
// Clay moves smoothly (16 Nov 2026, Athron: "the clay, despite being stop motion-like, must be
// animated smootly. Do not chop it's frame rate to be more like stop motion, I just want the clay
// texture"): no held poses, and the lumps and thumb marks stay put.
float gnawClockClay(float bites) { return bites; }
vec2 gnawNudgeClay(vec2 p) {
    // Lumpy, hand-made outlines: a broad wobble (one noise's slope, so one look-up serves both
    // ways) and a smaller one.
    vec2 broad = gnawClayNoise(p * 7.0, 243u).yz;
    vec2 f = p * 23.0;
    float fine = sin(f.x + 1.7 * sin(0.61 * f.y)) * sin(0.73 * f.y - 0.9 * f.x);
    // Each tooth rolled by hand, so no two alike: along the jaw, about a tooth apart, some sit
    // longer, some shorter, some lean (smooth along the jaw, so the gum line only waves).
    float along = (p.x / (0.5 * length(vec2(uAspect, 1.0))) * 0.5 + 0.5) * kGnawTeeth[clamp(uChoice2.x, 0, 4)];
    vec2 each = vec2(softNoise(vec2(along, 4.0), 293u), softNoise(vec2(along, 0.0), 307u)) - 0.5;
    return broad * 0.006 + vec2(0.3, 1.0) * fine * 0.003 + each * vec2(0.02, 0.034);
}
// A thumb dent, at most one in each cell of the grid `g` (in cells): a soft oval dish with a low rim
// of pushed-up clay, and the fingerprint's rings in some. Returns its height's slope, in cells.
vec2 gnawClayPrint(vec2 g, uint salt) {
    ivec2 cell = ivec2(floor(g));
    float r1 = cellRandom(cell, salt), r2 = cellRandom(cell + ivec2(31, 17), salt);
    if (r1 <= 0.2) return vec2(0.0);
    float R = mix(0.2, 0.3, r2);
    vec2 centre = vec2(floor(g)) + 0.5 + (vec2(r1, r2) - 0.5) * (1.0 - 3.2 * R) * vec2(1.0, -1.0);
    float ang = r1 * 9.0;
    vec2 d = turn(g - centre, ang) * vec2(1.0, 1.55);
    float r = length(d), u = r / R;
    if (u >= 1.7 || r <= 1e-4) return vec2(0.0);
    float fade = 1.0 - smoothstep(1.35, 1.7, u);  // the rim dies away before the cut, no hard ring
    // The height's slope along the way out from the middle: the dish, its rim, the rings.
    float slope = 4.4 * u * exp(-2.2 * u * u) - 0.3 * (u - 1.15) / 0.045 * exp(-(u - 1.15) * (u - 1.15) / 0.09);
    slope -= (r2 > 0.3 ? 0.9 : 0.35) * sin(u * 44.0) * (1.0 - smoothstep(0.6, 1.25, u));  // the fingerprint's rings
    return slope * fade * mix(0.035, 0.06, r2) / R * turn((d / r) * vec2(1.0, 1.55), -ang);
}
vec3 gnawSkinClay(vec3 chewed, vec2 uv, vec2 p) {
    return chewed;  // the picture stays the picture: only the mouth is clay (Athron, 15 Nov 2026)
}
vec3 gnawToothClay(vec3 tooth, vec3 light, vec3 tint, float gloss, float flip, vec2 p) {
    if (tooth.x <= 0.0) return light;  // no tooth here: not drawn
    float nx = tooth.y;
    // The tooth's own surface, in units about square on it, and each tooth its own (gnawToothCell).
    vec2 c = vec2(nx * 0.5, tooth.z * 1.3);
    vec2 own = vec2(gnawToothCell * 3.7, gnawToothCell * 1.9);
    // Rolled between the fingers: broad lumps and flats, never quite round, and smaller knobs.
    vec3 lump = gnawClayNoise(c * 1.2 + own, 263u);
    vec3 knob = gnawClayNoise(c * 3.1 + own.yx + 9.1, 267u);
    // Thumbs and fingertips pressed in, big and small, each leaving a dish with the print's rings.
    vec2 print = gnawClayPrint(vec2(nx * 0.75 + gnawToothCell * 2.0, tooth.z * 1.3), 271u);
    vec2 tip = gnawClayPrint(vec2(nx * 1.5 + gnawToothCell * 3.0 + 0.4, tooth.z * 2.7 + 0.3), 277u);
    // (Kept gentle: smoothed-over clay, as in Athron's picture of 15 Nov 2026, not rough clay.)
    vec2 bump = lump.yz * 0.75 + knob.yz * 0.12 + (print * 0.55 + tip * 0.3) * vec2(1.0, flip);
    vec3 n = normalize(vec3(nx * 0.9 + bump.x, (0.35 - 0.7 * tooth.z) * flip + bump.y * flip, sqrt(max(1.0 - nx * nx, 0.0)) + 0.4));
    // Matte clay: the light wraps softly round the form, with no hard line between lit and shaded.
    vec3 sun = normalize(vec3(-0.6, 0.45 * flip, 0.62));
    float lit = 0.3 + 0.7 * clamp((dot(n, sun) + 0.15) / 1.15, 0.0, 1.0);
    float rim = 1.0 - 0.4 * pow(abs(nx), 5.0);  // the round sides turn away
    float root = mix(0.55, 1.0, smoothstep(0.0, 0.22, tooth.z));  // pushed into the gum: a soft crease
    // Clay never mixed quite even: faint streaks of a darker, warmer tone swirled through it.
    float streak = 0.5 + 0.5 * sin(8.0 * (c.y + 0.6 * c.x) + 6.0 * lump.x + own.y);
    vec3 clay = vec3(1.0, 0.98, 0.93) * mix(vec3(1.0), vec3(0.95, 0.92, 0.88), 0.4 * streak * streak);
    // A faint waxy sheen, broad and soft, never a sharp glint.
    float sheen = pow(max(dot(n, normalize(vec3(-0.3, 0.35 * flip, 1.0))), 0.0), 6.0) * (0.3 + 0.2 * gloss);
    // Solid clay: lit by the picture's gathered light alone, so the picture never shows through.
    // White clay: the light's colour pulled part way to grey (only ever down, never brighter).
    vec3 solid = gnawToothGather;
    solid = mix(solid, min(solid, vec3(lum(solid) * 1.15)), 0.5);
    vec3 body = solid * clay * (lit * rim * root * 0.95);
    vec3 shown = mix(body, solid * clay, clamp(sheen, 0.0, 1.0));
    // Set in the gum (16 Nov 2026, from clay mouths): white clay pressed against pink picks up its
    // colour, so blotchy pink smudges creep onto each tooth near the gum; dirt sits in the crease
    // just under the gum's edge; and a few specks of dust and darker clay, as on any white plasticine
    // that has been handled. All fixed to the tooth, so nothing changes by itself.
    float seat = min(gnawSeat, 0.0);
    float near = exp(seat / 5.0) * smoothstep(0.0, 0.1, uKnob2.z);  // eased in as the gums (knob 8) come on
    float blotch = gnawClayNoise(vec2(nx * 1.6, seat * 0.35) + own * 1.3, 287u).x;
    float smudge = near * smoothstep(0.3, 0.75, blotch + 0.3 * near);
    shown *= mix(vec3(1.0), vec3(0.95, 0.48, 0.55), 0.95 * smudge);
    float cr = (seat + 0.6) / 0.7;  // squared by multiplying: pow of a negative is undefined
    shown *= 1.0 - 0.55 * exp(-cr * cr) * smoothstep(0.0, 0.1, uKnob2.z);
    vec2 sc = c * 7.0 + own * 5.0;
    float sr = cellRandom(ivec2(floor(sc)), 291u);
    float speck = (1.0 - smoothstep(0.08, 0.2, length(fract(sc) - (fract(sr * vec2(7.3, 13.1)) * 0.6 + 0.2)))) * step(0.94, sr);
    return shown * mix(vec3(1.0), vec3(0.55, 0.5, 0.46), 0.5 * speck);
}
vec3 gnawGumClay(vec3 ct, vec3 gumDark, vec3 gumLight, float shade, vec2 p) {
    // A rolled sausage of pink clay, solid like the teeth: lit by the picture's gathered light (the
    // teeth's own sum; since 17 Nov 2026 the shared gum code gathers it once a spot, where a gum is,
    // instead of this block gathering it again), not by the picture under it.
    vec3 solid = gnawToothGather;
    // Lumps and pressed fingertips along it.
    vec2 c = vec2(p.x * 9.0, shade * 1.1);
    vec3 lump = gnawClayNoise(c * vec2(0.8, 1.0), 281u);
    vec2 print = gnawClayPrint(c * vec2(0.6, 0.9) + vec2(0.0, 0.2), 283u);
    float s = clamp(shade + 0.12 * (lump.x - 0.5) - 0.05 * lump.z - 0.2 * dot(print, vec2(0.45, -0.55)), 0.0, 1.0);
    // (16 Nov 2026, from clay mouths) Smoothed onto the teeth with a finger dragged along the jaw:
    // fine drag lines run along the gum, broken here and there, and the two pinks it was mixed from
    // never quite blend. Its edge against the teeth carries a few flecks of white tooth clay.
    float seat = max(gnawSeat, 0.0);
    float drag = sin(seat * 4.0 + 3.0 * lump.x + 1.3 * sin(p.x * 5.0)) * smoothstep(0.35, 0.7, gnawClayNoise(vec2(p.x * 4.0, seat * 0.3), 289u).x);
    s = clamp(s + 0.07 * drag * (1.0 - smoothstep(3.0, 6.0, seat)), 0.0, 1.0);  // near the teeth, where the finger worked
    // Plain smooth pink, deep enough that the white teeth stand out of it.
    vec3 pink = mix(vec3(0.42, 0.1, 0.16), vec3(0.95, 0.42, 0.5), 0.3 + 0.7 * s);
    float marble = 0.5 + 0.5 * sin(p.x * 21.0 + seat * 0.7 + 4.0 * lump.x);
    pink *= mix(vec3(1.0), vec3(0.94, 0.86, 0.98), 0.5 * marble * marble);
    float fc = floor(p.x * 70.0), fr = cellRandom(ivec2(int(fc), 9), 293u);
    float fleck = step(0.9, fr) * (1.0 - smoothstep(0.12, 0.2 + 0.1 * fract(fr * 3.7), length(vec2(p.x * 70.0 - fc - 0.4 - 0.2 * fract(fr * 9.1), (seat - 0.5 - 2.0 * fract(fr * 5.1)) / 1.5))));
    pink = mix(pink, vec3(0.93, 0.88, 0.84), 0.45 * fleck);
    return solid * pink;
}
// ---- CLAY: end ------------------------------------------------------------------------------

// The morph between them (shared; the texture blocks above never edit this part).
float gnawWCartoon = 0.0, gnawWRealistic = 1.0, gnawWClay = 0.0;
void gnawTextureWeights(float look) {
    gnawWCartoon = clamp(1.0 - 2.0 * look, 0.0, 1.0);
    gnawWClay = clamp(2.0 * look - 1.0, 0.0, 1.0);
    gnawWRealistic = 1.0 - gnawWCartoon - gnawWClay;
}
float gnawClock(float bites) {
    float r = 0.0;
    if (gnawWCartoon > 0.0) r += gnawWCartoon * gnawClockCartoon(bites);
    if (gnawWRealistic > 0.0) r += gnawWRealistic * gnawClockRealistic(bites);
    if (gnawWClay > 0.0) r += gnawWClay * gnawClockClay(bites);
    return r;
}
vec2 gnawNudge(vec2 p) {
    vec2 r = vec2(0.0);
    if (gnawWCartoon > 0.0) r += gnawWCartoon * gnawNudgeCartoon(p);
    if (gnawWRealistic > 0.0) r += gnawWRealistic * gnawNudgeRealistic(p);
    if (gnawWClay > 0.0) r += gnawWClay * gnawNudgeClay(p);
    return r;
}
vec3 gnawSkin(vec3 chewed, vec2 uv, vec2 p) {
    vec3 r = vec3(0.0);
    if (gnawWCartoon > 0.0) r += gnawWCartoon * gnawSkinCartoon(chewed, uv, p);
    if (gnawWRealistic > 0.0) r += gnawWRealistic * gnawSkinRealistic(chewed, uv, p);
    if (gnawWClay > 0.0) r += gnawWClay * gnawSkinClay(chewed, uv, p);
    return r;
}
vec3 gnawTooth(vec3 tooth, vec3 light, vec3 tint, float gloss, float flip, vec2 p) {
    vec3 r = vec3(0.0);
    if (gnawWCartoon > 0.0) r += gnawWCartoon * gnawToothCartoon(tooth, light, tint, gloss, flip, p);
    if (gnawWRealistic > 0.0) r += gnawWRealistic * gnawToothRealistic(tooth, light, tint, gloss, flip, p);
    if (gnawWClay > 0.0) r += gnawWClay * gnawToothClay(tooth, light, tint, gloss, flip, p);
    return r;
}
vec3 gnawGum(vec3 ct, vec3 gumDark, vec3 gumLight, float shade, vec2 p) {
    vec3 r = vec3(0.0);
    if (gnawWCartoon > 0.0) r += gnawWCartoon * gnawGumCartoon(ct, gumDark, gumLight, shade, p);
    if (gnawWRealistic > 0.0) r += gnawWRealistic * gnawGumRealistic(ct, gumDark, gumLight, shade, p);
    if (gnawWClay > 0.0) r += gnawWClay * gnawGumClay(ct, gumDark, gumLight, shade, p);
    return r;
}
// ============================================================================================

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    gnawCrook = uKnob2.y;  // knob 7, saved as "jaw turn", shown as Crooked (16 Nov 2026)
    float character = (uKnob2.w - 0.5) * 2.0;
    float cute = max(-character, 0.0), nasty = max(character, 0.0);
    gnawCute = cute; gnawNasty = nasty;
    gnawTextureWeights(uDetail);
    // Realistic's edges are cut to about a pixel and a half each side (20 Nov 2026, Athron:
    // "realistic is just blurry and not very 'realistic'"; they were a sixth of a tooth wide, about
    // 25 pixels at 1080p): crisp, with just enough softness that they do not shimmer as the jaws
    // move; never softer than before (kRealEdge).
    float jawTeeth = kGnawTeeth[clamp(uChoice2.x, 0, 4)];
    float pxTall = float(textureSize(uPicture, 0).y);
    float edgePx = (0.05 + 0.03 * jawTeeth / 12.0) * length(vec2(uAspect, 1.0)) * pxTall / jawTeeth;
    float realEdge = min(kRealEdge, kRealEdgePx / max(edgePx, 1e-3));
    gnawEdgeSoft = gnawWCartoon * 1.0 + gnawWRealistic * realEdge + gnawWClay * kClayEdge;
    gnawSlopeAA = gnawWRealistic;
    gnawTipAA = gnawWRealistic * 3.0 / pxTall;
    gnawSpacing = length(vec2(uAspect, 1.0)) / jawTeeth;
    // (The bite, the trim of long teeth and the shadows go by the edge as it was, so the teeth meet
    // where they always did, at any screen size.)
    float softEdge = gnawWCartoon * 1.0 + gnawWRealistic * kRealEdge + gnawWClay * kClayEdge;
    float bites = gnawClock(uPhase * 4.0);
    int n = int(floor(bites));
    float t = bites - float(n);
    // A living jaw chews in a phrase, not a metronome (16 Nov 2026, Athron: "Work on the chewing
    // animation ... more lifelike"): one big chomp, two lighter chews, a small last one, then again.
    // Four bites, one turn of the clock, so it comes round without a jump.
    int beat = n & 3;
    float lively = beat == 0 ? 1.0 : (beat == 1 ? 0.68 : (beat == 2 ? 0.82 : 0.6));
    float snap = 0.1 + 0.08 * cute - 0.05 * nasty;
    float shut = 0.42 + snap;
    float bite = gnawBite(t, snap, cute) * lively;
    float chew = extendedReach(uKnob.z, 1.45);
    float count = kGnawTeeth[clamp(uChoice2.x, 0, 4)];

    // The slam: when the jaws meet, the picture jolts and shudders, hardest when nasty.
    float since = max(t - shut, 0.0) * step(shut, t);
    float slam = exp(-since * 13.0) * step(shut, t) * (1.0 - smoothstep(0.9, 1.0, t));
    vec2 jolt = vec2(0.35 * sin(kTurn * 7.0 * since + 1.0), -cos(kTurn * 3.0 * since)) * (0.005 + 0.012 * nasty) * (1.0 - 0.7 * cute) * slam;
    // The grind (in teeth). A chewing loop: the lower jaw swings out to one side as it opens and
    // the side swaps every bite, like a cow's.
    // (16 Nov 2026, Athron: "the teeth don't properly 'Slot together' like a proper bite", "it's
    // overlap that I worry more about": the teeth are back in the middle before the jaws come
    // in, so every tip lands in the gap between two of the other row's, and the drag through the
    // middle while it holds is now the chewed picture's alone, `pictureGrind`; the teeth sat half
    // a tooth to the side when they met, tip on tip, and slid through each other.)
    float hold = clamp((t - shut) / (0.74 - shut), 0.0, 1.0), back = clamp((t - 0.74) / 0.26, 0.0, 1.0);
    float side = ((n & 1) == 0 ? 0.5 : -0.5) * (0.6 + 0.6 * nasty);
    float grind = side * (t < 0.42 ? sin(kHalfTurn * t / 0.42) : 0.0);
    float pictureGrind = side * (t < 0.42 ? smoothstep(0.0, 0.42, t) : mix(1.0, -0.35, smoothstep(0.0, 1.0, hold)) * (1.0 - smoothstep(0.0, 1.0, back) * step(0.74, t)));

    // The jaws' frame, rocking a little. x across (-1..1 over the screen's diagonal, so the rocking
    // jaws still reach the corners), y up in screen heights from the middle.
    float rock = 0.035 * sin(kTurn * 0.5 * bites + 0.4) * (1.0 + cute);
    float span = 0.5 * length(vec2(uAspect, 1.0));
    vec2 p = turn((uv - 0.5) * vec2(uAspect, 1.0), -rock);
    float x = p.x / span, y = p.y;
    float halfH = 0.5 * (abs(cos(rock)) + abs(sin(rock)) * uAspect);  // the screen's half height across the jaws

    // Where each jaw's gum line is: just past the edge when open, `grip` in at a full bite.
    float teethLen = mix(0.08, 0.26, uKnob.x) * pow(12.0 / count, 0.45);
    // (And Realistic's tips: they faded over a twelfth of the tooth's length.)
    gnawTipSoft = gnawWCartoon + gnawWClay;
    // (17 Nov 2026, Athron: "gums don't scale properly with the type of teeth or shape of jaw": the
    // gums grow and shrink with the teeth, so long teeth or six big ones have deep gums and short
    // teeth or twenty-one small ones slim gums; they were one size for every jaw.)
    float gumScale = clamp(pow(teethLen / 0.17, 0.8), 0.45, 1.8);
    float gumBand = mix(0.0, 0.11, uKnob2.z) * (1.0 + 0.4 * nasty) * gumScale;
    float shape = mix(uKnob.y, min(uKnob.y, 0.32), cute);
    // The jaws stop where the teeth meet (16 Nov 2026, see the grind). Two neighbouring teeth, one
    // from each row, half a tooth apart, touch where their half widths add up to the room between
    // them: blocks meet tip to tip; rounded teeth part way in, both at once; points and fangs slide
    // in until a tip reaches the other's side. `meet` is how far apart the gum lines are then.
    // Leaning teeth (the wild end of Teeth, nasty, Crooked) leave less room between, down to tip on
    // tip; long ones are trimmed to fit a gap (Athron's card pick "Shorten the long teeth": they
    // used to prop the jaws open, so nasty and crooked bites closed less).
    vec3 form = gnawToothForm(shape);
    float wild = max(smoothstep(0.7, 1.0, shape), 0.8 * nasty);
    float room0 = max(0.5 - 0.7 * (0.05 + 0.03 * count / 12.0) * softEdge - 0.16 * wild - 0.5 * gnawCrook, 0.0);
    float wideMost = form.y * mix(1.0, 1.1, gnawCrook);
    float sMid = pow(max(1.0 - pow(min(0.5 * room0 / wideMost, 1.0), form.x), 0.0), 1.0 / form.x);  // both in, halfway
    float sSide = pow(max(1.0 - pow(min(room0 / wideMost, 1.0), form.x), 0.0), 1.0 / form.x);  // where a tip meets a side
    float toothLong = teethLen * form.z * (1.0 + 0.3 * nasty) * 1.08;  // a row's longer teeth
    float touch = max(2.0 * sMid, 1.0 + sSide) * toothLong;
    gnawLongest = max(touch - sSide * toothLong, toothLong) * (1.0 - 0.15 * gnawCrook);
    float meet = touch + 0.012 + 0.02 * gnawWClay;
    // (The top jaw is the skull and hardly moves; the lower jaw does the chewing. Chew at its
    // starting place brings the teeth all the way together at the full bite; less stops them short
    // with the picture still between; more meets sooner and squashes harder. At the meeting place
    // the bite eases to a stop instead of a hard corner, never past it.)
    float most = max(halfH + teethLen * 0.15 - gumBand * 0.8 - 0.5 * meet, 0.03);  // teeth too long to fit still let the jaws move a little
    float grip = max(most, 0.0) * chew / 0.65 * bite;
    float give = max(0.04 - abs(grip - most), 0.0) / 0.04;
    grip = min(grip, most) - give * give * 0.01;
    float gumU = halfH - grip * 0.7 + teethLen * 0.15 - gumBand * 0.8, gumD = -halfH + grip * 1.3 - teethLen * 0.15 + gumBand * 0.8;
    float upTipY = gumU - teethLen, dnTipY = gumD + teethLen;

    // Behind the teeth the mouth is dark past the tips (worked out here, before the chewing).
    // (Its edge is soft and wavers, so it never draws a straight line across the screen.)
    float waver = 0.025 * (softNoise(vec2(x * 6.0, 3.0), 109u) - 0.5);
    float behind = max(smoothstep(upTipY - 0.03, upTipY + 0.07, y + waver), 1.0 - smoothstep(dnTipY - 0.07, dnTipY + 0.03, y - waver));

    // (Teeth, gums and the dark behind them stand where they are, not in the squeezed picture.)
    vec3 ct = fetch(uPicture, clamp(uv + jolt, vec2(0.0), vec2(1.0))).rgb;


    // The jaws: gums (knob 8) along each, the teeth hanging from them, each tooth throwing a soft
    // shadow down onto what lies under it so its outline stands off the picture.
    float aa = 2.4 / float(textureSize(uPicture, 0).y);
    float drop = 0.018 + 0.012 * teethLen / 0.17;
    // (No tooth reaches past the longest a tooth may be, gnawLongest (the long ones are trimmed to
    // it), with a little room: the middle of the mouth skips them. 18 Nov 2026, for speed: it was
    // 2.6 tooth lengths, most of the screen.)
    float reachOut = 1.08 * gnawLongest + drop + 0.01;
    // The gum's sizes: how far it sinks over the roots, its rim's width, how far its edge arches,
    // and (18 Nov 2026, for speed) how far from its line anything of it is worked out: from just past
    // the gum's back down to 36 rim widths along the teeth, where what the textures read off gnawSeat
    // has died away.
    float sink = 0.45 * gumBand + 0.012 * gumScale;
    float rimW = 0.005 + 0.04 * gumBand;
    float gumAmp = 0.25 * gumBand * kGnawPapilla, gumNear = sink + 2.0 * gumAmp + 36.0 * rimW, gumBack = 1.2 * gumBand + 0.03;
    // Where the teeth and gums are drawn: the jaw frame, nudged by the texture (lumps, wobble); only
    // near a jaw, where a tooth or gum can be (the nudge is never more than 0.05).
    float jawReach = max(reachOut, gumNear) + 0.05;
    bool nearJaw = (y > gumU - jawReach && y < gumU + gumBack + 0.05) || (y < gumD + jawReach && y > gumD - gumBack - 0.05);
    vec2 jp = nearJaw ? p + gnawNudge(p) : p;
    float jx = jp.x / span, jy = jp.y;
    vec3 up = vec3(0.0), dn = vec3(0.0);
    float shadowU = 0.0, shadowD = 0.0;
    bool nearUp = gumU - jy < reachOut && jy < gumU + aa;  // (a pixel past the root still reads its tooth's across, for Cartoon's ink)
    bool nearDn = jy - gumD < reachOut && jy > gumD - 0.6 * drop - aa;  // (the lower row's shadow starts past its root)
    if (nearUp) up = gnawTeeth(jx, gumU - jy, 0.25, count, shape, teethLen, nasty, 211u);
    if (nearDn) dn = gnawTeeth(jx, jy - gumD, 0.75 + grind, count, shape, teethLen, nasty, 223u);
    // The shadows keep the soft edges they always had (20 Nov 2026: only Realistic's teeth were
    // sharpened; a sharp shadow read as a dark double of each tooth).
    float edgeSharp = gnawEdgeSoft, tipSharp = gnawTipSoft;
    gnawEdgeSoft = softEdge;
    gnawTipSoft = 1.0;
    gnawSlopeAA = 0.0;
    gnawTipAA = 0.0;
    if (nearUp && up.x < 1.0) shadowU = gnawTeeth(jx - 0.08 / count, gumU - jy - drop, 0.25, count, shape, teethLen, nasty, 211u).x;  // (none shows on the tooth itself)
    if (nearDn && dn.x < 1.0) shadowD = gnawTeeth(jx - 0.08 / count, jy - gumD + drop * 0.6, 0.75 + grind, count, shape, teethLen, nasty, 223u).x;
    gnawEdgeSoft = edgeSharp;
    gnawTipSoft = tipSharp;
    gnawSlopeAA = gnawWRealistic;
    gnawTipAA = gnawWRealistic * 3.0 / pxTall;
    vec2 dxUp = vec2(1.0), dxDn = vec2(1.0);
    if (gnawWCartoon > 0.0 || gnawWRealistic > 0.0) {  // the same at every spot, so every spot runs this (fwidth needs it)
        dxUp = vec2(fwidth(up.y), fwidth(up.z));
        dxDn = vec2(fwidth(dn.y), fwidth(dn.z));
    }
    vec3 boneTint = mix(vec3(0.97, 0.92, 0.82), vec3(0.88, 0.8, 0.58), nasty);
    // Behind the teeth the mouth is dark: between the teeth, and the jaw itself past the gums. The
    // picture just under the tips is shadowed.
    vec3 dark = ct * mix(vec3(0.02, 0.003, 0.005), vec3(0.008, 0.001, 0.0015), nasty);  // almost black (Athron, 07:19 UTC 14 Nov)
    // (It stays dark past the tips, under the dark of the mouth: stopping it at the tips drew a thin
    // straight line across the picture there; the same bar as above.)
    float tipShade = min(exp(-max(upTipY - y, 0.0) * 22.0) + exp(-max(y - dnTipY, 0.0) * 22.0), 1.0);

    // (16 Nov 2026: the drool is gone, Athron: "get rid of the drool"; the teeth keep the wetness they
    // had at Drool's starting place.)
    float gloss = 0.675 + 0.3 * cute;
    // Each tooth and gum is shaded only where it is (18 Nov 2026: Cartoon's ink reads the changes
    // across a pixel worked out above and below, gnawToothDx and gnawGumDx; with Cartoon in play
    // every spot used to shade every tooth and gum, for fwidth's sake, and Gnaw ran over its time).
    // The gums' edge (knob 8), worked out before the teeth so the textures can read it (gnawSeat).
    // The gum arches over each root and melts into the dark of the jaw behind it.
    // (16 Nov 2026, from dental photos: real gum comes down to a narrow point between every two
    // teeth, the papilla, and arches round over each tooth; it was a plain wave.)
    // (Its tip rounded off a little, so the point is never a hard corner.)
    // (17 Nov 2026: each arch follows its own tooth's root, gnawGumArch.)
    // (18 Nov 2026, for speed) Worked out only near its own gum: from just past the gum's back down
    // to 36 rim widths along the teeth, where what the textures read off gnawSeat has died away
    // (19 Nov 2026, reader: not quite to nothing: Clay's smudge and Realistic's collar keep under a
    // thousandth there, so a long tooth can carry a step of under a tenth of one 8-bit level. 64 rim
    // widths would close it but cost about 0.05 ms at the blends, so it stays at 36.)
    float archU = 0.0, archD = 0.0;
    bool nearU = gumBand > 0.0 && jy > gumU - gumNear && jy < gumU + gumBack;
    bool nearD = gumBand > 0.0 && jy < gumD + gumNear && jy > gumD - gumBack;
    if (nearU) archU = gumAmp * gnawGumArch(jx, 0.25, count, form.y, 211u);
    if (nearD) archD = gumAmp * gnawGumArch(jx, 0.75 + grind, count, form.y, 223u);
    // (16 Nov 2026, Athron: "Make sure the teeth sit IN the gums": the gum's edge comes down
    // over every root, so no dark shows between a gum and the top of a tooth.)
    float edgeU = jy - (gumU - sink - archU), edgeD = (gumD + sink + archD) - jy;
    // How much of each gum covers this spot (each only near its own line, nearU and nearD).
    float inGumU = 0.0, inGumD = 0.0;
    if (nearU) inGumU = smoothstep(gumU - sink - archU - aa, gumU - sink - archU + aa, jy) * (1.0 - smoothstep(gumU + gumBand * 0.6, gumU + gumBand * 1.2, jy + waver));
    if (nearD) inGumD = (1.0 - smoothstep(gumD + sink + archD - aa, gumD + sink + archD + aa, jy)) * smoothstep(gumD - gumBand * 1.2, gumD - gumBand * 0.6, jy - waver);
    // (18 Nov 2026, for speed) Where a gum covers the spot whole, the roots under it are never seen:
    // their textures and light are not worked out (the gum's mix replaces them exactly).
    bool buried = inGumU >= 1.0 || inGumD >= 1.0;
    bool gathered = false;
    // (18 Nov 2026, for speed) Where the dark behind the teeth covers it whole, the chewed picture
    // never shows, so none of the chewing below is worked out there. (19 Nov 2026) Nor where a
    // tooth covers it whole (a tooth's cover of 1 replaces it exactly), nor where a gum does
    // (buried): the chewing is worked out here, after the jaws' shapes, so it can skip those too.
    vec3 chewed = vec3(0.0);
    if (behind < 1.0 && up.x < 1.0 && dn.x < 1.0 && !buried) {
        // The chewing: the picture between the jaws squashed toward the bite, bulging out sideways, the
        // lower half dragged by the grind, crumpled, and dented under each tooth tip. Earlier bites
        // leave their crumples, fading over three bites.
        float press = clamp(bite, 0.0, 1.0) * clamp(chew, 0.0, 1.45) * (1.0 - 0.4 * cute);
        vec2 q = p;
        // The whole picture is squeezed into the room left between the tips.
        float room = max(0.5 * (upTipY - dnTipY), 0.04), middle = 0.5 * (upTipY + dnTipY);
        q.y = (y - middle) * mix(1.0, halfH / room, 0.9 - 0.3 * cute);
        q.x *= 1.0 - 0.12 * press;
        {
            // Sticky (16 Nov 2026, Athron's pick "Sticky stretch + mash and gulp"): as the jaws let go the picture clings to the teeth and is pulled out like warm
            // cheese, thin near the teeth and still bunched in the middle, then springs back.
            float stick = smoothstep(0.0, 0.12, back) * (1.0 - smoothstep(0.35, 0.6, back)) * step(0.74, t);
            float spring = 0.25 * sin((back - 0.6) / 0.4 * kTurn * 1.5) * exp(-(back - 0.6) * 7.0) * step(0.6, back) * (1.0 - smoothstep(0.9, 1.0, back));
            float v = clamp((y - middle) / room, -1.0, 1.0);
            float column = 0.75 + 0.25 * cos(((x * 0.5 + 0.5) * count + 0.25) * kTurn);
            float pull = (stick * column + spring) * lively;
            float bunched = sign(v) * (1.0 - pow(1.0 - abs(v), 1.0 + 2.2 * max(pull, 0.0))) * (1.0 + min(pull, 0.0));
            q.y += (bunched - v) * room * mix(1.0, halfH / room, 0.9 - 0.3 * cute);
        }
        {
            // Mash and gulp: every bite of the phrase chews the picture to a finer pulp; after the
            // last one it is swallowed (it draws in toward the middle) and comes back whole.
            float chewedSoFar = float(beat) + smoothstep(shut, shut + 0.12, t);
            float gulp = beat == 3 ? smoothstep(0.1, 0.9, back) * step(0.74, t) : 0.0;
            float pulp = chewedSoFar / 4.0 * (1.0 - gulp);
            vec2 grainP = p * vec2(5.0, 4.0) * (1.0 + 0.5 * chewedSoFar);  // finer as it goes, never a jump between bites
            if (pulp > 0.0) q += pulp * 0.07 * (vec2(softNoise(grainP, 131u), softNoise(grainP + 7.3, 137u)) - 0.5) * 2.0;
            q *= 1.0 + 0.3 * sin(gulp * kHalfTurn * 2.0);
        }
        q.x -= pictureGrind * 0.06 * smoothstep(0.08, -0.08, y) * press;
        float crumple = 0.0;
        for (int k = 0; k < 3; ++k) {
            float age = bites - (float(n - k) + shut);
            if (age <= 0.0) continue;
            float fade = exp(-age * 1.1) * (1.0 - smoothstep(1.6, 2.35, age));  // gone before it drops out of the three
            if (fade <= 0.0) continue;  // (gone: its noise is not worked out)
            crumple += fade * (softNoise(vec2(p.x * 7.0, p.y * 3.0) + float((n - k) & 3) * 4.3, 101u) - 0.5);
        }
        q += vec2(0.25, 1.0) * crumple * (0.05 + 0.05 * nasty);
        if (press > 0.0) q += vec2(0.25, 1.0) * 0.02 * press * (softNoise(p * vec2(9.0, 4.0), 103u) - 0.5);
        // Dents: the picture pushed away from the tips pressing into it.
        float tipU = fract((x * 0.5 + 0.5) * count + 0.25) - 0.5, tipD = fract((x * 0.5 + 0.5) * count + 0.75 + grind) - 0.5;
        float dentU = exp(-tipU * tipU * 9.0) * exp(-max(upTipY - y, 0.0) * 18.0) * (1.0 - smoothstep(upTipY, upTipY + 0.05, y));
        float dentD = exp(-tipD * tipD * 9.0) * exp(-max(y - dnTipY, 0.0) * 18.0) * smoothstep(dnTipY - 0.05, dnTipY, y);
        q.y -= (dentU - dentD) * 0.03 * press;
        vec2 a = turn(q, rock) / vec2(uAspect, 1.0) + 0.5 + jolt;
        // Past the picture's edge the squeezed picture folds back on itself (Athron, 15 Nov 2026: "a
        // weird bar across where the image is getting chomped down near the teeth": the edge's last
        // row of pixels used to be smeared out into a streaked band with a straight line along it).
        a = 1.0 - abs(1.0 - abs(a));
        vec3 c = fetch(uPicture, clamp(a, vec2(0.0), vec2(1.0))).rgb;
        chewed = c;

        // Shadow between the jaws as they close; dents darken; nasty tears the picture along the line
        // where the teeth met, and that tear stays a while.
        float between = smoothstep(upTipY + 0.1, upTipY - 0.05, y) * smoothstep(dnTipY - 0.1, dnTipY + 0.05, y);
        chewed *= max(1.0 - 0.35 * press * between - 0.3 * press * (dentU + dentD), 0.0);
        if (nasty > 0.0) {
            float mid = 0.5 * (upTipY + dnTipY) + 0.03 * (softNoise(vec2(x * 9.0, 1.0), 105u) - 0.5);
            float lasting = 0.0;
            for (int k = 0; k < 2; ++k) {
                float age = bites - (float(n - k) + shut);
                if (age > 0.0) lasting = max(lasting, exp(-age * 1.5) * (1.0 - smoothstep(0.9, 1.35, age)));
            }
            // A soft, broken rip: wider and narrower along its length, gone in places, dark red, not black.
            float ragged = 0.01 + 0.03 * softNoise(vec2(x * 14.0, 2.0), 107u);
            float broken = smoothstep(0.3, 0.6, softNoise(vec2(x * 5.0, 4.0), 111u));
            float tear = exp(-pow(abs(y - mid) / ragged, 1.5)) * broken * nasty * clamp(max(press, lasting), 0.0, 1.0);
            chewed = mix(chewed, chewed * vec3(0.3, 0.05, 0.06), 0.8 * tear);
        }

        // The texture's surface on the chewed picture (the fifth control; see "The three textures").
        chewed = gnawSkin(chewed, uv, p);
    }
    vec3 col = mix(chewed * (1.0 - 0.45 * tipShade), dark, behind);
    col *= 1.0 - 0.6 * max(shadowU * (1.0 - up.x), shadowD * (1.0 - dn.x));
    // The teeth's light (15 Nov 2026): the picture's own light gathered from sixteen places across
    // it, leaning hard toward the brightest (each channel's fourth-power mean), so every tooth is
    // the same solid enamel lit by the brightest parts of the picture, instead of a copy of the dark
    // picture under it that melts into the picture beside it. Read only where a tooth shows.
    vec3 toothLight = ct;
    if (up.x + dn.x > 0.0 && !buried) {
        vec3 gather = gnawGatherLight();
        gnawToothGather = gather;
        gathered = true;
        toothLight = mix(gather, max(gather, ct), 0.3);
    }
    gnawSeatW = rimW;
    gnawSeat = gumBand > 0.0 ? edgeD / rimW : -1e4;
    gnawToothCell = floor((jx * 0.5 + 0.5) * count + 0.75 + grind) + 100.0;
    gnawToothDx = dxDn;
    if (dn.x > 0.0 && !buried) col = mix(col, gnawTooth(dn, toothLight, boneTint, gloss, -1.0, p) * 0.92, dn.x);
    gnawToothCell = floor((jx * 0.5 + 0.5) * count + 0.25);
    gnawSeat = gumBand > 0.0 ? edgeU / rimW : -1e4;
    gnawToothDx = dxUp;
    if (up.x > 0.0 && !buried) col = mix(col, gnawTooth(up, toothLight, boneTint, gloss, 1.0, p), up.x);
    if (gumBand > 0.0) {
        // (The gum's arch over each root, how far it sinks over the roots and where its edge sits are
        // worked out above the teeth, for gnawSeat.)
        // (18 Nov 2026, for speed: each row's gum only near its own line, nearU and nearD.)
        float shadeU = 0.0, shadeD = 0.0;
        float gumShadeU = 0.0, gumShadeD = 0.0;  // each gum's thin shadow down onto its teeth; the darker one wins (as before the speed work)
        // The gums' light, gathered only where a gum is (once for both rows; a tooth's sum when one is here).
        if (inGumU + inGumD > 0.0) {
            vec3 gather = gathered ? gnawToothGather : gnawGatherLight();
            gnawToothGather = gather;  // the teeth are drawn by now; Clay's gum reads it
            gnawGumLight = mix(gather, max(gather, ct), 0.3);
        }
        // Seated teeth (16 Nov 2026, Athron: "Add some ridge lines near the teeth and the gums to make
        // them look like they're seated into the gums"): the gum's edge is a raised rolled rim round
        // each root with a crease behind it, and it throws a thin shadow down onto the tooth.
        if (nearU) {
            float rimU = exp(-gnawSq(edgeU / rimW - 0.9)) - 0.8 * exp(-gnawSq(edgeU / rimW - 2.6) * 0.7);
            gumShadeU = up.x * exp(min(edgeU, 0.0) / (rimW * 1.6));
            float acrossU = clamp((jy - gumU + sink) / (gumBand + sink), 0.0, 1.0);
            float lumpU = 0.1 * sin(((jx * 0.5 + 0.5) * count + 0.25) * kTurn);
            shadeU = clamp(sin(acrossU * kHalfTurn) * 0.9 + lumpU + 0.75 * rimU, 0.0, 1.0);
        }
        if (nearD) {
            float rimD = exp(-gnawSq(edgeD / rimW - 0.9)) - 0.8 * exp(-gnawSq(edgeD / rimW - 2.6) * 0.7);
            gumShadeD = dn.x * exp(min(edgeD, 0.0) / (rimW * 1.6));
            float acrossD = clamp((gumD + sink - jy) / (gumBand + sink), 0.0, 1.0);
            float lumpD = 0.1 * sin(((jx * 0.5 + 0.5) * count + 0.75 + grind) * kTurn);
            shadeD = clamp(sin(acrossD * kHalfTurn) * 0.9 + lumpD + 0.75 * rimD, 0.0, 1.0);
        }
        col *= 1.0 - 0.6 * max(gumShadeU, gumShadeD);
        vec3 gumDark = mix(vec3(0.16, 0.03, 0.04), vec3(0.08, 0.01, 0.015), nasty);
        vec3 gumLight = mix(vec3(0.8, 0.42, 0.42), vec3(0.88, 0.56, 0.6), cute);
        vec2 dxGumU = vec2(1.0), dxGumD = vec2(1.0);
        if (gnawWCartoon > 0.0) {  // every spot runs this (fwidth needs it)
            dxGumU = vec2(fwidth(shadeU), fwidth(edgeU / rimW));
            dxGumD = vec2(fwidth(shadeD), fwidth(edgeD / rimW));
        }
        gnawSeat = edgeU / rimW;
        gnawGumDx = dxGumU;
        if (inGumU > 0.0) col = mix(col, gnawGum(ct, gumDark, gumLight, shadeU, p), inGumU);
        gnawSeat = edgeD / rimW;
        gnawGumDx = dxGumD;
        if (inGumD > 0.0) col = mix(col, gnawGum(ct, gumDark, gumLight, shadeD, p), inGumD);
    }
    // The fade is mixed in OkLab, where a tinted colour's way back to the picture can lift a channel
    // a hair past both ends; keep each channel within its two ends.
    return min(fadeIn(base, col, uAmount), max(base, col));
}

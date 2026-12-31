// Trails, pass 1: carry the memory forward one pass. It moves (drift, turn, vortex, zoom,
// zoom by area, warp, and the Twin and Coil styles' folds), is smeared or sharpened, and its
// hue turns. Reads last pass's memory and writes a separate picture, never itself.
out vec4 fragColor;

uniform sampler2D uPrevious;
uniform vec2 uTexel;        // one pixel, in picture coordinates
uniform float uZoom;        // size change this pass, 1 = none
uniform float uAngle;       // turn this pass, radians
uniform vec2 uShift;        // travel this pass, screen heights
uniform vec2 uCentre;       // where the memory zooms and turns about, screen heights from the middle
uniform float uAreaZoom;    // zoom by area this pass (log size change at the middle)
uniform float uVortex;      // extra turn at the middle this pass, radians
uniform int uWarpMode;      // 0 none, 1 a shape's brightness, 2 the mix's lightness
uniform sampler2D uWarpTex;
uniform float uWarp;        // push along the warp source's slopes this pass, screen heights
uniform float uSmear;       // above 0: blur share this pass; below 0: sharpening this pass
uniform vec2 uSmearReach;   // blur reach in picture coordinates
uniform float uHueTurn;     // radians this pass
uniform float uHueSpread;   // radians this pass, varying ring by ring
uniform float uHuePhase;    // 0..1
uniform float uDecay;       // what the carried memory is multiplied by: 1 in the trails loop (the join
                            // decays there); below 1 only in a look fade's afterglow, which has no join
uniform int uStyleCount;    // styles showing: more than one while a style change fades
uniform int uStyle[4];
uniform float uStyleW[4];
uniform vec4 uStyleKnob;    // the style's knobs: .xy the first two, .zw the third and fourth (rest at 0; 13 Nov 2026)
uniform vec2 uStyleKnobEF;  // its fifth and sixth (rest at 0)
uniform vec3 uStyleKnobGHI; // its seventh to ninth (rest at 0; 15 Nov 2026)
uniform vec2 uBeat;         // the tempo (15 Nov 2026): .x beats a second, .y beats since the start, wrapping every 64
uniform float uTime;        // the loop's clock, seconds at Yin-Yang's pace, wraps every 1024 (as the join's; 15 Nov 2026), for a style's slow drift
uniform float uFrames;      // passes of 1/60 s this pass stands for (as the join's), so a style's own move keeps pace at any frame rate
uniform float uLimit;       // brightest the trails can build to (as the join's), for a style that reads the memory's age
uniform vec4 uTwin;         // Mirror's follow light (1.1, 15 Nov 2026): .xy where its middle has moved to (screen
                            // heights from the loop's centre; 0 at rest). The seam glow (.zw) is the join's.

float warpLevel(vec2 uv) {
    vec4 s = texture(uWarpTex, uv);
    return uWarpMode == 1 ? s.r * s.b : lum(s.rgb) / (1.0 + lum(s.rgb));
}

vec2 movePoint(vec2 p) {
    vec2 q = p - uShift - uCentre;
    float r = length(q);
    q = turn(q, -(uAngle + uVortex / (1.0 + 14.0 * r * r)));
    q /= uZoom * exp(uAreaZoom * (0.3 - r) / 0.3);
    q += uCentre;
    if (uWarpMode > 0) {
        vec2 h = 2.0 * uTexel;
        vec2 slope = vec2(warpLevel(vUV + vec2(h.x, 0.0)) - warpLevel(vUV - vec2(h.x, 0.0)),
                          warpLevel(vUV + vec2(0.0, h.y)) - warpLevel(vUV - vec2(0.0, h.y)));
        float steep = length(slope);
        if (steep > 1e-5) q -= uWarp * slope / steep * smoothstep(0.0, 0.04, steep);
    }
    return q;
}

// Which style this copy of the program is built for, or -1 for the copy that holds every style
// (15 Nov 2026; written by the engine after this file, as the join's: docs/design/carry-programs.md).
int soloStyle();

// The loop style recipes' moves (src/styles/, docs/design/style-recipe.md): written after this
// file by the engine, with each recipe's point file; a number without one does not move.
bool recipeStyleMoves(int style);
vec2 recipeStylePoint(int style, vec2 q);

// Twin's third to sixth knobs (13 Nov 2026), only while one is above 0, so at rest Twin folds
// exactly as before. Mirrors (C) turns the one mirror into a kaleidoscope of up to eight; shift (D)
// slides the mirror off the centre, so the loop's zoom builds endless corridors of crystal; turn
// (E) twists what the mirror shows a little each copy, so the copies spiral; ripple (F) bends the
// mirror into waves. With mirrors at 0 it is the same half-plane fold as above, moved and bent;
// a little above 0 the kaleidoscope's widest wedge is that same fold. Thauma's own maths.
vec2 twinWild(vec2 q, float a, vec2 n) {
    vec2 along = vec2(-n.y, n.x);
    float ripple = uStyleKnobEF.y;
    vec2 bend = n * (0.07 * ripple * sin(dot(q, along) * mix(5.0, 22.0, ripple)));
    vec2 centre = n * (0.35 * uStyleKnob.w);
    vec2 r = q + bend - centre;
    vec2 folded;
    bool mirrored;
    if (uStyleKnob.z <= 0.0) {
        float d = dot(r, n);
        mirrored = d < 0.0;
        folded = mirrored ? r - 2.0 * d * n : r;
    } else {
        float wedge = kHalfTurn / (1.0 + 7.0 * uStyleKnob.z);
        float base = a - 0.5 * kHalfTurn;
        float rel = mod(atan(r.y, r.x) - base, 2.0 * wedge);
        mirrored = rel > wedge;
        rel = mirrored ? 2.0 * wedge - rel : rel;
        folded = length(r) * vec2(cos(base + rel), sin(base + rel));
    }
    if (mirrored) folded = turn(folded, 0.35 * uStyleKnobEF.x);
    return folded + centre - bend;
}

// Coil's third to sixth knobs (13 Nov 2026), only while one is above 0. Spiral (C) shears the
// rings into one to five spiral arms, so the copies climb a staircase (a whole number of arms, so
// the spiral closes on itself without a seam); dive (D) slides the copies inwards each pass, an
// endless fall into the tunnel at a steady pace whatever the frame rate (at most about one copy a
// second, so a passing copy can never strobe); corners (E) squares the
// rings and then pinches them into a four-pointed star; flip (F) mirrors every other copy.
// Coil's push (I, 15 Nov 2026, docs/design/carry-ouroboros.md): on the beat the tunnel slides in by
// up to a third of a ring, eased over the first 60% of the beat, as dive does but in steps. Over 120
// beats a minute it pushes every other beat (over 240 every fourth), so it pushes at most twice a
// second and a third of a ring each time, at a top speed (about 1.7 rings a second) that
// leaves room for dive at full beside it: a passing copy can never strobe. The share of a ring this
// pass moves (the ease's slope, times the passes of 1/60 s this pass stands for).
float coilPush() {
    if (uStyleKnobGHI.z <= 0.0 || uBeat.x <= 0.0) return 0.0;
    float every = uBeat.x > 4.0 ? 4.0 : (uBeat.x > 2.0 ? 2.0 : 1.0);
    float t = fract(uBeat.y / every) / 0.6;
    if (t >= 1.0) return 0.0;
    return uStyleKnobGHI.z / 3.0 * 6.0 * t * (1.0 - t) / 0.6 * (uBeat.x / every) * uFrames / 60.0;
}

vec2 coilWild(vec2 q, float outer, float period) {
    float th = atan(q.y, q.x);
    float corner = 1.0;
    if (uStyleKnobEF.x > 0.0) {
        float f = 0.70710678 / cos(mod(th, 0.5 * kHalfTurn) - 0.25 * kHalfTurn);
        corner = pow(f, 4.0 * uStyleKnobEF.x);
    }
    float r = max(length(q) * corner, 1e-6);
    float arms = uStyleKnob.z > 0.0 ? floor(1.0 + 4.0 * uStyleKnob.z) : 0.0;
    float shear = arms * period * th / kTurn;
    float u = log(r / outer) + shear + 0.016 * period * uStyleKnob.w * uFrames;  // at most about one copy a second
    u += period * coilPush();  // the beat's push (I), 0 at rest
    float w = floor(u / period);
    float wrapped = u - period * w - period;
    float wraps = -(w + 1.0);
    float a = th + (uStyleKnob.y - 0.5) * kTurn * wraps;
    if (mod(wraps, 2.0) > 0.5) a = mix(a, -a, uStyleKnobEF.y);
    float back = 1.0;
    if (uStyleKnobEF.x > 0.0) back = pow(0.70710678 / cos(mod(a, 0.5 * kHalfTurn) - 0.25 * kHalfTurn), 4.0 * uStyleKnobEF.x);
    return outer * exp(wrapped - shear) / back * vec2(cos(a), sin(a));
}

// Static's tear (H, 15 Nov 2026; docs/design/carry-static.md): the screen is cut across into
// strips of uneven height, and each strip of the memory slides sideways at a speed of its own, some
// left, some right, some hardly at all, like a picture whose rows have lost their hold. Only the
// memory moves, and only smoothly, each pass a small step: nothing blinks, and the fading memory is
// never folded. The strips are fixed to the screen, so where two meet the trails shear apart.
// Thauma's own maths.
vec2 staticTear(vec2 q) {
    float tear = uStyleKnobGHI.y;
    float row = floor(q.y * 9.0);                              // coarse rows, about a ninth of the height
    float cut = fract(sin(row * 12.9898) * 43758.5453);        // where each coarse row splits in two
    float strip = row * 2.0 + step(cut * 0.8 + 0.1, fract(q.y * 9.0));
    float speed = fract(sin(strip * 78.233 + 1.7) * 43758.5453) * 2.0 - 1.0;
    speed *= smoothstep(0.15, 0.5, abs(speed));                // a few strips hold still
    return q - vec2(0.006 * tear * uFrames * speed, 0.0);    // at most about a third of a height a second
}

// Coil's depth (G) and rainbow (H) (15 Nov 2026, docs/design/carry-ouroboros.md), only while one is
// above 0. How deep a point lies in the tunnel: 0 in the outer ring and beyond it, then one more for
// each ring further in, smoothly (the radius as corners squares it, not the spiral's shear, so there
// is no seam). What the carry takes from `from` into `q` darkens by `depth` and turns round the
// colour wheel by `rainbow` for each ring it falls deeper; never the other way, so nothing can
// brighten or build up. Each inner ring is a copy of the outer one, so a ring k deep ends up k steps
// darker and turned, and stays so: nothing on the memory pulses or cycles.
float coilDeep(vec2 q, float outer, float period) {
    float corner = 1.0;
    if (uStyleKnobEF.x > 0.0) corner = pow(0.70710678 / cos(mod(atan(q.y, q.x), 0.5 * kHalfTurn) - 0.25 * kHalfTurn), 4.0 * uStyleKnobEF.x);
    return max(-log(max(length(q) * corner, 1e-6) / outer) / period - 1.0, 0.0);
}

vec3 coilShade(vec3 c, vec2 q, vec2 from) {
    const float outer = 0.5;
    float period = -log(mix(0.15, 0.8, uStyleKnob.x));
    float fall = max(coilDeep(q, outer, period) - coilDeep(from, outer, period), 0.0);
    if (uStyleKnobGHI.x > 0.0) c *= pow(mix(1.0, 0.4, uStyleKnobGHI.x), fall);
    if (uStyleKnobGHI.y > 0.0) c = turnHue(c, uStyleKnobGHI.y * kHalfTurn * fall);
    return c;
}

// Where a style takes the memory from (only Twin, Coil and recipes with a point file move it).
vec2 stylePoint(int style, vec2 q) {
    if (style == 7) {  // Twin: fold across a turning mirror line, about its middle (moved by follow light)
        float a = uStyleKnob.x * kHalfTurn;
        vec2 n = vec2(cos(a), sin(a));
        q -= uTwin.xy;  // follow light: 0 at rest, so the fold is exactly as before
        if (uStyleKnob.z > 0.0 || uStyleKnob.w > 0.0 || uStyleKnobEF.x > 0.0 || uStyleKnobEF.y > 0.0)
            return mix(q, twinWild(q, a, n), min(1.0, 2.0 * uStyleKnob.y)) + uTwin.xy;
        float d = dot(q, n);
        vec2 folded = d < 0.0 ? q - 2.0 * d * n : q;
        return mix(q, folded, min(1.0, 2.0 * uStyleKnob.y)) + uTwin.xy;
    }
    if (style == 8) {  // Coil: the radius wraps into one ring, so the picture repeats inwards
        const float outer = 0.5;
        float copy = mix(0.15, 0.8, uStyleKnob.x);
        float period = -log(copy);
        if (uStyleKnob.z > 0.0 || uStyleKnob.w > 0.0 || uStyleKnobEF.x > 0.0 || uStyleKnobEF.y > 0.0 || uStyleKnobGHI.z > 0.0)
            return coilWild(q, outer, period);
        float r = max(length(q), 1e-6);
        float u = log(r / outer);
        float wrapped = u - period * floor(u / period) - period;
        float wraps = (wrapped - u) / period;
        float a = atan(q.y, q.x) + (uStyleKnob.y - 0.5) * kTurn * wraps;
        return outer * exp(wrapped) * vec2(cos(a), sin(a));
    }
    if (style == 1) {  // Iris's flow (E, 13 Nov 2026): the trails stream along a slow swirling current
        return q - 0.004 * uStyleKnobEF.x * uFrames * swirl(2.5 * q, 0.0, 0x1fu);
    }
    if (style == 9) {  // Ember's rise (E, 13 Nov 2026): the ghosts float up in wavering columns, like heat
        float up = 0.004 * uStyleKnobEF.x * uFrames;
        q -= vec2(0.5 * up * sin(14.0 * q.y), up);
        if (uStyleKnobGHI.x > 0.0) {
            // Ember's sparks (G, 15 Nov 2026, docs/design/carry-ember.md): every pixel takes its
            // memory from a little way off along its own fixed direction, the further the cooler the
            // ghost is (Ember's lightness falls in a straight line, so it tells the ghost's age). The
            // warmer of here and the far point decides, so black beside a fresh ghost pulls nothing
            // out of it: a fresh ghost stays whole and only a dying one sprays apart into specks.
            // It only moves what is there, never lights anything, and the directions never change,
            // so nothing twinkles of itself.
            float a = kTurn * cellRandom(ivec2(gl_FragCoord.xy), 0x5bu);
            vec2 away = 0.03 * uStyleKnobGHI.x * uFrames * vec2(cos(a), sin(a));
            vec3 here = fetch(uPrevious, toUV(q + uCentre)).rgb, there = fetch(uPrevious, toUV(q - away + uCentre)).rgb;
            float warm = linearToLab(min(max(here, there), vec3(uLimit))).x;
            float cool = 1.0 - min(warm / pow(uLimit, 1.0 / 3.0), 1.0);
            q -= away * cool * sqrt(cool);
        }
        return q;
    }
    if (style == 2 || style == 3 || style == 4) {  // Glint, Shade and Inlay's drip (H, 15 Nov 2026): what the key keeps runs down
        // Each column at its own pace (0.1 to 1 of the top speed, which is Ember's rise), so a kept
        // patch draws out into drips; the side sway is a fixed shape, so nothing flickers.
        float down = 0.004 * uStyleKnobGHI.y * uFrames * (0.55 + 0.45 * sin(17.0 * q.x + 2.3 * sin(7.0 * q.x)));
        return q + vec2(0.15 * down * sin(11.0 * q.y), down);
    }
    if (style == 11) {  // Static's tear (H, 15 Nov 2026; docs/design/carry-static.md)
        return staticTear(q);
    }
    return recipeStylePoint(style, q);
}

vec3 sampleMemory(vec2 q) {
    vec2 uv = toUV(q);
    vec3 c = sharpFetch(uPrevious, uv).rgb;  // copies stay crisp pass after pass
    if (uSmear == 0.0) return c;
    vec2 d = uSmearReach;
    vec3 around = fetch(uPrevious, uv + vec2(d.x, d.y)).rgb + fetch(uPrevious, uv + vec2(-d.x, d.y)).rgb +
                  fetch(uPrevious, uv + vec2(d.x, -d.y)).rgb + fetch(uPrevious, uv + vec2(-d.x, -d.y)).rgb;
    vec3 soft = (c + around) / 5.0;
    if (uSmear > 0.0) return mix(c, soft, uSmear);
    return max(c - uSmear * (c - soft), vec3(0.0));
}

void main() {
    vec2 p = toPlane(vUV);
    vec2 q = movePoint(p);
    // In a copy built for one style, that style alone (its count and number fold to constants, so
    // every other style's move is left out); in the copy that holds every style, those showing.
    int solo = soloStyle();
    int count = solo >= 0 ? 1 : uStyleCount;
    bool moves = false;
    for (int i = 0; i < count; ++i) {
        int s = solo >= 0 ? solo : uStyle[i];
        moves = moves || s == 7 || s == 8 || recipeStyleMoves(s) ||
                ((s == 1 || s == 9) && uStyleKnobEF.x > 0.0) ||  // Iris's flow, Ember's rise
                (s >= 2 && s <= 4 && uStyleKnobGHI.y > 0.0) ||    // Glint, Shade and Inlay's drip
                (s == 9 && uStyleKnobGHI.x > 0.0) ||  // Ember's sparks
                (s == 11 && uStyleKnobGHI.y > 0.0);              // Static's tear
    }
    vec3 m = vec3(0.0);
    if (!moves) m = sampleMemory(q);
    else for (int i = 0; i < count; ++i) {
        int s = solo >= 0 ? solo : uStyle[i];
        vec2 from = stylePoint(s, q - uCentre);
        vec3 c = sampleMemory(from + uCentre);
        if (s == 8 && (uStyleKnobGHI.x > 0.0 || uStyleKnobGHI.y > 0.0)) c = coilShade(c, q - uCentre, from);  // Coil's depth, rainbow
        m += uStyleW[i] * c;
    }
    float hue = uHueTurn + uHueSpread * sin(kTurn * (2.0 * length(p) + uHuePhase));
    fragColor = vec4(turnHue(m, hue) * uDecay, 1.0);
}

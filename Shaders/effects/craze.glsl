// Craze (Surface): the picture is a living skin. A sharp change (a cut, a flash, a hard edge
// sweeping past) wounds it: the skin there swells, tears along a crackle into plates that pull
// apart, and the plates carry the picture with them, so the picture itself is bent and split, not
// drawn over. Through the gaps shows what lies under the skin (dark wet crevices, solid black, or
// the picture's own light oozing along the cracks). While a wound is open it breathes, once a bar,
// its edges writhe a little and each plate twitches on its own; then it knits shut over the heal
// time and the last hairlines fade like a scar. Gentle motion wounds nothing, and a still picture
// is left exactly as it is.
// The kept picture holds how far the crackle has reached at each pixel (red, 0..1), how far the
// wound has opened (green, 0..1) and its age (blue). A shock sets the reach; each frame it spreads
// one kept pixel to its neighbours losing a share (the growth knob), and it heals by the frame's
// time over the heal time, the leak, so with no shocks it always clears. The opening follows the reach a little late
// (it tears open over about half a second and closes as the reach heals), so it clears too.
// The cracks are the walls of a fixed cell pattern (the distance to the nearest cell wall, cells
// jittered and their walls bent by a soft noise). The plates are the cells: each is pushed away
// from the middle of its wound by how far the wound has opened there (the slope of the opening),
// so the middle of a wound swells and its plates part, and turned a little by a slow twitch of its
// own. Lines a pixel and a half wide are drawn fainter on a picture under 1080 lines by its size
// so the cracks weigh the same, and the cells are never under 8 pixels. On a picture under three
// quarters of 1080 lines the skin is drawn four times a pixel and averaged (16 Nov 2026).
// Knob A heal time (2 to 20 s), knob B cell size (1% to 12% of the screen's height: close to the
// old sizes over the lower half, then on to twice the old top of 6%), knob C growth, knob D
// darkness (of the crevices and hairlines), the fifth control the light on the plates' lips.
// Knob 9 Tear (rework, 15 Nov 2026): how far the wounds swell, gape and breathe. At the bottom
// nothing swells or opens and the picture is exactly the old Craze (fine hairlines drawn over a
// still picture, before 15 Nov 2026). Thauma's own (invented 25 Oct 2026, reworked 15 Nov 2026):
// a crack network seeded at stress points, its cells moved as plates by the slope of a kept field.

// How hard this point was shocked in the last twentieth of a second (0..1), both moments from the
// fast history (historyLumNowThen), so still fine detail is still.
// Knob 8 Sensitivity (effect upgrades train I, 13 Nov 2026): how small a shock cracks it. The old
// threshold in the middle; half of it at the right (a gentle cut cracks it), twice it at the left
// (only a hard flash does).
float crazeShock(vec2 uv) {
    vec2 lt = historyLumNowThen(uv, 0.05);
    float sens = exp2((0.5 - uKnob2.z) * 2.0);
    return smoothstep(0.15 * sens, 0.4 * sens, abs(lt.x - lt.y));
}

const float kCrazeAge = 60.0;
float crazeTurns(float age, float turns) { return kTurn * turns * age / kCrazeAge; }

vec4 keepStart(vec2 uv) { return vec4(0.0); }

vec4 keepStep(vec2 uv) {
    vec4 k = texture(uKeep, uv);
    float e = k.r;
    vec2 t = uKeepTexel;
    float near = max(max(texture(uKeep, uv + vec2(t.x, 0.0)).r, texture(uKeep, uv - vec2(t.x, 0.0)).r),
                     max(texture(uKeep, uv + vec2(0.0, t.y)).r, texture(uKeep, uv - vec2(0.0, t.y)).r));
    // A share lost a step, so many steps a 1080-line picture's kept pixel: the reach is the same at any size.
    e = max(max(e, crazeShock(uv)), near * pow(mix(0.9, 0.99, uKnob.z), 1.0 / uPixelScale));
    e -= uKeepDt / mix(2.0, 20.0, uKnob.x);  // the leak: it heals
    e = clamp(e, 0.0, 1.0);
    // The opening follows the reach, a little late: it tears open over about half a second and
    // closes behind the healing reach (its leak is the reach's).
    float open = k.g + (e - k.g) * (1.0 - exp(-2.5 * uKeepDt));
    // The wound's age (blue, seconds, wrapping at kCrazeAge, inside the keep's -64..64): it counts
    // while the crackle is there and goes back to nothing once it has healed. The writhing, the
    // twitches and the flow under the skin run on it, each a whole number of turns in kCrazeAge so
    // the wrap never shows, and a wound moves the same way whenever it is made, at any frame rate.
    // It keeps counting until the opening has shut too, so a closing plate never jerks.
    float age = e > 0.0 || k.g > 1e-3 ? mod(k.b + uKeepDt, kCrazeAge) : 0.0;
    return vec4(e, clamp(open, 0.0, 1.0), age, 0.0);
}

// The cell size, in screen heights: the old 1% to 6% line with a fourth-power term added, so the
// lower half is close to the old sizes and the top reaches 12% (Athron's note, 15 Nov 2026: twice
// the range at the high end). The knob point where a cell is 8 pixels on a 480-line picture is
// where it always was (craze-1).
float crazeCell(float knob) { return 0.01 + 0.05 * knob + 0.06 * knob * knob * knob * knob; }

// How far p (in cells) is from the nearest wall of the jittered cells, in cells: the gap between
// the nearest two cell points' distances, halved, which is the distance to their shared wall.
// `a` and `b` are the nearest two cell points, in cells.
// Knob 7 Pattern (effect upgrades train H, 13 Nov 2026), a list of three crackles: 0 shatter (the
// cell points thrown anywhere in their cells and the walls unbent, so the cracks run long and
// straight, as shattered glass), 1 crackle (the old pattern, the middle of the knob), 2 ice (the
// cells drawn out upward three to one and the walls bent twice as far, as feathers of frost).
float crazeCells(vec2 p, out vec2 a, out vec2 b) {
    vec2 i = floor(p);
    float d1 = 9.0, d2 = 9.0;
    a = p;
    b = p + vec2(1.0, 0.0);
    float spread = uChoice2.y == 0 ? 0.95 : 0.7, inset = 0.5 - 0.5 * spread;
    for (int y = -1; y <= 1; ++y) {
        for (int x = -1; x <= 1; ++x) {
            ivec2 c = ivec2(i) + ivec2(x, y);
            vec2 at = vec2(c) + inset + spread * vec2(cellRandom(c, 0x4372617au), cellRandom(c, 0x7a656421u));
            float d = length(at - p);
            if (d < d1) {
                d2 = d1;
                b = a;
                d1 = d;
                a = at;
            } else if (d < d2) {
                d2 = d;
                b = at;
            }
        }
    }
    return 0.5 * (d2 - d1);
}

float crazeWall(vec2 p) {
    vec2 a, b;
    return crazeCells(p, a, b);
}

float crazeBend() { return uChoice2.y == 0 ? 0.0 : (uChoice2.y == 2 ? 0.7 : 0.35); }

// The crack line at uv, 0..1: a pixel and a half wide whatever the cell size (the old Craze).
float crazeLine(vec2 uv, float cell, float pixel) {
    vec2 p = toPlane(uv) / cell;
    if (uChoice2.y == 2) p.y *= 1.0 / 3.0;
    float bend = crazeBend();
    p += bend * (vec2(softNoise(p * 0.7, 0x62656e64u), softNoise(p * 0.7 + 17.0, 0x77617270u)) - 0.5);
    return 1.0 - smoothstep(0.0, 1.5 * pixel / cell, crazeWall(p));
}

// The old Craze's picture (Tear at the bottom): hairlines with a catch-light, drawn over a still picture.
vec3 crazeHairlines(vec3 base, vec2 uv, float reach, float cell, float pixel) {
    // The line is a pixel and a half wide whatever the size; under 1080 lines it is drawn fainter
    // by the size, so the cracks weigh the same as at 1080 (craze-1).
    float weight = reach * uKnob.w * min(uPixelScale, 1.0);
    float v = crazeLine(uv, cell, pixel) * weight;
    float lit = crazeLine(uv + vec2(-1.5, 1.5) * pixel / vec2(uAspect, 1.0), cell, pixel) * weight;
    vec3 c = base * (1.0 - 0.7 * v) + 0.15 * v * (1.0 - min(base, vec3(1.0)));
    c += 0.2 * uDetail * max(lit - v, 0.0) * (0.3 + min(base, vec3(1.0)));  // a catch-light on one side of each crack
    // Knob 6 Light Through: what the cracks show. The dark hairlines in the middle; to the right
    // the picture's own light comes through the cracks, lit (a crack is a bright line of the
    // picture, up to two and a half times); to the left the cracks are solid black and the
    // catch-light is gone.
    if (uKnob2.x > 0.5 + 1e-4) c = mix(c, base + v * (0.25 + 1.5 * base), (uKnob2.x - 0.5) * 2.0);
    else if (uKnob2.x < 0.5 - 1e-4) c = mix(c, base * (1.0 - v), (0.5 - uKnob2.x) * 2.0);
    return c;
}

// The wound's opening at uv, 0..1, and how fast it climbs towards the wound's middle (its slope,
// per screen height), read across a fiftieth of the screen so the slope is smooth.
float crazeOpen(vec2 uv) { return texture(uKeep, uv).g; }
// The age is read from the nearest kept pixel, never blended: a blend across the wrap (59.9 beside
// 0.1) would give a moment that was never there.
float crazeAge(vec2 uv) {
    ivec2 last = textureSize(uKeep, 0) - 1;
    return texelFetch(uKeep, clamp(ivec2(uv / uKeepTexel), ivec2(0), last), 0).b;
}
vec2 crazeSlope(vec2 uv) {
    const float h = 0.02;
    vec2 dx = vec2(h / uAspect, 0.0), dy = vec2(0.0, h);
    return vec2(crazeOpen(uv + dx) - crazeOpen(uv - dx), crazeOpen(uv + dy) - crazeOpen(uv - dy)) / (2.0 * h);
}

// The picture a plate carries at `plane`, for the plate round cell point `pt` (in cells). Its middle
// on the screen (the bends left out, a small slip on a smooth field), how far its wound has opened
// there, and which way the wound's middle lies. The plate moves as one: pushed out from the
// wound's middle (the picture on it comes from nearer the middle, so the middle swells), adrift on
// a heading of its own that wanders as the wound ages, like a floe, and turned a little by a
// twitch of its own.
vec3 crazePlate(vec2 pt, vec2 plane, float cell, bool ice, float tear, float breath) {
    vec2 centre = vec2(pt.x, ice ? 3.0 * pt.y : pt.y) * cell;
    vec2 centreUV = toUV(centre);
    float plateOpen = crazeOpen(centreUV) * tear, plateAge = crazeAge(centreUV);
    vec2 slope = crazeSlope(centreUV);
    vec2 inward = slope / (length(slope) + 4.0);
    ivec2 plateId = ivec2(floor(pt * 7.0 + 0.5));
    float seed = cellRandom(plateId, 0x74776974u), heading = kTurn * cellRandom(plateId, 0x64726966u);
    float wander = heading + 0.8 * sin(crazeTurns(plateAge, 4.0 + floor(5.0 * seed)) + kTurn * seed);
    vec2 push = inward * plateOpen * cell * (0.55 + 0.15 * breath) + vec2(cos(wander), sin(wander)) * plateOpen * cell * 0.3;
    float twitch = plateOpen * 0.18 * sin(crazeTurns(plateAge, 10.0 + floor(14.0 * seed)) + kTurn * seed);
    vec2 moved = centre + turn(plane - centre, twitch) + push;
    return texture(uPicture, toUV(moved)).rgb;
}

// The skin at uv: the plate there with its lips and hairline, or the gap and what lies under it.
// `reach` and `open` are the pixel's own (read once, at its middle).
vec3 crazeSkin(vec2 uv, float reach, float open, float tear, float cell, float pixel) {
    // The breath: once a bar the open wounds swell and gape a little wider, then ease back.
    float breath = 0.5 - 0.5 * cos(kTurn * uBarPhase);
    float age = crazeAge(uv);

    // The crackle's space: the cells, drawn out for ice, their walls bent by a fixed noise, and
    // where the wound is open the walls writhe slowly as well.
    vec2 plane = toPlane(uv);
    bool ice = uChoice2.y == 2;
    vec2 p = plane / cell;
    if (ice) p.y *= 1.0 / 3.0;
    p += crazeBend() * (vec2(softNoise(p * 0.7, 0x62656e64u), softNoise(p * 0.7 + 17.0, 0x77617270u)) - 0.5);
    float writhe = tear * open * 0.22;
    if (writhe > 1e-4) {
        float round_ = crazeTurns(age, 7.0);
        vec2 q = p * 1.3 + 1.2 * vec2(cos(round_), sin(round_));
        p += writhe * (vec2(softNoise(q, 0x77726974u), softNoise(q + 9.0, 0x68657321u)) - 0.5);
    }
    vec2 a, b;
    float w = crazeCells(p, a, b);  // distance to the nearest wall, in cells
    vec2 n = normalize(b - a + vec2(1e-5, 0.0));  // from this plate towards the wall
    if (ice) n = normalize(vec2(n.x, n.y / 3.0));

    // The plate's picture.
    float soft = pixel / cell;  // a pixel, in cells
    vec3 plate = crazePlate(a, plane, cell, ice, tear, breath);

    // The gap between plates: half its width in cells, wider where the wound is more open, a
    // little wider at the top of each breath.
    float gap = tear * open * (0.6 + 0.4 * breath) * 0.32;
    // The edge's softness never more than the gap itself, so the gap covers the same share of the
    // screen at any picture size and grows from nothing without a jump.
    float edge = min(soft, gap);
    float inGap = gap > 0.0 ? 1.0 - smoothstep(gap - edge, gap + edge, w) : 0.0;
    float deep = clamp(1.0 - w / max(gap, 1e-4), 0.0, 1.0);  // 1 in the middle of the gap

    // The plates' lips: a rim sloping down into the gap, lit on the side that faces up and left and
    // shaded on the other, and a shadow along it.
    float lipWidth = 0.05 + 0.6 * gap;
    float lip = (1.0 - smoothstep(gap, gap + lipWidth, w)) * min(open * tear * 4.0, 1.0);
    float facing = dot(n, normalize(vec2(-1.0, 1.0)));
    plate *= 1.0 + 1.2 * uDetail * lip * facing;
    plate *= 1.0 - 0.45 * uKnob.w * lip * (1.0 - deep);

    // The hairline left where the crackle reached but the wound is shut (and along every lip): a
    // pixel and a half wide, fainter on a small picture, and only ever darker (the old Craze lit it
    // faintly on a dark picture, which read as a grey net laid over it).
    float weight = reach * uKnob.w * min(uPixelScale, 1.0);
    float v = (1.0 - smoothstep(0.0, 1.5 * soft, max(w - gap, 0.0))) * weight;
    plate *= 1.0 - 0.7 * v;

    // Under the skin: the picture softened, with fibres that flow along the crack, darker the deeper.
    vec2 along = vec2(-n.y, n.x);
    float flow = 0.5 + 0.5 * sin(dot(p, along) * 7.0 - crazeTurns(age, 9.0) + 6.0 * softNoise(p * 2.0, 0x6f6f7a65u));
    // Softened by a fixed share of the screen (the second halving's softness on a 1080-line
    // picture, so at 1080 lines it is exactly that halving as before), not by the second halving
    // itself, whose softness is a count of this picture's pixels (craze-1, 16 Nov 2026).
    vec3 under = halvedAt(halvedLevelOf(uBlurSigma[1] * uPixelScale), uv, true);
    vec3 crevice = under * mix(0.55, 0.05, uKnob.w) * (0.6 + 0.8 * flow) * (1.0 - 0.6 * deep);
    // Knob 6 Light Through: the crevices in the middle; solid black to the left; to the right the
    // picture's own light pours through the gaps, brightest in their middle, oozing along them.
    vec3 glow = under * (1.0 + 2.0 * flow) * (0.5 + 0.8 * deep) + 0.08 * flow * deep;
    vec3 inside = uKnob2.x < 0.5 ? crevice * (uKnob2.x * 2.0) : mix(crevice, glow, (uKnob2.x - 0.5) * 2.0);
    // The lips catch a wet glint where the light through is bright.
    float glint = (1.0 - smoothstep(0.0, 2.0 * soft, abs(w - gap))) * max(uKnob2.x - 0.5, 0.0) * 2.0 * open * min(uPixelScale, 1.0);
    plate += glint * 0.6 * under;

    return mix(plate, inside, inGap * reach);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 keep = texture(uKeep, uv).rg;
    float reach = smoothstep(0.1, 0.4, keep.r);
    float tear = uKnob2.w;
    float pixel = 1.0 / float(textureSize(uPicture, 0).y);  // one pixel, in screen heights
    float cell = max(crazeCell(uKnob.y), 8.0 * pixel);  // never under 8 real pixels (craze-1)
    if (tear <= 1e-4) {
        if (reach <= 0.0) return base;
        return fadeIn(base, max(crazeHairlines(base, uv, reach, cell, pixel), vec3(0.0)), uAmount);
    }
    float open = keep.g * reach;
    if (reach <= 0.0 && open <= 1e-4) return base;

    // On a picture under three quarters of 1080 lines the cracks are a pixel or two wide, so the
    // skin is drawn four times a pixel, a quarter of a pixel apart, and averaged: the small
    // picture then matches a bigger one brought down to its size (craze-1, the desktop's red of
    // 16 Nov 2026), where one draw a pixel stepped and shaded in whole pixels.
    vec3 c;
    if (uPixelScale < 0.75) {
        vec2 d = vec2(pixel / uAspect, pixel);
        c = 0.25 * (crazeSkin(uv + vec2(-0.125, -0.375) * d, reach, open, tear, cell, pixel) +
                    crazeSkin(uv + vec2(0.375, -0.125) * d, reach, open, tear, cell, pixel) +
                    crazeSkin(uv + vec2(0.125, 0.375) * d, reach, open, tear, cell, pixel) +
                    crazeSkin(uv + vec2(-0.375, 0.125) * d, reach, open, tear, cell, pixel));
    } else {
        c = crazeSkin(uv, reach, open, tear, cell, pixel);
    }
    // Where the crackle has not reached (reach 0) the picture slides back to itself smoothly.
    c = mix(base, c, smoothstep(0.0, 0.05, reach + open));
    // Just above the bottom of Tear the old hairlines hand over to the new picture, never a jump.
    if (tear < 0.1) c = mix(crazeHairlines(base, uv, reach, cell, pixel), c, smoothstep(0.0, 0.1, tear));
    return fadeIn(base, max(c, vec3(0.0)), uAmount);
}

// Marquee (lamps on the outlines): the picture's outlines lit as a string of separate lamps, like
// a theatre marquee or fairy lights; turned up, the lamps melt together into a neon rope. The
// lamps sit on a hexagonal grid fixed to the screen, 1.2% of the screen's height apart; a lamp is
// lit when the picture has an outline where the lamp stands, so it is either on or off as a
// whole. Each pixel is lit by the three lamps of the grid's triangle it lies in, with a smooth
// bump that reaches no further than the triangle's far corner, so the three are every lamp that
// can reach it and neighbouring lamps add up into one rope with no seams. A slow chase runs
// through the lamps along a spiral round the middle, as a string wound round a tree: a soft
// travelling wave, never on and off. Knob A lamp size (tiny bulbs with gaps, to a continuous
// rope), knob B sensitivity (how faint an outline still lights a lamp), knob C chase (its own
// clock, from still to one wave every two seconds at a lamp), knob D colour (the picture's own
// colour at the lamp at full brightness, warm white, two colours alternating lamp by lamp, or a
// rainbow along the chase). The picture under the lamps dims to 30%. The amount fades it in.
// Ideas after Tinsel by Stoatworks Labs (MIT); Thauma's own maths: the hex grid, the bump and
// the chase are its own, and only the smooth chase is kept (no strobing patterns).
// Lamps apart, in screen heights: 0.012 at the middle of knob 6, lamp spacing (effect upgrades,
// train 4, 12 Nov 2026), as it always was; half that at the left (dense), twice at the right (sparse).
#define kMarqueeSpacing (0.012 * exp2((uKnob2.x - 0.5) * 2.0))
// The picture under the lamps: 0.3 at the middle of knob 7, under light (train 4), as it always was;
// black at the left, the whole picture at the right.
#define kMarqueeUnder (uKnob2.y <= 0.5 ? 0.6 * uKnob2.y : 0.3 + (uKnob2.y - 0.5) * 1.4)
// A lamp's middle, as a share of white, by the fifth control (Lamp Heat): an even soft lamp at the
// left (1: never hollowed into a ring), 2.5 at its middle as before, 5 at the top (marquee-1, 12 Nov
// 2026). Past white the screen shows no more, so above the middle the lamp's glow also draws in
// round its middle (its bump raised to up to the cube): small white-hot bulbs at the top.
#define kMarqueeHot (uDetail < 0.5 ? mix(1.0, 2.5, 2.0 * uDetail) : 5.0 * uDetail)
#define kMarqueeTight (1.0 + 2.0 * max(2.0 * uDetail - 1.0, 0.0))
const float kMarqueeReach = 0.866;    // the furthest a lamp's light reaches, in lamp spacings

float marqueeLight(vec3 c) { return pow(lum(c), 1.0 / 3.0); }

// One lamp at lattice place `cell`: where it stands on the plane, and whether the picture has an
// outline there (0 dark to 1 lit), with the picture's colour there.
vec2 marqueeCentre(ivec2 cell) {
    return kMarqueeSpacing * (vec2(cell.x, 0.0) + vec2(0.5, 0.86602540378) * float(cell.y));
}

vec4 marqueeLamp(ivec2 cell, out vec3 colour) {
    vec2 c = marqueeCentre(cell);
    vec2 uv = toUV(c);
    // The slope of the lightness over a quarter of the spacing either side: four reads, whose
    // mean is the colour at the lamp.
    vec2 h = 0.25 * kMarqueeSpacing / vec2(uAspect, 1.0);
    vec3 l = texture(uPicture, uv - vec2(h.x, 0.0)).rgb, r = texture(uPicture, uv + vec2(h.x, 0.0)).rgb;
    vec3 d = texture(uPicture, uv - vec2(0.0, h.y)).rgb, u = texture(uPicture, uv + vec2(0.0, h.y)).rgb;
    colour = 0.25 * (l + r + d + u);
    float edge = length(vec2(marqueeLight(r) - marqueeLight(l), marqueeLight(u) - marqueeLight(d))) * 4.0;
    float level = mix(0.5, 0.02, uKnob.y);
    return vec4(c, smoothstep(level, level + 0.1, edge), 0.0);
}

vec3 marqueeHue(float h) { return 0.5 + 0.5 * cos(kTurn * (h + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0))); }

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    // The triangle of the hex grid the pixel lies in: lattice steps (1, 0) and (1/2, sqrt 3 / 2).
    vec2 q = p / kMarqueeSpacing;
    float b = q.y / 0.86602540378;
    vec2 g = vec2(q.x - 0.5 * b, b);
    ivec2 i0 = ivec2(floor(g));
    vec2 f = g - vec2(i0);
    ivec2 corner[3];
    corner[0] = i0 + ivec2(1, 0);
    corner[1] = i0 + ivec2(0, 1);
    corner[2] = f.x + f.y < 1.0 ? i0 : i0 + ivec2(1, 1);
    float reach = mix(0.2, 1.2, uKnob.x) / 1.2 * kMarqueeReach * kMarqueeSpacing;
    int palette = uChoice.w;
    vec3 glow = vec3(0.0);
    for (int k = 0; k < 3; ++k) {
        vec3 colour;
        vec4 lamp = marqueeLamp(corner[k], colour);
        float d = length(p - lamp.xy) / reach;
        if (d >= 1.0 || lamp.z <= 0.0) continue;
        float bump = (1.0 - d * d) * (1.0 - d * d);
        // The chase along a spiral: round the middle six times a turn, and slowly outwards.
        float s = atan(lamp.y, lamp.x) / kTurn * 6.0 + length(lamp.xy) / kMarqueeSpacing * 0.15;
        float bright = 0.35 + 0.65 * (0.5 + 0.5 * cos(kTurn * (s - uPhase)));
        vec3 ink;
        if (palette == 0) {
            float top = maxChannel(colour);
            ink = top > 0.02 ? min(colour / top, vec3(1.0)) : vec3(1.0, 0.45, 0.12);
        } else if (palette == 1) {
            ink = vec3(1.0, 0.45, 0.12);  // a warm filament, about 2700 K
        } else if (palette == 2) {
            float top = maxChannel(colour);
            vec3 own = top > 0.02 ? min(colour / top, vec3(1.0)) : vec3(1.0, 0.45, 0.12);
            bool odd = ((corner[k].x + corner[k].y * 2) & 1) == 1;
            ink = odd ? turnHue(own, kHalfTurn) : own;
            ink /= max(maxChannel(ink), 1e-3);
        } else {
            ink = marqueeHue(s / 6.0);
        }
        glow += lamp.z * bright * pow(bump, kMarqueeTight) * (1.0 + (kMarqueeHot - 1.0) * bump * bump) * ink;
    }
    vec3 full = addLight(base * kMarqueeUnder, glow);
    return fadeIn(base, full, uAmount);
}

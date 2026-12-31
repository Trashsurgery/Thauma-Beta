// Trails, loop stages: one stage transforms the carried memory once per pass.
// Every mode is eased in by uStrength (the amount eased: 3% at 10%, half at 50%), scaled by the
// time this pass stands for (uFrames, 1 = 1/60 s), and its two knobs are centred: 0 is the
// mode's plain setting, -2 and 2 the ends (-1 and 1 were the ends before the parameter review;
// every use below stays sensible out to 2). Nothing here changes abruptly from frame to frame.
out vec4 fragColor;

uniform sampler2D uMemory;  // the carried memory
uniform sampler2D uRaw;     // last pass's memory before it was carried (for holds and freezes)
uniform int uMode;          // see StageMode in trails.h
uniform float uStrength;
uniform vec2 uKnob;
uniform float uFrames;
uniform float uTime;        // seconds, wraps every 1024
uniform float uPhase;       // 0..1, the stage's own cycle (Stasis, Tide)
uniform float uRate;        // cycles a second of that cycle (Tide)
uniform vec2 uTexel;        // one pixel, in picture coordinates
uniform float uPixel;       // one pixel at 1080p, in screen heights
// A mode's own picture, drawn just before this pass (engine_trails.cpp stageSideFor): Liquid's
// flow (RG, half size, screen heights a pass), Ferment's chemistry (RG, U and V), Mould's trail
// map (red) or Culture's life field (red). Black for every other mode.
uniform sampler2D uSide;
uniform vec2 uSideTexel;    // one texel of uSide, in picture coordinates
// The third knob and the flavour (both added 18 Oct 2026). Knob C is centred like the others (0 is
// the mode as it always was); flavour 0 is the mode as it always was, 1 to 3 are its other
// characters. With both at 0 every mode below reads exactly as before.
uniform float uKnobC;
uniform int uFlavour;
// Knobs D and E (15 Nov 2026, the stage rework; docs/design/stage-rework.md): x is D, y is E, -2..2 like
// uKnob, 0 at rest. A stage that names them (src/stage_knobs/) fences every new line behind its knob being
// off the middle (`if (uKnobDE.x != 0.0)`), so at rest it runs exactly its old code.
uniform vec2 uKnobDE;
// Where the stage works: 0 everywhere, 1 bright parts, 2 dark parts, 3 edges, 4..7 inside a shape
// (uWhereTex), -1 nowhere (a shape that is not drawn). uWhereSoft 0..1 how soft the boundary is.
uniform int uWhere;
uniform float uWhereSoft;
uniform sampler2D uWhereTex;
// Delay: four pictures of the memory's recent past, oldest last, and which of them are there yet.
uniform sampler2D uTap0;
uniform sampler2D uTap1;
uniform sampler2D uTap2;
uniform sampler2D uTap3;
uniform vec4 uTapOn;
// The stages that listen (26 Oct 2026): what their Sound strip passes on (engine_trails.cpp).
uniform sampler2D uSoundTex;  // 512 x 2: row 0 Lathe's wave (-2..2), row 1 the strip's channels (0..2)
uniform vec4 uSound;          // x the strip's value, y Filings' pole flip (-1..1), z its channels, w the stage's angle (radians)
uniform float uTurn[8];       // Clockwork: each ring's turn this pass (radians); Lathe: [0] its spin this pass
// 26 Oct 2026: Mass and Octaves read the memory's pyramid (half size, with every smaller size as
// its mipmaps, made just before this pass); Drape reads its cloth (Cloth::kW x kH points: rg the
// cloth's move on screen this pass, b its light); Knead reads its dough before the last fold
// (uSideOld) and after it (uSide), and how far the fade between them has got (uFold, 0..1).
uniform sampler2D uPyramid;
uniform sampler2D uCloth;
uniform sampler2D uSideOld;
uniform sampler2D uStrings;   // Harp: 64 x 2, each string's four harmonics now (row 0) and a frame ago (row 1)
uniform float uFold;
// Sandplate: the figure it is leaving (xy) and the one it is forming (zw), each a plate's two
// numbers (m, n), and how far it has gone from the one to the other (0..1, over half a second).
uniform vec4 uPlate;
uniform float uPlateMix;
// The sound modes (26 Oct 2026; engine_trails.cpp): uHeard Scratch's platter speed (x) and read
// head's age (y, seconds), Room's dimming this pass (x, 1 none), mist (y) and echo share (z), or
// Fuse's spark speed (x) and length (y), in screen heights; uSparks Fuse's sparks, each its age in
// seconds (x, under 0 none) and its light (yzw); or Pressure's charge (x), burst age (y) and power
// (z), and how fast a build squeezes (w); or Measure's recall (x), cell (y) and grid (zw);
// or the hit Sandplate's grains jump on (x).
uniform vec4 uHeard;
uniform vec4 uSparks[8];
// Linotype (26 Oct 2026): its page (uSide: a texel a slot, r the letter's rank), the grid (slots
// across and down, how far it has drifted), Ticker's slide, each rank's ink and the letters
// themselves (letters.h: 16 by 6 cells, lightest first).
uniform vec4 uLino;
uniform float uLinoTick;
uniform float uInk[95];
uniform sampler2D uLetters;

vec3 at(vec2 p) { return fetch(uMemory, toUV(p)).rgb; }
vec4 sideAt(vec2 p) { return fetch(uSide, toUV(p)); }

// Average of the point and four around it, `reach` screen heights away.
vec3 soft5(vec2 p, float reach) {
    return (at(p) + at(p + vec2(reach, 0.0)) + at(p - vec2(reach, 0.0)) + at(p + vec2(0.0, reach)) +
            at(p - vec2(0.0, reach))) / 5.0;
}

vec3 brightest8(vec2 p, float reach) {
    vec3 m = at(p);
    for (int i = 0; i < 8; ++i) {
        float a = float(i) * kTurn / 8.0;
        m = max(m, at(p + reach * vec2(cos(a), sin(a))));
    }
    return m;
}

vec3 darkest4(vec2 p, float reach) {
    return min(min(at(p + vec2(reach, 0.0)), at(p - vec2(reach, 0.0))),
               min(at(p + vec2(0.0, reach)), min(at(p - vec2(0.0, reach)), at(p))));
}

float grow(float k, float range) { return exp2(k * range); }

// Flavours: Smoke (as always); Steam (rises faster, spreads wide and pales); Flame (bright parts
// rise fastest along a quick tight flicker, warming); Incense (slow thin ribbons along a broad
// curl, hardly blurred). Knob C cooling: up, the vapour cools to blue-grey and fades as it rises;
// down, it heats to orange.
// Knob D wind (15 Nov 2026, docs/design/stage-rework/vapour.md): down the smoke blows to the left, up to
// the right, straight sideways at the ends. Knob E puffs: up, the rise swells and eases on two slow
// uneven waves (0.25 and 0.45 a second, 1.125 at 2.5 times pace), so the smoke leaves in puffs; down,
// the plume spreads out sideways from its own middle more the higher it climbs, like a mushroom. Both
// only move the memory (each pixel is still read from one place in it), so they add no light.
vec3 vapour(vec2 p, float e, vec2 k) {
    float rise = 0.0035 * grow(k.x, 1.5) * e * uFrames;
    float curl = 0.004 * grow(k.y, 1.5) * e * uFrames;
    float t = min(1.0, e * uFrames);
    vec3 c;
    vec2 up = vec2(0.0, 1.0);
    if (uKnobDE.x != 0.0) {
        float a = clamp(uKnobDE.x, -2.0, 2.0) * kTurn / 8.0;
        up = vec2(sin(a), cos(a));
    }
    if (uKnobDE.y > 0.0) {
        float wave = 0.6 * sin(kTurn * fract(uTime * (256.0 / 1024.0)) + 1.7 * p.x) +
                     0.4 * sin(kTurn * fract(uTime * (461.0 / 1024.0)) - 2.3 * p.x + 1.0);
        rise *= 1.0 + 0.4 * min(uKnobDE.y, 2.0) * wave;
    }
    if (uKnobDE.y < 0.0) {
        vec2 side = vec2(up.y, -up.x);
        float reach = 6.0 * uPixel;
        float l1 = lum(at(p + reach * side)), l0 = lum(at(p - reach * side));
        float lean = (l1 - l0) / (l1 + l0 + 0.02);
        float height = clamp(0.5 + dot(p, up), 0.0, 1.0);
        p += side * (1.0 * min(-uKnobDE.y, 2.0) * rise * height * lean);
    }
    if (uFlavour == 1) {
        vec2 from = p - 1.8 * rise * up - 1.4 * curl * swirl(p * 2.0, uTime * 0.2, 11u);
        c = mix(at(from), soft5(from, 4.0 * uPixel), min(1.0, 0.6 * e * uFrames));
        c = mix(c, vec3(lum(c)) * 1.02, 0.03 * t);
    } else if (uFlavour == 2) {
        float heat = clamp(lum(at(p)) * 1.5, 0.0, 1.0);
        vec2 from = p - rise * (0.4 + 2.0 * heat) * up - 1.6 * curl * swirl(p * 8.0, uTime * 0.9, 13u);
        c = mix(at(from), soft5(from, 1.0 * uPixel), min(1.0, 0.2 * e * uFrames));
        c *= vec3(1.0 + 0.02 * t, 1.0, 1.0 - 0.03 * t);
    } else if (uFlavour == 3) {
        vec2 from = p - 0.5 * rise * up - 2.0 * curl * swirl(p * 1.2, uTime * 0.06, 17u);
        c = mix(at(from), soft5(from, 0.75 * uPixel), min(1.0, 0.08 * e * uFrames));
    } else {
        vec2 from = p - rise * up - curl * swirl(p * 3.0, uTime * 0.15, 11u);
        c = mix(at(from), soft5(from, 1.5 * uPixel), min(1.0, 0.35 * e * uFrames));
    }
    if (uKnobC != 0.0) {
        float w = min(1.0, 0.04 * abs(uKnobC) * t);
        vec3 tint = uKnobC > 0.0 ? vec3(0.55, 0.7, 1.0) * lum(c) * 0.97 : c * vec3(1.15, 0.85, 0.5);
        c = mix(c, tint, w);
    }
    return c;
}

// Ink in water: spreads (a wide soft blur, 6 pixels and 12 pixels at the plain setting) and
// billows along a slow swirl. Strong enough to show within a second at the plain setting.
// Flavours: Ink (as always); Watercolour (pigment pools: the spread only ever darkens, so washes
// pile up dark at their edges); Chroma (red, green and blue spread different distances, so colour
// fringes run ahead of the ink); Marble (a strong fine swirl with little spread: veins). Knob C
// rim: up, a dark ring forms where the ink meets the paper (a coffee ring); down, a bright one.
vec3 bleed(vec2 p, float e, vec2 k) {
    float billow = 0.009 * grow(k.y, 1.5) * e * uFrames;
    float reach = (2.0 + 4.0 * grow(k.x, 1.0)) * uPixel;
    float w = min(1.0, 0.85 * e * uFrames);
    vec2 from;
    vec3 c;
    if (uFlavour == 3) {
        from = p - 2.5 * billow * swirl(p * 4.0, uTime * 0.05, 29u);
        c = mix(at(from), soft5(from, 0.5 * reach), 0.3 * w);
    } else {
        from = p - billow * swirl(p * 1.4, uTime * 0.05, 23u);
        vec3 spread = 0.5 * soft5(from, reach) + 0.5 * soft5(from, 2.0 * reach);
        if (uFlavour == 1) {
            vec3 here = at(from);
            c = mix(here, min(here, spread * 1.02), w);
        } else if (uFlavour == 2) {
            vec3 far = 0.5 * soft5(from, 2.0 * reach) + 0.5 * soft5(from, 4.0 * reach);
            vec3 near = 0.5 * soft5(from, 0.5 * reach) + 0.5 * soft5(from, reach);
            c = mix(at(from), vec3(near.r, spread.g, far.b), w);
        } else {
            c = mix(at(from), spread, w);
        }
    }
    // Knobs D pigment and E paper grain (15 Nov 2026, docs/design/stage-rework/bleed.md). Each only
    // moves the ink between light already in the memory around it, so nothing builds round the loop.
    if (uKnobDE != vec2(0.0)) {
        float t = min(1.0, e * uFrames);
        vec3 here = at(from);
        vec3 n0 = at(from + vec2(reach, 0.0)), n1 = at(from - vec2(reach, 0.0));
        vec3 n2 = at(from + vec2(0.0, reach)), n3 = at(from - vec2(0.0, reach));
        vec3 hi = max(max(max(n0, n1), max(n2, n3)), max(here, c));
        vec3 lo = min(min(min(n0, n1), min(n2, n3)), min(here, c));
        // E up: a fixed paper grain (never re-rolled). Its pits hold a little less light each pass,
        // while the spread keeps filling them from around, so the wash settles darker in the grain
        // (at most about a third darker) and never runs to black. E down: glassy, with crisp fronts: each point is pushed toward
        // the brighter or darker of its neighbours, whichever side of their middle it sits on, gently
        // near the middle (so nothing toggles) and never past them.
        if (uKnobDE.y > 0.0) {
            vec2 g = p / uPixel;  // the paper stays put; the ink moves over it
            float grain = 0.6 * softNoise(g * 0.3, 41u) + 0.4 * softNoise(g * vec2(0.06, 0.12), 43u);
            float pit = smoothstep(0.65, 0.2, grain);
            c *= 1.0 - 0.15 * uKnobDE.y * pit * t;
        } else if (uKnobDE.y < 0.0) {
            vec3 mid = (here + n0 + n1 + n2 + n3) / 5.0;
            float dl = lum(c) - lum(mid), range = lum(hi) - lum(lo);
            float push = smoothstep(0.0, 0.25 * range + 1e-4, abs(dl)) * smoothstep(0.01, 0.05, range);
            c = mix(c, dl > 0.0 ? hi : lo, min(1.0, 0.4 * -uKnobDE.y * t) * push);
        }
        // D up: the colour the spread greys out is put back, up to the strongest colour already
        // around it (never stronger). D down: the ink washes pale toward its own brightest channel.
        float l = lum(c);
        vec3 tint = c - l;
        if (uKnobDE.x > 0.0) {
            float sat = length(tint) / (l + 0.02), keep = 0.0;
            for (int i = 0; i < 5; ++i) {
                vec3 q = i == 0 ? here : i == 1 ? n0 : i == 2 ? n1 : i == 3 ? n2 : n3;
                keep = max(keep, length(q - lum(q)) / (lum(q) + 0.02));
            }
            float gain = sat > 1e-3 ? clamp(keep / sat, 1.0, 3.0) : 1.0;
            c = clamp(l + tint * mix(1.0, gain, min(1.0, 0.5 * uKnobDE.x * t)), vec3(0.0), hi);
        } else if (uKnobDE.x < 0.0) {
            float top = max(c.r, max(c.g, c.b));
            c = mix(c, vec3(mix(l, top, 0.5)), min(1.0, 0.05 * -uKnobDE.x * t));
        }
    }
    if (uKnobC != 0.0) {
        float ring = lum(soft5(from, reach)) - lum(soft5(from, 3.0 * reach));
        c *= max(0.0, 1.0 - 2.0 * uKnobC * min(1.0, e * uFrames) * abs(ring));
    }
    return c;
}

// Flavours: Round (as always); Square (the tunnel is square); Star (a five-pointed tunnel); Wander
// (the tunnel's mouth drifts slowly round the picture). Knob C fog: up, the deep middle fills with
// a soft haze; down, it falls away to black.
vec3 burrow(vec2 p, float e, vec2 k) {
    vec2 q = p;
    if (uFlavour == 3)
        q = p - 0.3 * vec2(softNoise(vec2(uTime * 0.07, 0.0), 37u) - 0.5, softNoise(vec2(0.0, uTime * 0.07), 39u) - 0.5) * 2.0;
    float r = length(q);
    if (uFlavour == 1) r = max(abs(q.x), abs(q.y));
    else if (uFlavour == 2) r = length(q) * (1.0 + 0.35 * cos(5.0 * atan(q.y, q.x) + 0.2 * uTime));
    float depth = 0.012 * grow(k.x, 1.5) * e * uFrames;
    float spiral = 0.03 * k.y * e * uFrames;
    vec2 from = q * (1.0 + depth * 0.25 / (r + 0.08));
    // Knob E bend (15 Nov 2026, docs/design/stage-rework/burrow.md): near the deep end the walls also
    // drift sideways, so the far end settles `bendTo` screen heights to one side (down left, up right,
    // 0.15 a step of the knob) and the tube curves on its way there; the mouth stays put. The drift
    // is a share of the pull, so the curve keeps its shape at any pull; bendPush is the share that
    // balances the pull exactly at bendTo, so the far end lands there.
    float rFog = r;
    if (uKnobDE.y != 0.0) {
        float bendTo = 0.15 * abs(uKnobDE.y);
        float bendPush = bendTo / ((bendTo + 0.08) * (1.0 - smoothstep(0.15, 0.7, bendTo)));
        from.x -= sign(uKnobDE.y) * bendPush * 0.25 * depth * (1.0 - smoothstep(0.15, 0.7, r));
        vec2 deepEnd = q - vec2(sign(uKnobDE.y) * bendTo, 0.0);
        rFog = length(deepEnd);
        if (uFlavour == 1) rFog = max(abs(deepEnd.x), abs(deepEnd.y));
        else if (uFlavour == 2) rFog = length(deepEnd) * (1.0 + 0.35 * cos(5.0 * atan(deepEnd.y, deepEnd.x) + 0.2 * uTime));
    }
    vec3 c = at(turn(from, spiral / (r + 0.15)) + (p - q));
    if (uKnobC != 0.0) {
        float deep = smoothstep(0.35, 0.0, rFog) * min(1.0, 0.06 * abs(uKnobC) * e * uFrames);
        c = mix(c, uKnobC > 0.0 ? soft5(p, 6.0 * uPixel) * 0.9 + 0.04 : vec3(0.0), deep);
    }
    // Knob D wall marks. Up: rings. The walls are marked once, as they cross a circle just inside the
    // top and bottom of the picture, by a tone that swings slowly between light and shade in time;
    // the tunnel itself then carries the marks inward, so they ride the walls at the pull's own
    // speed and their spacing widens with the pull by itself. A point sees at most 922 bands every
    // 1024 seconds of the stage's clock (whole cycles, so the wrap is seamless): 2.25 a second at
    // 2.5x pace, under the flash limit of 3 at any pull. Down: spokes, fixed on the screen, so they
    // never move past a point however fast the tunnel spins. Shade darkens; light only lifts a
    // point towards the brightest of its neighbours (never past 1), so nothing builds round the loop.
    if (uKnobDE.x != 0.0) {
        float marks = 0.5 * abs(uKnobDE.x) * min(1.0, 4.0 * e);
        float tone = 0.0;
        if (uKnobDE.x > 0.0) {
            // The share of this pixel's walls that crossed the circle in this pass (so a slow pull,
            // under a pixel a pass, still marks an even ring rather than scattered dots).
            float ring = 0.46;
            float rq = length(q);
            float moved = max(0.0, length(from) - rq);
            float halfPx = 0.5 * uTexel.y;
            float crossed = clamp((min(rq + halfPx, ring) - max(rq - halfPx, ring - moved)) / (2.0 * halfPx), 0.0, 1.0);
            tone = crossed * sin(kTurn * (922.0 / 1024.0) * uTime);
        } else {
            float spoke = cos(12.0 * atan(q.y, q.x));
            spoke *= spoke * spoke * spoke * spoke;  // narrow spokes, wide plain walls between
            tone = spoke * smoothstep(0.05, 0.25, length(q)) * min(1.0, 0.04 * e * uFrames);
        }
        if (tone < 0.0) {
            c *= 1.0 - 0.75 * marks * -tone;
        } else if (tone > 0.0) {
            float reach = 2.0 * uPixel;
            vec3 near = max(max(at(p + vec2(reach, 0.0)), at(p - vec2(reach, 0.0))),
                            max(at(p + vec2(0.0, reach)), at(p - vec2(0.0, reach))));
            c = mix(c, max(c, min(near, vec3(1.0))), marks * tone);
        }
    }
    return c;
}

// Flavours: Radial (as always: splits out from the middle); Sideways (splits along one line,
// turned by the angle knob); Turn (splits round the middle, so colours orbit); Wave (the split
// direction ripples across the picture). Knob C bands: up, six tinted copies spread into a rainbow
// smear instead of three; down, the green splits too, at right angles to red and blue.
// Knob D split colours (stage rework, 15 Nov 2026): turns the fringe colours round the wheel. Up,
// red goes to orange, yellow, then green at the end (green to teal, cyan, blue; blue to violet,
// magenta, red); down, the other way round. Each channel takes shares of the three split copies
// that add up to one, so no channel is ever brighter than the copies it came from (nothing builds
// round the loop) and a flat area stays exactly its colour. At rest the old lines run.

// The share of each channel for a fringe colour x thirds of a turn round the wheel from red
// (0 red, 1 green, 2 blue, wrapping at 3). The three shares at x, x+1 and x+2 add up to one.
vec3 fringeShare(float x) {
    return max(1.0 - abs(mod(vec3(x) - vec3(0.0, 1.0, 2.0) + 1.5, 3.0) - 1.5), 0.0);
}

// Today's split (red from a, green from b, blue from c) with its three colours turned t thirds.
vec3 turnedSplit(vec3 a, vec3 b, vec3 c, float t) {
    return a * fringeShare(t) + b * fringeShare(t + 1.0) + c * fringeShare(t + 2.0);
}

vec3 spectra(vec2 p, float e, vec2 k) {
    float split = 0.003 * grow(k.x, 1.5) * e * uFrames;
    float r = length(p);
    vec2 dir;
    if (uFlavour == 1) dir = turn(vec2(1.0, 0.0), k.y * 0.5 * kHalfTurn) * 0.8;
    else if (uFlavour == 2) dir = r > 1e-5 ? turn(vec2(-p.y, p.x) / r, k.y * 0.5 * kHalfTurn) * (0.3 + r) : vec2(0.0);
    else if (uFlavour == 3) dir = turn(vec2(1.0, 0.0), sin(6.0 * p.y + 0.3 * uTime) * 1.2 + k.y * 0.5 * kHalfTurn) * 0.8;
    else dir = r > 1e-5 ? turn(p / r, k.y * 0.5 * kHalfTurn) * (0.3 + r) : vec2(0.0);
    if (uKnobC > 0.0) {
        vec3 sum = vec3(0.0), weight = vec3(0.0);
        for (int i = 0; i < 6; ++i) {
            float f = (float(i) - 2.5) / 2.5;
            vec3 tint = max(vec3(1.0 - abs(f + 1.0), 1.0 - abs(f), 1.0 - abs(f - 1.0)), vec3(0.0)) + 0.15;
            if (uKnobDE.x != 0.0) tint = fringeShare(f + 1.0 + 0.5 * uKnobDE.x) + 0.15;
            sum += at(p + dir * split * f * (1.0 + 0.5 * uKnobC)) * tint;
            weight += tint;
        }
        vec3 plain = vec3(at(p - dir * split).r, at(p).g, at(p + dir * split).b);
        if (uKnobDE.x != 0.0) plain = turnedSplit(at(p - dir * split), at(p), at(p + dir * split), 0.5 * uKnobDE.x);
        return mix(plain, sum / weight, min(1.0, 0.5 * uKnobC));
    }
    vec2 side = vec2(-dir.y, dir.x) * split * max(-uKnobC, 0.0);
    if (uKnobDE.x != 0.0) return turnedSplit(at(p - dir * split), at(p + side), at(p + dir * split), 0.5 * uKnobDE.x);
    return vec3(at(p - dir * split).r, at(p + side).g, at(p + dir * split).b);
}

// Flavours: Neon (as always); Wire (thin white lines, the rest sinks away); Relief (embossed
// metal, lit from the top left); Aura (a glow that stands off the edges).
// Neon edges. Past the old ends of its knobs (beyond 1, from the parameter review) the glow and the
// edge width grow half as fast, and the glow keeps to the room left below white, so the far ends
// do not wash the picture pale (fix-up 3); up to the old ends it is exactly as it was.
float pastOldEnd(float k) { return k > 1.0 ? 1.0 + 0.5 * (k - 1.0) : k; }

// Knob C tube colour: the glow's hue turned round the colour wheel (half a turn at either end).
vec3 tubeColour(vec3 hue) { return uKnobC != 0.0 ? turnHue(hue, 0.25 * uKnobC * kHalfTurn) : hue; }

// Knob D fill (15 Nov 2026, docs/design/stage-rework/filament.md): what happens between the lines. Up,
// the insides fade faster, to black at the end (lines only); down, they stop fading, take the tube's
// colour and the lines' light bleeds into them, like a lit sign. Never brighter than the brightest
// of the five points read here, nor 1, so it cannot build round the loop.
vec3 filamentFill(vec3 r, vec3 c, vec3 avg, vec3 tube, float top, float edge, float t) {
    float inside = 1.0 - smoothstep(0.03, 0.25, edge);
    if (uKnobDE.x > 0.0) return r * (1.0 - min(1.0, 0.12 * uKnobDE.x * t) * inside);
    float lit = min(max(max(c.r, max(c.g, c.b)), max(avg.r, max(avg.g, avg.b))), min(top, 1.0));
    vec3 panel = min(tube * lit, vec3(lit));
    return mix(r, max(r, panel), min(1.0, 0.3 * -uKnobDE.x * t) * inside);
}

// Knob E chase: soft bands of light run along the lines, out from the middle (up) or in (down), as a
// chasing sign. The bands always move at 0.75 a second (768 whole bands in the 1024 s clock, so no
// jump when it wraps): at the 2.5x pace that is under 2 passes a second at any point. The knob sets
// how strongly they show, and past half way how narrow they are, never how fast. A lit band is at
// most the brightest of the five points read here, and 1.
vec3 filamentChase(vec2 p, vec3 r, vec3 tube, float top, float edge, float t) {
    float s = abs(uKnobDE.y);
    float band = 0.5 + 0.5 * cos(kTurn * (length(p) / 0.35 - sign(uKnobDE.y) * fract(uTime * 0.75)));
    band = pow(band, 1.0 + 2.0 * max(s - 1.0, 0.0));
    float lit = min(top, 1.0);
    vec3 target = mix(0.35 * r, max(r, min(tube * lit, vec3(lit))), band);
    return mix(r, target, min(1.0, 0.35 * min(s, 1.0) * t) * smoothstep(0.03, 0.25, edge));
}

vec3 filament(vec2 p, float e, vec2 k) {
    float reach = (1.0 + 1.5 * max(pastOldEnd(k.y) + 1.0, 0.0)) * uPixel;
    vec3 c = at(p);
    vec3 l = at(p - vec2(reach, 0.0)), rr = at(p + vec2(reach, 0.0));
    vec3 d = at(p - vec2(0.0, reach)), u = at(p + vec2(0.0, reach));
    float edge = length(vec2(lum(rr) - lum(l), lum(u) - lum(d)));
    vec3 hue = max(max(l, rr), max(max(d, u), c));
    float top = max(max(hue.r, max(hue.g, hue.b)), 1e-3);
    hue /= top;
    float glow = 0.6 * grow(pastOldEnd(k.x), 1.5) * edge;
    float past = clamp(max(k.x, k.y) - 1.0, 0.0, 1.0);  // 0 up to the old ends
    glow *= mix(1.0, clamp(1.0 - lum(c), 0.0, 1.0), past);
    float t = min(1.0, e * uFrames);
    vec3 r;
    if (uFlavour == 1) {
        // Wire: thin white lines over a picture that sinks away.
        float thin = smoothstep(0.08, 0.3, edge) * 0.8 * grow(pastOldEnd(k.x), 1.0);
        hue = mix(vec3(1.0), hue, 0.3);
        r = c * (1.0 - 0.15 * t) + 0.25 * t * thin * tubeColour(hue);
    } else if (uFlavour == 2) {
        // Relief: lit from the top left, the picture turns to embossed metal.
        float shade = (lum(l) + lum(u)) - (lum(rr) + lum(d));
        vec3 metal = vec3(lum(c)) + 1.5 * grow(pastOldEnd(k.x), 1.0) * shade;
        r = mix(c, tubeColour(max(metal, vec3(0.0)) * vec3(1.0, 0.97, 0.9)), 0.15 * t);
    } else if (uFlavour == 3) {
        // Aura: a glow that stands off the edges, not on them.
        vec3 halo = max(soft5(p, 3.0 * reach) - soft5(p, 7.0 * reach), vec3(0.0));
        float h = 2.5 * grow(pastOldEnd(k.x), 1.5) * lum(halo);
        r = c * (1.0 - 0.05 * t) + 0.25 * t * h * tubeColour(hue) * mix(1.0, clamp(1.0 - lum(c), 0.0, 1.0), past);
    } else {
        r = c * (1.0 - 0.08 * t) + 0.25 * t * glow * tubeColour(hue);
    }
    if (uKnobDE.x != 0.0) r = filamentFill(r, c, 0.2 * (c + l + rr + d + u), tubeColour(hue), top, edge, t);
    if (uKnobDE.y != 0.0) r = filamentChase(p, r, tubeColour(hue), top, edge, t);
    return r;
}

vec2 sliceFold(vec2 p, float n, float spin) {
    float slice = kTurn / n;
    float a = atan(p.y, p.x) - spin;
    float local = abs(a - slice * floor(a / slice + 0.5));
    return length(p) * vec2(cos(local + spin), sin(local + spin));
}

// A mirror fold of the plane into cells of `size`: square (Grid), triangle or hexagon.
vec2 gridFold(vec2 p, float size) { return size * (1.0 - abs(1.0 - mod(p / size + 1.0, 2.0))) - 0.5 * size; }

vec2 triFold(vec2 p, float size) {
    vec2 q = p / size;
    for (int i = 0; i < 3; ++i) {
        vec2 n = vec2(cos(float(i) * kTurn / 3.0), sin(float(i) * kTurn / 3.0));
        float d = dot(q, n);
        float m = 1.0 - abs(1.0 - mod(d + 1.0, 2.0));
        q += (m - 0.5 - d) * n;
    }
    return q * size;
}

vec2 hexFold(vec2 p, float size) {
    vec2 s = vec2(1.0, 1.7320508);
    vec2 a = mod(p / size, s) - 0.5 * s;
    vec2 b = mod(p / size - 0.5 * s, s) - 0.5 * s;
    vec2 q = dot(a, a) < dot(b, b) ? a : b;
    return sliceFold(q, 6.0, 0.0) * size;
}

vec2 facetFold(vec2 p, float n, float spin) {
    if (uFlavour == 1) return turn(gridFold(turn(p, -spin), 2.0 / n), spin);
    if (uFlavour == 2) return turn(triFold(turn(p, -spin), 2.0 / n), spin);
    if (uFlavour == 3) return turn(hexFold(turn(p, -spin), 1.5 / n), spin);
    return sliceFold(p, n, spin);
}

// Kaleido loop's knob E fold again (15 Nov 2026, docs/design/stage-rework/facet.md): a round middle,
// growing with the knob, folds a second time. Up, it is a smaller kaleidoscope of the same kind inside
// the big one (twice the slices or cells half the size, set between the big one's mirrors and turning
// the other way while knob D spins); down, the middle opens to
// the plain picture, a clear window. Only where each point is read moves (no light is added), and the
// edge of the middle is soft, so it never flashes. Still two reads.
vec3 facetAgain(vec2 p, float n, float n0, float spin, float w) {
    float f = clamp(uKnobDE.y, -2.0, 2.0);
    float r = 0.3 * abs(f);  // the middle's radius, in screen heights: 0.3 at either end of the dial
    float inside = 1.0 - smoothstep(0.55 * r, r, length(p));
    vec2 qa = facetFold(p, n0, spin), qb = facetFold(p, n0 + 1.0, spin);
    if (f > 0.0) {
        float off = 0.25 * kHalfTurn / n;  // its mirrors fall between the big one's, not on them
        qa = mix(qa, facetFold(p, 2.0 * n0, off - spin), inside);
        qb = mix(qb, facetFold(p, 2.0 * n0 + 2.0, off - spin), inside);
    } else {
        qa = mix(qa, p, inside);
        qb = mix(qb, p, inside);
    }
    vec3 a = at(mix(p, qa, w));
    vec3 b = at(mix(p, qb, w));
    return mix(a, b, smoothstep(0.0, 1.0, n - n0));
}

// Flavours: Slices (as always: a kaleidoscope round the middle); Grid (mirrored squares);
// Triangle (mirrored triangles); Honeycomb (mirrored hexagons). Knob C dive: up, the kaleidoscope
// zooms in on itself a little every pass, so it falls inwards for ever; down, it rushes outwards.
// Knob D spin (15 Nov 2026): the mirror turns by itself, by the stage's own cycle (uPhase, a whole
// turn, wound on the CPU in engine_trails.cpp so turning the knob never jumps it); the trails do not.
// Knob E fold again: facetAgain above.
vec3 facet(vec2 p, float e, vec2 k) {
    float n = 6.0 * grow(k.x, 1.0);
    float n0 = floor(n);
    float spin = k.y * kHalfTurn / n;
    if (uKnobDE.x != 0.0) spin += kTurn * uPhase;
    float w = min(1.0, 0.25 * e * e * uFrames);  // folds quickly once past a gentle start
    if (uKnobC != 0.0) p *= 1.0 - 0.006 * uKnobC * e * uFrames;
    if (uKnobDE.y != 0.0) return facetAgain(p, n, n0, spin, w);
    vec3 a = at(mix(p, facetFold(p, n0, spin), w));
    vec3 b = at(mix(p, facetFold(p, n0 + 1.0, spin), w));
    return mix(a, b, smoothstep(0.0, 1.0, n - n0));
}

// Analog camera: a soft tube picture that bulges, gains contrast and takes on a warm cast every
// pass, and whose lag smears bright parts sideways like a camera tube does. The contrast is an
// S-curve on brightness alone (colours keep their hue), pinned at black and white. The warm cast
// stops once a colour is warm, so in a long feedback loop the picture settles to amber instead of
// compounding to red (fix-up 3: the parameter round's doubled warmth flooded the picture red).
// Flavours: Warm tube (as always); Cold tube (settles to cyan blue instead of amber); Night scope
// (green phosphor with a sparkle of grain); Unstable (the picture wobbles and rolls like a tube
// losing its hold). Knob C burn: up, bright parts burn in and linger; down, they bloom outwards.
vec3 vidicon(vec2 p, float e, vec2 k) {
    float t = min(1.0, e * uFrames);
    if (uFlavour == 3) {
        float roll = softNoise(vec2(uTime * 0.4, 0.0), 47u);
        p.x += 0.004 * t * sin(p.y * 40.0 + uTime * 3.0) * (0.3 + roll);
        p.y += 0.006 * t * smoothstep(0.75, 0.95, roll);
    }
    vec2 from = p * (1.0 - 0.016 * t * dot(p, p));
    float soft = clamp(0.5 * (k.y + 1.0), 0.0, 1.5);
    vec3 c = mix(at(from), soft5(from, (1.0 + 3.0 * soft) * uPixel), min(1.0, (0.3 + 0.7 * soft) * t));
    if (uKnobDE.y == 0.0) {
        vec3 lag = at(from - vec2(3.0 * uPixel, 0.0));
        c = max(c, mix(c, lag, 0.5 * t));  // bright parts leave a short smear behind them
    } else {
        // Knob E lag (15 Nov 2026): up, the smear reaches further each pass (3 to 12 pixels, read at one,
        // two and three steps 4 pixels apart, so the tail fills in) and fades a little, so bright parts
        // trail long comet tails that still end; down, the smear thins to none. A tail is the picture
        // beside it, never brighter.
        float lagE = clamp(uKnobDE.y, -1.0, 1.0);
        if (lagE > 0.0) {
            vec2 step = vec2((3.0 + lagE) * uPixel, 0.0);
            vec3 tail = max((1.0 - 0.1 * lagE) * at(from - step),
                            max(0.93 * lagE * at(from - 2.0 * step), 0.95 * lagE * at(from - 3.0 * step)));
            c = max(c, mix(c, tail, (0.5 + 0.3 * lagE) * t));
        } else if (lagE > -1.0) {
            c = max(c, mix(c, at(from - vec2(3.0 * uPixel, 0.0)), 0.5 * (1.0 + lagE) * t));
        }
    }
    float contrast = min(0.2 * grow(k.x, 1.5), 0.5) * t;
    float l = lum(c);
    float u = clamp(l, 0.0, 1.0);
    c *= (l + contrast * (u - 0.35) * u * (1.0 - u)) / max(l, 1e-4);
    // The warm cast lifts red while green is still close to it and cuts blue while it is still
    // strong, so a colour settles at amber (green about half of red, blue about a third of the
    // larger) and never compounds past it to red.
    if (uKnobC > 0.0) c = mix(c, max(c, fetch(uRaw, vUV).rgb * 0.995), min(1.0, 0.5 * uKnobC * t));
    else if (uKnobC < 0.0) c += -0.05 * uKnobC * t * max(soft5(from, 5.0 * uPixel) - 0.6, vec3(0.0));
    if (uKnobDE.x == 0.0) {
        if (uFlavour == 1) {  // the same cast mirrored: settles at cyan blue
            float lift = 0.05 * t * smoothstep(0.35, 0.6, c.g / max(c.b, 1e-3));
            float cut = 0.0625 * t * smoothstep(0.25, 0.5, c.r / max(max(c.b, c.g), 1e-3));
            return max(c * vec3(1.0 - cut, 1.0, 1.0 + lift), vec3(0.0));
        }
        if (uFlavour == 2) {
            float g = lum(c) + 0.02 * t * (cellRandom(ivec2(gl_FragCoord.xy), 89u + uint(uTime * 30.0)) - 0.5);
            return max(mix(c, vec3(0.25, 1.0, 0.35) * g, 0.2 * t), vec3(0.0));
        }
        float lift = 0.05 * t * smoothstep(0.35, 0.6, c.g / max(c.r, 1e-3));
        float cut = 0.0625 * t * smoothstep(0.25, 0.5, c.b / max(max(c.r, c.g), 1e-3));
        return max(c * vec3(1.0 + lift, 1.0, 1.0 - cut), vec3(0.0));
    }
    // Knob D cast (15 Nov 2026): down, the cast fades out (at -100% none: only the tube's softness,
    // contrast, lag and burn); up, it settles deeper (orange instead of amber, deep blue, strong green)
    // by taking away more of the other colours, never by adding light, and still stops short of red.
    float castD = clamp(uKnobDE.x, -1.0, 1.0);
    float keep = 1.0 + min(castD, 0.0), deep = max(castD, 0.0);
    if (uFlavour == 2) {  // up: a stronger tint, lifted back to the picture's brightness (never past its brightest
                          // colour) and with the grain kept as fine as at rest
        float g = lum(c) + 0.02 * t * (cellRandom(ivec2(gl_FragCoord.xy), 89u + uint(uTime * 30.0)) - 0.5) / (1.0 + 1.5 * deep);
        vec3 tint = vec3(0.25, 1.0, 0.35) * g;
        tint = max(tint, min(tint * (1.0 + 0.27 * deep), vec3(max(max(c.r, c.g), c.b))));
        return max(mix(c, tint, keep * (0.2 + 0.3 * deep) * t), vec3(0.0));
    }
    // The warm cast's channels (red, green, blue); Cold tube swaps red and blue.
    vec3 w = uFlavour == 1 ? c.bgr : c;
    float lift = keep * 0.05 * t * smoothstep(0.35, 0.6, w.g / max(w.r, 1e-3));
    float cut = keep * (0.0625 + 0.0625 * deep) * t *
                smoothstep(0.25 - 0.15 * deep, 0.5 - 0.25 * deep, w.b / max(max(w.r, w.g), 1e-3));
    float gcut = 0.04 * deep * t * smoothstep(0.3, 0.55, w.g / max(w.r, 1e-3));
    w = max(w * vec3(1.0 + lift, 1.0 - gcut, 1.0 - cut), vec3(0.0));
    return uFlavour == 1 ? w.bgr : w;
}

// Block hold's knob D, block mix (15 Nov 2026, docs/design/stage-rework/patchwork.md): which block p
// is in once the knob is off the middle, and that block's size and grid origin. Up, some blocks split
// in four (past +100% some quarters split again), so the sizes mix; down, the blocks widen until a
// whole row is one block (at -100%) and the rows hold together like a torn scanline; past -100% the
// rows also thin. `key` is the block's name for its hold noise, apart for each size.
vec2 patchworkCell(vec2 p, float d, inout vec2 size, out vec2 origin, out vec2 key) {
    origin = vec2(0.0);
    if (d < 0.0) {
        float w = min(-d, 1.0);
        size.x *= pow(16.0 / size.x, w);  // at -100% wider than any screen
        size.y *= exp2(-max(-d - 1.0, 0.0));
        origin.x = -0.5 * w * size.x;     // so the screen's middle is no block edge
        vec2 cell = floor((p - origin) / size);
        key = cell;
        return cell;
    }
    vec2 cell = floor(p / size);
    key = cell;
    if (cellRandom(ivec2(cell), 37u) < min(0.75, 0.5 * d)) {
        size *= 0.5;
        cell = floor(p / size);
        key = cell + vec2(311.0, 0.0);
        if (cellRandom(ivec2(cell), 38u) < 0.5 * max(d - 1.0, 0.0)) {
            size *= 0.5;
            cell = floor(p / size);
            key = cell + vec2(0.0, 613.0);
        }
    }
    return cell;
}

// Block hold's knob E, hold on motion (15 Nov 2026): how much the block centred at `mid` changed since
// the last pass, at two points across it (the memory against the last pass's picture).
float patchworkMotion(vec2 mid, vec2 size) {
    vec2 half_ = vec2(0.5 * uAspect, 0.5);
    vec2 q = 0.25 * min(size, 2.0 * half_);
    float m = 0.0;
    for (int i = 0; i < 2; ++i) {
        vec2 s = clamp(mid + (i == 0 ? q : -q), -half_, half_);
        m += dot(abs(at(s) - fetch(uRaw, toUV(s)).rgb), vec3(1.0 / 3.0));
    }
    return 0.5 * m;
}

// Flavours: Hold (as always: blocks freeze); Mosh (held blocks keep sliding the way they were
// going, like a broken video stream); Swap (held blocks show a neighbour's picture); Tile colour
// (held blocks fill flat with their own average colour). Knob C block shape: up, tall strips;
// down, wide ones. Knob D block mix and knob E hold on motion: above.
vec3 patchwork(vec2 p, float e, vec2 k) {
    vec2 size = vec2(48.0 * grow(k.x, 1.0) * uPixel);
    if (uKnobC != 0.0) size *= vec2(exp2(-1.5 * uKnobC), exp2(1.5 * uKnobC));
    vec2 cell = floor(p / size);
    vec2 origin = vec2(0.0), key = cell;
    if (uKnobDE.x != 0.0) cell = patchworkCell(p, uKnobDE.x, size, origin, key);
    float n = softNoise(key * 0.37 + vec2(uTime * 0.25, 0.0), 31u);
    float share = clamp(0.45 + 0.4 * k.y, 0.05, 0.95);
    float hold = e * smoothstep(1.0 - share, 1.0 - share + 0.12, n);
    float freeze = 0.0;
    if (uKnobDE.y != 0.0 && hold > 0.0) {
        // Up: only blocks where the picture moves hold (past +100% smaller moves count). A hold only
        // makes a block look more changed, so it keeps holding until its slow hold noise lets it go and
        // cannot flick between held and live from pass to pass. Down: only blocks where the picture is
        // still hold, and they hold by freezing on the last pass's picture (the flavour's own hold
        // fades out as the knob goes down): a flavour's slide, swap or flat colour would make a held
        // block look changed, let go, look still and hold again every pass (a flicker, seen in the
        // cloud test), but a freeze only ever moves the block part way from the last picture towards
        // the live one, so it cannot swing back and forth.
        float m = patchworkMotion(origin + (cell + 0.5) * size, size) * max(1.0, abs(uKnobDE.y));
        float moving = smoothstep(0.012, 0.06, m), w = min(1.0, abs(uKnobDE.y));
        if (uKnobDE.y > 0.0) {
            hold *= mix(1.0, moving, w);
        } else {
            freeze = hold * w * (1.0 - moving);
            hold *= 1.0 - w;
        }
    }
    vec3 held;
    if (uFlavour == 1) {
        vec2 slide = vec2(cellRandom(ivec2(cell), 33u) - 0.5, cellRandom(ivec2(cell), 34u) - 0.5) * 6.0 * uPixel * uFrames;
        held = at(p - slide);
    } else if (uFlavour == 2) {
        vec2 other = cell + vec2(floor(3.0 * cellRandom(ivec2(cell), 35u)) - 1.0, floor(3.0 * cellRandom(ivec2(cell), 36u)) - 1.0);
        vec2 jump = size;
        // Knob D down: a block wider than the screen would jump off it (and show black), so the
        // sideways jump shrinks as the rows widen; at -100% rows swap only with rows above or below.
        if (uKnobDE.x < 0.0) jump.x *= 1.0 - min(-uKnobDE.x, 1.0);
        held = at(p + (other - cell) * jump);
    } else if (uFlavour == 3) {
        vec2 mid = (cell + 0.5) * size, span = size;
        if (uKnobDE.x != 0.0) mid += origin;
        if (uKnobDE.x < 0.0) {  // knob D down: average the part of a wide block that is on the screen
            vec2 half_ = vec2(0.5 * uAspect, 0.5);
            span = min(size, 2.0 * half_);
            mid = clamp(mid, -half_ + 0.5 * span, half_ - 0.5 * span);
        }
        held = 0.25 * (at(mid + 0.25 * span) + at(mid - 0.25 * span) + at(mid + vec2(0.25, -0.25) * span) +
                       at(mid + vec2(-0.25, 0.25) * span));
    } else {
        held = fetch(uRaw, vUV).rgb;
    }
    vec3 c = mix(at(p), held, hold);
    if (freeze > 0.0) c = mix(c, fetch(uRaw, vUV).rgb, freeze);
    return c;
}

// Knob D stutter (15 Nov 2026, docs/design/stage-rework/stasis.md): how a hold is cut, as the share of
// the freeze (0..1) at `u`, how far through the hold it is (0..1). Down, one hard hold: dead still for
// the whole hold, with a soft start and end of at least a twentieth of a second (and softer again,
// back toward the soft freeze, when the freeze comes more than 3 times a second). Up, the hold breaks
// into 2, then 3, then 4 jerky holds, each letting the loop hop on a little before it grabs again;
// never more than 3 holds a second (the engine makes the freeze come less often to fit them,
// engine_trails.cpp stasisStretch, and this caps them again from the hold's real length), and each
// hop is a soft dip, never a cut. The middle (the soft freeze, `soft`) never reaches here.
float stasisCut(float u, float hold, float soft) {
    float d = uKnobDE.x;
    float seconds = hold / max(uRate, 1e-4);  // how long the hold lasts
    if (d < 0.0) {
        float q = clamp(0.05 / seconds, 0.12, 0.5);
        float hard = smoothstep(0.0, q, u) * smoothstep(0.0, q, 1.0 - u);
        return mix(soft, hard, clamp(-0.5 * d, 0.0, 1.0) * min(1.0, 3.0 / max(uRate, 1e-4)));
    }
    float n = min(2.0 + min(d, 2.0), max(1.0, floor(3.0 * seconds)));
    float n0 = floor(n);
    float f0 = fract(u * n0), f1 = fract(u * (n0 + 1.0));
    float cut0 = smoothstep(0.0, 0.3, f0) * smoothstep(0.0, 0.3, 1.0 - f0);
    float cut1 = smoothstep(0.0, 0.3, f1) * smoothstep(0.0, 0.3, 1.0 - f1);
    return mix(soft, mix(cut0, cut1, n - n0), smoothstep(0.0, 0.25, d));
}

// Flavours: Freeze (as always: the whole picture at once); Ripple (the freeze rolls out in rings);
// Wipe (it sweeps across from left to right); Mosaic (each block on its own beat). Knob C spread:
// up, the freeze starts in the middle and travels outwards; down, from the rim inwards.
vec3 stasis(vec2 p, float e, vec2 k) {
    float hold = clamp(0.5 + 0.4 * k.x, 0.1, 0.9);
    float phase = uPhase;
    float lag = 0.0;
    if (uFlavour == 1) lag = 0.15 * (0.5 + 0.5 * sin(length(p) * 25.0));
    else if (uFlavour == 2) lag = 0.5 * clamp(p.x / uAspect + 0.5, 0.0, 1.0);
    else if (uFlavour == 3) lag = 0.6 * cellRandom(ivec2(floor(p / (40.0 * uPixel))), 79u);
    if (uKnobC != 0.0) lag += 0.3 * uKnobC * (uKnobC > 0.0 ? length(p) : 0.9 - length(p));
    if (lag != 0.0) phase = fract(uPhase - lag);
    float w = phase < hold ? sin(kHalfTurn * phase / hold) : 0.0;
    if (uKnobDE.x != 0.0) return mix(at(p), fetch(uRaw, vUV).rgb, e * (phase < hold ? stasisCut(phase / hold, hold, w * w) : 0.0));
    return mix(at(p), fetch(uRaw, vUV).rgb, e * w * w);
}

// Flavours: Swell (as always); Frost (needles grow along the diagonals, tinged icy); Coral (grows
// only where a slow pattern lets it, so it branches); Bloom (a wide soft halo swells instead of a
// hard edge). Knob C lean: up, the growth climbs upwards; down, it hangs downwards.
// Knobs D and E (15 Nov 2026, docs/design/stage-rework/swell.md), only off their middle. D threshold:
// up, only the brightest parts grow; down, the brightest stop growing and only the dim and middle
// parts spread, so highlights stay sharp. E hollow: up, the flat inside behind a growing front
// darkens, so growth leaves rings; down, the growth fades as it spreads, a soft halo round a solid
// core, so the loop no longer floods with one bright blob. Neither adds light: the growth is still
// held under the brightest neighbour, and hollow only darkens (at most 8% a pass, never in steps).
vec3 swellMore(vec3 c, vec3 grown, float w, float e) {
    float top = max(grown.r, max(grown.g, grown.b));
    float keep = 0.98;
    if (uKnobDE.x > 0.0) {
        float t = 0.3 * uKnobDE.x - 0.08;
        w *= smoothstep(t - 0.08, t + 0.08, top);
    } else if (uKnobDE.x < 0.0) {
        float t = 1.0 - 0.3 * -uKnobDE.x;
        w *= 1.0 - min(1.0, 4.0 * -uKnobDE.x) * smoothstep(t, t + 0.16, top);
    }
    if (uKnobDE.y < 0.0) keep *= 1.0 + 0.08 * uKnobDE.y;
    vec3 r = mix(c, max(c, keep * grown), w);
    if (uKnobDE.y > 0.0) {
        float front = smoothstep(0.0, 0.3, 1.0 - max(c.r, max(c.g, c.b)) / max(top, 0.001));
        r *= 1.0 - min(1.0, 0.04 * uKnobDE.y * e * uFrames) * (1.0 - front);
    }
    return r;
}

vec3 swell(vec2 p, float e, vec2 k) {
    float reach = (1.0 + 1.5 * max(k.x + 1.0, 0.0)) * uPixel;
    vec2 from = uKnobC != 0.0 ? p - vec2(0.0, 0.8 * uKnobC * reach) : p;
    vec3 c = at(p);
    float w = min(1.0, 0.5 * e * uFrames);
    vec3 grown;
    if (uFlavour == 1) {
        grown = c;
        for (int i = 0; i < 4; ++i) {
            vec2 d = turn(vec2(1.0, 1.0), float(i) * kTurn / 4.0) * reach * 1.4;
            grown = max(grown, at(from + d));
        }
        grown *= vec3(0.93, 0.98, 1.02);
    } else if (uFlavour == 3) {
        grown = soft5(from, 3.0 * reach) * 1.08;
        w *= 0.6;
    } else {
        grown = brightest8(from, reach);
        grown = mix(grown, soft5(from, reach), clamp(0.25 * (k.y + 1.0), 0.0, 0.75));
        if (uFlavour == 2) w *= smoothstep(0.45, 0.6, softNoise(p * 9.0 + vec2(0.0, uTime * 0.03), 97u));
    }
    if (uKnobDE.x != 0.0 || uKnobDE.y != 0.0) return swellMore(c, grown, w, e);
    return mix(c, max(c, 0.98 * grown), w);
}

// Knobs D and E (stage rework, 15 Nov 2026; docs/design/stage-rework/sink.md). D colour weight: up,
// red falls fastest and blue slowest, so falling things part into rainbow edges; down, the reverse.
// E fan: up, things drift outwards from the middle of the fall as they go, spreading into a widening
// fan; down, they gather sideways into thin parallel streams. Both only move the picture (every
// pixel is read from somewhere else, never added to), so nothing brightens round the loop, and
// neither uses time, so nothing flickers. At rest the old lines below run.

// One step of the fall, every flavour, where `move` is this pass's whole move (today dir * pull)
// and `dir` stays the fall's own direction (Rain's columns run along it).
vec3 sinkMoved(vec2 p, vec2 dir, vec2 move) {
    if (uFlavour == 1) {
        float column = floor(dot(p, vec2(-dir.y, dir.x)) / (6.0 * uPixel));
        return at(p - move * (0.2 + 2.0 * cellRandom(ivec2(int(column), 0), 101u)));
    }
    if (uFlavour == 2) {
        float here = lum(at(p)), above = lum(at(p - move));
        return above > here ? at(p - move) : at(p);
    }
    float above = lum(at(p - move));
    if (uFlavour == 3) above = 1.0 - above;
    return at(p - move * (0.4 + 0.6 * clamp(2.0 * above, 0.0, 1.0)));
}

vec3 sinkTurned(vec2 p, vec2 dir, float pull) {
    vec2 move = dir;
    if (uKnobDE.y != 0.0) {
        vec2 side = vec2(-dir.y, dir.x);
        float across = dot(p, side);  // screen heights from the fall's middle line, sideways
        float lean = uKnobDE.y > 0.0 ? uKnobDE.y * across
                                     : 0.25 * uKnobDE.y * sin(across * kTurn / 0.08);
        move = normalize(dir + side * lean);
    }
    move *= pull;
    if (uKnobDE.x == 0.0) return sinkMoved(p, dir, move);
    vec3 weight = exp2(0.6 * uKnobDE.x * vec3(1.0, 0.0, -1.0));  // red, green, blue: how fast each falls
    return vec3(sinkMoved(p, dir, move * weight.r).r, sinkMoved(p, dir, move).g, sinkMoved(p, dir, move * weight.b).b);
}

// Flavours: Fall (as always); Rain (each thin column falls at its own speed, in streaks); Sort
// (bright parts sink through dark ones, like a pixel sort); Float (dark parts rise instead). Knob
// C pile: up, things slow as they near the bottom and heap up there; down, they speed up and pour
// away.
vec3 sink(vec2 p, float e, vec2 k) {
    float pull = 0.004 * grow(k.x, 1.5) * e * uFrames;
    vec2 dir = turn(vec2(0.0, -1.0), k.y * 0.5 * kHalfTurn);
    if (uFlavour == 3) dir = -dir;
    if (uKnobC != 0.0) {
        float along = clamp(0.5 - dot(p, dir), 0.0, 1.0);  // 0 at the far side, 1 where it lands
        pull *= exp2(-2.0 * uKnobC * (along - 0.5));
    }
    if (uKnobDE.x != 0.0 || uKnobDE.y != 0.0) return sinkTurned(p, dir, pull);
    if (uFlavour == 1) {
        float column = floor(dot(p, vec2(-dir.y, dir.x)) / (6.0 * uPixel));
        return at(p - dir * pull * (0.2 + 2.0 * cellRandom(ivec2(int(column), 0), 101u)));
    }
    if (uFlavour == 2) {
        float here = lum(at(p)), above = lum(at(p - dir * pull));
        return above > here ? at(p - dir * pull) : at(p);
    }
    float above = lum(at(p - dir * pull));
    if (uFlavour == 3) above = 1.0 - above;
    return at(p - dir * pull * (0.4 + 0.6 * clamp(2.0 * above, 0.0, 1.0)));
}

// Flavours: Melt (as always); Wax (only bright parts run, thick and smooth); Tears (a few thin
// streaks run fast); Candle (the melt runs upwards, warming as it goes). Knob C beads: up, the
// drips gather into beads along their length; down, they stretch into long smooth runs.
// Knob D slant (15 Nov 2026, docs/design/stage-rework/thaw.md): the runs lean, up to the right, down
// to the left (30 degrees a unit, 60 at the ends); the columns, beads and side smear turn with them.
// Knob E gloss: up, a wet sheen along the left side of each run (where it grows brighter to the
// right), lifted toward white but never past the brightest colour beside it or 1, so it settles as
// a line and cannot build; down, the running parts (the faster columns most) deepen and darken like
// wet paint. Neither reads anything new. At rest (D and E in the middle) every line reads as before.
vec3 thaw(vec2 p, float e, vec2 k) {
    float px = p.x, py = p.y;
    vec2 up = vec2(0.0, 1.0), across = vec2(1.0, 0.0);
    if (uKnobDE.x != 0.0) {
        float a = 0.5236 * uKnobDE.x;
        float s = uFlavour == 3 ? sin(a) : -sin(a);  // Candle runs up, so it leans the other way to go right
        up = vec2(s, cos(a));
        across = vec2(cos(a), -s);
        px = dot(p, across);
        py = dot(p, up);
    }
    float columns = 6.0 * grow(k.y, 1.5);
    if (uFlavour == 2) columns *= 4.0;
    float speed = softNoise(vec2(px * columns, uTime * 0.05), 41u);
    float drip = 0.004 * grow(k.x, 1.5) * e * uFrames * (0.15 + 1.5 * speed * speed);
    if (uFlavour == 1) drip *= 0.3 + 1.5 * clamp(lum(at(p)) * 1.5, 0.0, 1.0);
    else if (uFlavour == 2) drip *= 3.0 * smoothstep(0.6, 0.8, speed);
    if (uKnobC > 0.0) drip *= max(0.1, 1.0 + uKnobC * 0.45 * sin(py * 60.0 + 9.0 * speed));
    else if (uKnobC < 0.0) drip *= 1.0 - 0.4 * uKnobC;
    vec2 fall = vec2(0.0, drip);
    if (uKnobDE.x != 0.0) fall = up * drip;
    vec2 from = uFlavour == 3 ? p - fall : p + fall;
    vec3 c = at(from);
    float side = uFlavour == 1 ? 2.0 : 1.0;
    vec2 sx = vec2(side * uPixel, 0.0);
    if (uKnobDE.x != 0.0) sx = across * (side * uPixel);
    vec3 right = at(from + sx), left = at(from - sx);
    vec3 smeared = 0.5 * c + 0.25 * (right + left);
    if (uKnobC < 0.0) {
        vec2 sy = vec2(0.0, 2.0 * uPixel);
        if (uKnobDE.x != 0.0) sy = up * (2.0 * uPixel);
        smeared = mix(smeared, 0.5 * (at(from + sy) + at(from - sy)), -0.25 * uKnobC);
    }
    vec3 result = mix(c, smeared, min(1.0, e * uFrames));
    if (uKnobDE.y > 0.0) {
        float slope = lum(right) - lum(left);  // over 0: the left side of a run (it grows brighter to the right)
        float w = min(0.5, 0.25 * uKnobDE.y * min(1.0, 12.0 * max(slope, 0.0))) * min(1.0, e * uFrames);
        vec3 hi = max(max(c, right), left);
        float top = min(max(max(hi.r, hi.g), hi.b), 1.0);
        result = mix(result, max(result, vec3(top)), w);
    } else if (uKnobDE.y < 0.0) {
        float m = max(max(result.r, result.g), result.b);
        float wet = min(0.3, -0.05 * uKnobDE.y * (0.15 + 1.5 * speed * speed)) * min(1.0, e * uFrames);
        result = mix(result, result * result / max(m, 0.001) * 0.85, wet);
    }
    if (uFlavour == 3) result *= vec3(1.0 + 0.012 * e * uFrames, 1.0, 1.0 - 0.02 * e * uFrames);
    return result;
}

// Flavours: Erode (as always: dark eats in); Char (the bite burns to black with a glowing ember
// edge); Rust (bitten parts turn rust brown); Dust (a pale grey dust settles instead of dark).
// Knob C stain: up, bitten parts take on a sepia stain; down, they bleach out.
// Knob D heal (stage rework, 15 Nov 2026; docs/design/stage-rework/weather.md): up, the bite slows
// and bitten holes fill back in from their rims (a hole only fills where the memory is lit on both
// sides of it, so lit parts never spread outward and nothing gets brighter than its surroundings),
// so the stage settles instead of eating everything; down, rot: more of the pattern bites and the
// dark reaches further each pass, so bites spread from their edges. Knob E wind: the bite pattern
// streaks and blows sideways (down left, up right) in four fixed speeds, so turning it never races
// the pattern; the top speed crosses a pixel at most 2.5 times a second at 2.5x pace. At rest both run the old lines.
vec3 weather(vec2 p, float e, vec2 k) {
    float grain = 4.0 * grow(k.y, 2.0) * uPixel;
    float pattern;
    if (uKnobDE.y != 0.0) {
        float gust = min(4.0, ceil(abs(uKnobDE.y) * 2.0));
        vec2 q = p / grain;
        q.x /= 1.0 + 0.75 * gust;
        pattern = softNoise(q - vec2(sign(uKnobDE.y) * uTime * 0.125 * exp2(gust - 1.0), 0.0), 53u);
    } else {
        pattern = softNoise(p / grain + vec2(uTime * 0.02, 0.0), 53u);
    }
    float edge = smoothstep(0.45, 0.65, pattern);
    float reach = 1.5 * uPixel;
    if (uKnobDE.x < 0.0) {
        edge = smoothstep(0.45 + 0.12 * uKnobDE.x, 0.65 + 0.05 * uKnobDE.x, pattern);
        reach *= 1.0 - uKnobDE.x * (0.25 + cellRandom(ivec2(gl_FragCoord.xy), 59u));
    }
    float bite = min(1.0, 0.5 * grow(k.x, 1.5) * e * uFrames) * edge;
    vec3 c = at(p);
    vec3 r;
    if (uFlavour == 1) {
        vec3 ember = vec3(1.0, 0.35, 0.05) * lum(c) * 4.0 * edge * (1.0 - edge);
        r = mix(c, darkest4(p, reach) * 0.9, bite) + 0.1 * min(1.0, e * uFrames) * ember;
    } else if (uFlavour == 2) {
        r = mix(c, vec3(0.5, 0.22, 0.08) * (0.4 + lum(darkest4(p, reach))), 0.6 * bite);
    } else if (uFlavour == 3) {
        r = mix(c, mix(brightest8(p, reach), vec3(0.55), 0.5), 0.5 * bite);
    } else {
        r = mix(c, darkest4(p, reach), bite);
    }
    if (uKnobDE.x > 0.0) {
        float span = clamp(grain, 2.0 * uPixel, 12.0 * uPixel);
        vec3 fill = max(min(at(p + vec2(span, 0.0)), at(p - vec2(span, 0.0))),
                        min(at(p + vec2(0.0, span)), at(p - vec2(0.0, span))));
        r = mix(c, r, 1.0 / (1.0 + uKnobDE.x));
        r = mix(r, max(r, fill), min(1.0, 0.12 * uKnobDE.x * e * uFrames));
    }
    if (uKnobC != 0.0) {
        vec3 stain = uKnobC > 0.0 ? vec3(0.62, 0.48, 0.3) * lum(r) * 1.4 : mix(r, vec3(lum(r)) * 1.1 + 0.05, 0.8);
        r = mix(r, stain, min(1.0, 0.25 * abs(uKnobC) * bite));
    }
    return r;
}

// Knob D size falloff bends the plane the cells are laid on, outward from the middle: the cell size
// at distance r from the middle is the plain size times 2^(s (r - 0.4)), the same at 0.4 screen
// heights, so up the cells are small in the middle and big at the edges, down the reverse. The bend
// runs along the radius only (a cell grows outward a little more than across). latticeOut maps the
// picture onto the bent plane, latticeBack takes a cell's centre back, both exact and without
// dividing by the distance, so the middle and the near-rest knob stay smooth.
vec2 latticeOut(vec2 p, float s) {
    float x = s * length(p);  // the bent distance over the plain one: 2^(0.4 s) (1 - 2^-x) / (x ln 2)
    float f = abs(x) < 1e-3 ? 1.0 - 0.34657359 * x : (1.0 - exp2(-x)) / (x * 0.69314718);
    return p * exp2(0.4 * s) * f;
}
vec2 latticeBack(vec2 q, float s) {
    float y = s * length(q) * exp2(-0.4 * s) * 0.69314718;  // -ln(1 - y) / y undoes it
    float f = abs(y) < 1e-3 ? 1.0 + 0.5 * y : -log(max(1.0 - y, 1e-4)) / y;
    return q * exp2(-0.4 * s) * f;
}

// Flavours: Crystal (as always: wandering cells); Honeycomb (still hexagons); Brick (offset
// rectangles); Shatter (the cells drift apart like broken glass, each showing its own shard). Knob
// C lead: up, dark lines grow between the cells like the lead in stained glass; down, bright ones.
// Knob D size falloff (above). Knob E facet light: up, each cell is lit across like a cut gem, one
// side brighter and the other darker, each cell tilted its own way; down, each cell darkens towards
// its edges like a pillow. The light is laid on the colour each cell takes from its centre, so it
// never builds up round the loop, and it stays under the brighter of that colour and 1.
vec3 lattice(vec2 p, float e, vec2 k) {
    float size = 40.0 * grow(k.x, 1.2) * uPixel;
    vec2 g = p / size;
    float falloff = 1.5 * uKnobDE.x;
    if (uKnobDE.x != 0.0) g = latticeOut(p, falloff) / size;
    if (uFlavour == 2) g.x *= 0.5;
    vec2 base = floor(g);
    vec2 best = vec2(0.0);
    float nearest = 1e9, second = 1e9;
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) {
            vec2 c = base + vec2(x, y);
            vec2 centre;
            if (uFlavour == 1) {
                centre = c + vec2(0.5 + 0.5 * mod(c.y, 2.0), 0.5);
            } else if (uFlavour == 2) {
                centre = c + vec2(0.5 + 0.5 * mod(c.y, 2.0), 0.5);
            } else {
                vec2 wander = vec2(softNoise(c * 0.71 + vec2(uTime * 0.05, 0.0), 61u),
                                   softNoise(c * 0.71 + vec2(0.0, uTime * 0.05), 67u));
                centre = c + 0.1 + 0.8 * wander;
            }
            vec2 d2 = g - centre;
            float d = uFlavour == 2 ? max(abs(d2.x), abs(d2.y)) : dot(d2, d2);
            if (d < nearest) { second = nearest; nearest = d; best = centre; }
            else if (d < second) second = d;
        }
    if (uFlavour == 2) best.x *= 2.0;
    float sharp = clamp(0.5 + 0.45 * k.y, 0.05, 0.95);
    vec2 from = best * size;
    if (uKnobDE.x != 0.0) from = latticeBack(from, falloff);
    if (uFlavour == 3) {
        vec2 shard = vec2(cellRandom(ivec2(floor(best)), 103u), cellRandom(ivec2(floor(best)), 107u)) - 0.5;
        from = p + shard * 2.0 * uPixel * uFrames;
    }
    vec3 c = mix(at(p), at(from), min(1.0, e * uFrames * sharp));
    if (uKnobDE.y != 0.0) {
        // The cell's own colour, lit: the light at this point over the light at the point the colour
        // comes from (the centre, or Shatter's drifting shard, measured in the same cell), so a colour
        // carried from point to point only ever takes the light of where it now is, never more.
        vec3 own = at(from);
        vec2 off = g - best;  // this point from the cell's centre, in cells
        if (uFlavour == 2) off.x = g.x - 0.5 * best.x;
        vec2 offFrom = vec2(0.0);  // where the colour came from: the centre, or Shatter's shard, on the same plane
        if (uFlavour == 3) offFrom = (uKnobDE.x != 0.0 ? latticeOut(from, falloff) : from) / size - best;
        float light;
        if (uKnobDE.y > 0.0) {
            // A cut gem: light falls across each cell from the upper left, each cell tilted its own way.
            float a = 0.75 * kHalfTurn + (cellRandom(ivec2(floor(best)), 109u) - 0.5) * 0.7 * kHalfTurn;
            light = 1.4 * uKnobDE.y * dot(off - offFrom, vec2(cos(a), sin(a)));
        } else if (uFlavour == 3) {
            // A pillow on a drifting shard: dark by the distance from the cell's centre, here over
            // where the colour came from.
            float rimHere = smoothstep(0.2, 0.7, length(off)), rimFrom = smoothstep(0.2, 0.7, length(offFrom));
            light = 1.5 * uKnobDE.y * (rimHere * rimHere - rimFrom * rimFrom);
        } else {
            // A pillow: full light over the middle of each cell, falling off towards its edges (the
            // centre the colour comes from is always in full light).
            float gap = uFlavour == 2 ? second - nearest : sqrt(second) - sqrt(nearest);
            float rim = 1.0 - smoothstep(0.0, 0.45, gap);
            light = 1.5 * uKnobDE.y * rim * rim;
        }
        vec3 lit = min(own * exp2(light), vec3(max(1.0, max(max(own.r, own.g), own.b))));
        c = mix(at(p), lit, min(1.0, e * uFrames * sharp));
    }
    if (uKnobC != 0.0) {
        float gap = uFlavour == 2 ? second - nearest : sqrt(second) - sqrt(nearest);
        float line = smoothstep(0.08, 0.0, gap) * min(1.0, 0.15 * abs(uKnobC) * e * uFrames);
        c = mix(c, uKnobC > 0.0 ? vec3(0.0) : vec3(1.0), line);
    }
    return c;
}

// Breath: the memory zooms out and back in once a cycle. The zoom this pass is sized from the
// cycle's rate, so the whole breath is the same size at every rate: at the plain setting the
// memory swells to about 1.6 times and shrinks to about 0.6, at the top of the depth knob to
// about 2.7 and 0.4 (the depth knob sets the breath, the rate knob only its pace).
// Flavours: Breathe (as always: zooms out and in); Sway (slides side to side); Rock (turns one way
// and back); Heartbeat (two quick beats, then a rest). Knob C breath shape: up, a quick breath in
// and a slow breath out; down, the other way round.
vec3 tide(vec2 p, float e, vec2 k) {
    float breadth = 0.5 * grow(k.x, 1.0) * e;  // the breath's size either way, as a log zoom
    float phase = uPhase;
    float rate = 1.0;
    if (uKnobC != 0.0) {
        // A bent clock: the phase runs through the cycle unevenly; the step follows its speed, so
        // the breath still returns to where it began each cycle.
        float bend = exp2(-0.8 * uKnobC);
        rate = bend * pow(max(uPhase, 1e-4), bend - 1.0);
        phase = pow(uPhase, bend);
    }
    float wave = sin(kTurn * phase);
    if (uFlavour == 3) wave = phase < 0.5 ? 2.0 * sin(2.0 * kTurn * phase) : 0.0;
    float step = breadth * kTurn * uRate * uFrames / 60.0 * wave * min(rate, 8.0);
    if (uKnobDE.x != 0.0) {
        // Knob D twist (15 Nov 2026): the breath also turns, so the memory spirals out and back in.
        // The turn rides the breath's own step, so it comes back to where it began each cycle and
        // never runs on by itself: up, clockwise as it swells (a turn of about a radian over the
        // whole breath at full, at the plain depth); down, the other way. Sway also tilts as it
        // swings, like a pendulum; Rock also breathes in and out as it turns. Moves light only.
        float twist = -uKnobDE.x * step;
        if (uFlavour == 1) return at(turn(p + vec2(0.3 * step, 0.0), 0.5 * twist));
        if (uFlavour == 2) return at(turn(p, 0.6 * step) * (1.0 + 0.5 * twist));
        return at(turn(p * (1.0 + step), twist));
    }
    if (uFlavour == 1) return at(p + vec2(0.3 * step, 0.0));
    if (uFlavour == 2) return at(turn(p, 0.6 * step));
    return at(p * (1.0 + step));
}

// Pixel drift: the memory's grains slide along a slow flow, each at its own speed, 4 pixels a
// pass at the plain setting.
// Flavours: Drift (as always); Burst (grains fly out from the middle); Swarm (they circle the
// middle in a restless crowd); Gust (they blow sideways in gusts). Knob C clump: up, grains move
// together in clumps; down, each one alone, faster and slower.
// Knob D streaks (docs/design/stage-rework/sift.md): up, each grain is read three times along its
// own path and averaged, so the drift smears into streaks along the flow; down, each grain hops by
// whole pixels and is read from a pixel's centre, so the memory stops softening and the drift
// stays a sharp sparkle (fully sharp from half way down; further down, hops of up to three pixels). The hops round on a fixed scatter
// (each pixel's own threshold, never a fresh random a frame), so nothing flickers.
// Knob E gather: up, grains drift up the memory's light (its slope over 6 pixels; at the knob's
// end 1.5 to 4.5 pixels a pass by the grain's speed), so light pulls together into tight clumps
// and the dark spreads; down, they flee the light, so lit parts swell
// and the dark between them shrinks to veins. Both only move the memory; they never add light.
vec3 sift(vec2 p, float e, vec2 k) {
    float dist = 4.0 * grow(k.x, 1.5) * uPixel * e * uFrames;
    ivec2 grainAt = ivec2(gl_FragCoord.xy);
    if (uKnobC > 0.0) grainAt /= 1 + int(uKnobC * 4.0);
    float speed = cellRandom(grainAt, 71u);
    if (uKnobC < 0.0) speed = pow(speed, 1.0 - 0.4 * uKnobC) * (1.0 - 0.5 * uKnobC);
    float turnBy = k.y * 0.5 * kHalfTurn;
    float a;
    if (uFlavour == 1) {
        a = atan(p.y, p.x) + turnBy + 0.6 * (softNoise(p * 4.0, 73u) - 0.5);
    } else if (uFlavour == 2) {
        a = atan(p.y, p.x) + 0.5 * kHalfTurn + turnBy + 1.5 * (softNoise(p * 3.0 + vec2(uTime * 0.2, 0.0), 73u) - 0.5);
    } else if (uFlavour == 3) {
        a = turnBy + 0.5 * (softNoise(p * 1.5 + vec2(uTime * 0.1, 0.0), 73u) - 0.5);
        dist *= 0.3 + 2.0 * smoothstep(0.4, 0.8, softNoise(vec2(uTime * 0.5, p.y * 2.0), 109u));
    } else {
        a = softNoise(p * 2.0 + vec2(uTime * 0.03, 0.0), 73u) * 2.0 * kTurn + turnBy;
    }
    if (uKnobDE == vec2(0.0)) return at(p - vec2(cos(a), sin(a)) * dist * (0.2 + speed));
    vec2 move = vec2(cos(a), sin(a)) * dist * (0.2 + speed);
    vec2 q = p - move;
    if (uKnobDE.y != 0.0) {
        float h = 6.0 * uPixel;
        vec2 slope = vec2(lum(at(p + vec2(h, 0.0))) - lum(at(p - vec2(h, 0.0))),
                          lum(at(p + vec2(0.0, h))) - lum(at(p - vec2(0.0, h))));
        q -= slope / (length(slope) + 0.1) * uKnobDE.y * 1.5 * uPixel * e * uFrames * (0.5 + speed);
    }
    if (uKnobDE.x > 0.0) {
        vec2 along = vec2(cos(a), sin(a)) * dist * 2.0 * uKnobDE.x * (0.7 + 0.6 * speed);
        float side = 0.15 * uKnobDE.x;
        return (1.0 - 2.0 * side) * at(q) + side * (at(q + along) + at(q - along));
    }
    if (uKnobDE.x < 0.0) {
        vec2 size = vec2(textureSize(uMemory, 0));
        vec2 own = floor(toUV(p) * size) + 0.5;
        vec2 off = toUV(q) * size - own;
        float hop = 1.0 + 2.0 * max(0.0, -uKnobDE.x - 1.0);
        ivec2 grain = ivec2(gl_FragCoord.xy);
        vec2 dither = vec2(cellRandom(grain, 151u), cellRandom(grain, 157u));
        vec2 hopped = floor((floor(off / hop + dither) * hop) + 0.5);
        return fetch(uMemory, (own + mix(off, hopped, min(1.0, -uKnobDE.x))) / size).rgb;
    }
    return at(q);
}

// Knob D hue fold (15 Nov 2026, docs/design/stage-rework/spill.md): light spills from each colour
// into its neighbour on the colour wheel, so the folds come back in new colours. Up, red spills
// into green, green into blue and blue into red; down, the other way round. Two parts:
// - what a colour folds past its fold point is passed on, half of it at half way, all at the end;
// - a colour near or past its fold point (above five eighths of it at half way, above a quarter
//   of it at the end) hands part of what lies between that point and the fold point to its
//   neighbour each pass (a quarter a frame at the end; never more than it holds, and no jump as
//   it reaches the fold point), so bright trails turn as they age even in a loop too dim to fold
//   (16 Nov 2026: the PC's check found the first part alone changed nothing at knobs A and B's
//   rest). What it hands on leaves it, so this part never adds light.
// The neighbour never takes more than it can before its own fold point, so a spill never starts a
// fold of its own (a fold that set off the next one built a back-and-forth flicker in a test
// loop). `over` is what each colour folded past its fold point; Solar folds brightness, so there it
// is the brightness folded past, shared out in the colour's own proportions. Nothing ends brighter
// than the brighter of what it keeps of its fold and the memory before the pass (that held to 1),
// so nothing builds round the loop, and near the knob's middle nothing is held that the plain fold
// keeps.
vec3 spillHueFold(vec3 folded, vec3 over, vec3 v, vec3 ceiling, vec3 c, float e) {
    float share = 0.5 * abs(uKnobDE.x);
    vec3 near = max(min(v, vec3(1.0)) - (1.0 - 0.75 * share), vec3(0.0)) * ceiling * min(0.5, 0.25 * share * e * uFrames);
    near = min(near, max(folded, vec3(0.0)));
    folded -= near;
    vec3 passed = share * over + near;
    passed = uKnobDE.x > 0.0 ? passed.brg : passed.gbr;
    vec3 spilt = folded + min(passed, max(ceiling - folded, vec3(0.0)));
    float most = max(max(folded.r, max(folded.g, folded.b)), min(1.0, max(c.r, max(c.g, c.b))));
    float peak = max(spilt.r, max(spilt.g, spilt.b));
    return peak > most ? spilt * (most / peak) : spilt;
}

// Overflow fold: the loop lifts the colours a little each pass, and a colour pushed past the
// fold point folds back down instead of stopping at white, so a bright loop turns into bands of
// colour rather than a white-out. The fold is a triangle wave, so nothing jumps. Knob A how hard
// it lifts (plain: 4% a pass at full), knob B where the fold sits (plain: at full brightness).
// Flavours: Fold (as always); Wrap (past the fold point a colour starts again from black, in
// a soft roll, so bands stack up); Steps (colours settle into a few flat steps); Solar (only
// brightness folds, so colours keep their hue while light and dark trade places, and lit colours
// bleach slowly towards sunlit gold, so it differs from Fold before anything folds). Knob C offset:
// red, green and blue fold at different points, so the bands split into colours.
vec3 spill(vec2 p, float e, vec2 k) {
    vec3 c = at(p);
    float lift = 1.0 + 0.04 * grow(k.x, 1.5) * e * uFrames;
    vec3 ceiling = vec3(clamp(1.0 - 0.2 * k.y, 0.5, 1.4));
    if (uKnobC != 0.0) ceiling *= 1.0 + 0.12 * uKnobC * vec3(-1.0, 0.0, 1.0);
    vec3 v = max(c, vec3(0.0)) * lift / ceiling;
    vec3 folded;
    if (uFlavour == 1) {
        vec3 f = fract(v);  // a slow climb and a quick soft fall, so nothing jumps
        folded = mix(f / 0.9, (1.0 - f) / 0.1, step(0.9, f)) * ceiling;
    } else if (uFlavour == 2) {
        vec3 tri = 1.0 - abs(1.0 - mod(v, 2.0));
        vec3 s = tri * 4.0;
        folded = (floor(s) + smoothstep(0.85, 1.0, fract(s))) / 4.0 * ceiling;
    } else if (uFlavour == 3) {
        float l = lum(c) * lift / ceiling.g;
        float lf = (1.0 - abs(1.0 - mod(l, 2.0))) * ceiling.g;
        folded = c * (lf / max(lum(c), 1e-4));
        // The gold has the same brightness as the colour it replaces, so the bleach never brightens.
        vec3 sun = vec3(1.2, 1.0, 0.65) / lum(vec3(1.2, 1.0, 0.65));
        float bleach = min(0.5, 0.05 * e * uFrames * clamp(2.0 * lum(folded), 0.0, 1.0));
        folded = mix(folded, sun * lum(folded), bleach);
    } else {
        folded = (1.0 - abs(1.0 - mod(v, 2.0))) * ceiling;
    }
    if (uKnobDE.x != 0.0) {
        vec3 over = uFlavour == 3
            ? clamp(lum(c) * lift / ceiling.g - 1.0, 0.0, 1.0) * ceiling.g * max(c, vec3(0.0)) / max(lum(c), 1e-4)
            : clamp(v - 1.0, 0.0, 1.0) * ceiling;
        folded = spillHueFold(folded, over, v, ceiling, c, e);
    }
    return mix(c, folded, min(1.0, e));
}

// Bent zoom: the memory zooms by a different amount with distance from the middle (the zoom that
// bends with distance, as in MilkDrop-style feedback), so it pours inwards at the centre and
// swells at the rim, or the other way round, with a slow wave across it. Knob A the bend
// (plain: none, so an even slow zoom), knob B the wave (plain: a gentle one). Written for Thauma.
// Flavours: Bend (as always); Fisheye (the zoom grows fast towards the rim, a bulging globe);
// Droplet (rings of zoom spread out like a drop in water); Petal (the zoom swells in five petals).
// Knob C pinch point: the middle of the bend wanders off centre on a slow circle, further the
// further from the middle of the knob. Bend's plain knob A is an even zoom with no bend, so the
// other flavours start a little way up the knob (0.6), or their shapes would not show until it
// is turned.
// Knob D count (stage rework, 15 Nov 2026): up, more of the flavour's own pattern in the lens: Bend
// and Fisheye repeat their bend in rings of bumps out from the middle (up to 10 times as often), Droplet's
// rings come up to 4 times as close, Petal grows from 5 petals to 20 (whole petals; between two counts
// the two shapes mix, so no seam opens on the left); down, the picture splits into a grid of small
// lenses, each a copy of the whole lens zooming round its own middle (one lens wider than the picture
// just off the middle, about four lenses tall at the bottom), like an insect's eye. It only moves where
// the memory is read, as the stage always did: no new light, no new use of the clock. At rest the old
// lines run.
vec3 lensCount(vec2 p, float e, vec2 k) {
    float dk = uKnobDE.x;
    vec2 centre = uKnobC != 0.0 ? 0.25 * uKnobC * vec2(cos(0.1 * uTime), sin(0.13 * uTime)) : vec2(0.0);
    float lenses = exp2(-1.7 * min(dk, 0.0));
    float size = 2.5 * max(1.0, 0.5 * uAspect) / lenses;  // one lens wider than any picture just off the middle
    vec2 middle = centre + floor((p - centre) / size + 0.5) * size;
    vec2 d = p - middle;
    vec2 ds = d * lenses;  // the shape is read as if this small lens filled the picture
    float r = length(ds);
    float more = exp2(max(dk, 0.0));
    float rb = r;
    if (dk > 0.0) {
        float bumps = exp2(1.7 * dk);  // the fold is longer than any distance in the picture, so just up from the middle rb is r
        rb = 2.0 * (1.0 - abs(1.0 - mod(r * bumps / 2.0, 2.0)));
    }
    float shape = 2.0 * rb - 1.0;
    if (uFlavour == 1) shape = 6.0 * rb * rb - 1.0;
    else if (uFlavour == 2) shape = sin(30.0 * more * r - 2.0 * uTime);
    else if (uFlavour == 3) {
        float a = atan(ds.y, ds.x + 1e-6);  // never atan(0, 0) at a small lens's middle
        float n = 5.0 * more;
        shape = mix(cos(floor(n) * a + 0.1 * uTime), cos((floor(n) + 1.0) * a + 0.1 * uTime), fract(n)) * min(1.0, 3.0 * r);
    }
    float bend = uFlavour == 0 ? k.x : k.x + 0.6;
    float zoom = 0.006 * e * uFrames * exp2(1.2 * bend * shape);
    float wave = 0.003 * grow(k.y, 1.5) * e * uFrames;
    vec2 q = middle + d / (1.0 + zoom);
    q += wave * vec2(sin(7.0 * p.y + 0.6 * uTime), sin(5.0 * p.x - 0.4 * uTime));
    return at(q);
}

vec3 lens(vec2 p, float e, vec2 k) {
    if (uKnobDE.x != 0.0) return lensCount(p, e, k);
    vec2 centre = uKnobC != 0.0 ? 0.25 * uKnobC * vec2(cos(0.1 * uTime), sin(0.13 * uTime)) : vec2(0.0);
    vec2 d = p - centre;
    float r = length(d);
    float shape = 2.0 * r - 1.0;
    if (uFlavour == 1) shape = 6.0 * r * r - 1.0;
    else if (uFlavour == 2) shape = sin(30.0 * r - 2.0 * uTime);
    else if (uFlavour == 3) shape = cos(5.0 * atan(d.y, d.x) + 0.1 * uTime) * min(1.0, 3.0 * r);
    float bend = uFlavour == 0 ? k.x : k.x + 0.6;
    float zoom = 0.006 * e * uFrames * exp2(1.2 * bend * shape);
    float wave = 0.003 * grow(k.y, 1.5) * e * uFrames;
    vec2 q = centre + d / (1.0 + zoom);
    q += wave * vec2(sin(7.0 * p.y + 0.6 * uTime), sin(5.0 * p.x - 0.4 * uTime));
    return at(q);
}

// A blur in one pass: the mean of taps on a golden-angle spiral between two radii (equal weights,
// bilinear reads), with the point itself when `centre` is set. The spiral's taps share no spacing,
// so no fine pattern lines up with all of them: fine detail averages out instead of leaking through
// as it does with a ring of evenly spaced taps. The memory's alpha is 1 inside the picture and 0
// past a black edge, so dividing by the alpha gathered weighs only what was read inside: the blur
// never darkens towards the edge, which a sharpening fed back on itself would turn into a bright frame.
const float kGoldenAngle = 2.399963;
vec3 spiralBlur(vec2 p, float inner, float outer, int taps, float salt, bool centre) {
    vec4 sum = centre ? fetch(uMemory, toUV(p)) : vec4(0.0);
    for (int i = 0; i < taps; ++i) {
        float r = mix(inner, outer, (float(i) + 0.5) / float(taps));
        float a = float(i) * kGoldenAngle + salt;
        sum += fetch(uMemory, toUV(p + r * vec2(cos(a), sin(a))));
    }
    return sum.rgb / max(sum.a, 1e-3);
}

// Dapple (Turing spots): local activation and lateral inhibition fed back on itself (the one-field
// activator and inhibitor of Young 1984, which gives Turing's spots and stripes). Each pass the
// memory is pushed by the difference between a small blur of itself (the point and its close
// surroundings, 7 reads) and a wider ring around it (16 reads): where a spot is brighter than its
// ring it brightens and the ring round it darkens; specks swell, anything closer than the cell
// merges, and the picture settles into blobs and worms of one size. The point's own value is never
// sharpened against itself, so single-pixel grain cannot grow on its own (an unsharp mask of the raw
// pixel amplifies grain as fast as blobs and ends in speckle). A pinch of grain, under one 8-bit
// step a pass and from a fixed hash of position slid by a slow paced phase (never a fresh random
// each frame), seeds flat areas; a small pull toward grey keeps the three colour channels from
// drifting into three patterns. The join does the loop's dimming, so nothing dims here; the result
// is held at black and a little above white. Knob A the cell size (6 pixels at 1080p plain, a
// quarter to four times at the ends), knob B the contrast (the gain: plain forms blobs in a few
// seconds at trails 0.9, the top within a second, the bottom only holds the picture crisp).
// Written for Thauma.
// Flavours: Spots (as always); Stripes (both blurs are squashed one way, so it settles into
// stripes that turn slowly); Maze (pushed harder and squeezed towards black and white: winding
// corridors); Three-colour (red, green and blue each pattern at their own size and are not pulled
// together, so three patterns overlap). Knob C grain: how much seed grain falls each pass (up,
// more and busier; down, almost none, so only what is there grows).
vec3 stripeBlur(vec2 p, float inner, float outer, int taps, float salt, bool centre) {
    vec2 along = turn(vec2(1.0, 0.0), 0.02 * uTime);
    vec2 across = vec2(-along.y, along.x);
    vec4 sum = centre ? fetch(uMemory, toUV(p)) : vec4(0.0);
    for (int i = 0; i < taps; ++i) {
        float r = mix(inner, outer, (float(i) + 0.5) / float(taps));
        float a = float(i) * kGoldenAngle + salt;
        sum += fetch(uMemory, toUV(p + r * (1.6 * cos(a) * along + 0.35 * sin(a) * across)));
    }
    return sum.rgb / max(sum.a, 1e-3);
}

// Knob D colour keep (stage rework, 15 Nov 2026): up, the spots keep the picture's colours. The
// spots and gaps then grow from brightness alone (one pattern, not three drifting ones), and each
// point keeps its own colour, scaled to its new brightness (no channel past 1.05, so a saturated
// colour tops out at its own brightest and nothing builds round the loop); near-black points, whose
// colour is only noise, take the rest as grey. The pull toward grey eases off, to nothing at the top. Down, the
// spots go black and white: the pull toward grey grows to a third of the way a pass at full (eleven
// times today's), and the spots' own push already makes them white on black; only the fresh
// picture the loop mixes in each pass keeps a faint tint. (Squeezing toward black and white as Maze
// does flattened the dim parts of the picture, where no spots then formed.) Three-colour, which is
// never pulled to grey, is pulled too when down.
vec3 dappleColour(vec3 c, vec3 near, vec3 far, float gain, vec3 sharp, float e) {
    float d = uKnobDE.x;
    if (d > 0.0) {
        vec3 seed = sharp - (c + gain * (near - far));  // this pass's grain
        float l = lum(c);
        float lit = max(l + gain * (lum(near) - lum(far)), 0.0);
        float scale = lit / max(l, 0.05);
        vec3 kept = c * scale + vec3(lit - l * scale);
        float top = max(kept.r, max(kept.g, kept.b));
        if (top > 1.05) kept *= 1.05 / top;
        float t = min(1.0, 0.5 * d);
        sharp = mix(sharp, kept + seed, t);
        if (uFlavour != 3) sharp = mix(sharp, vec3(lum(sharp)), min(1.0, 0.03 * (1.0 - t) * e * uFrames));
        return sharp;
    }
    float s = min(1.0, -0.5 * d);
    float pull = (uFlavour != 3 ? 0.03 : 0.0) + 0.3 * s;
    return mix(sharp, vec3(lum(sharp)), min(1.0, pull * e * uFrames));
}

// Knob E size by light (stage rework, 15 Nov 2026): the cell size follows how bright the picture is
// around the point (four reads seven cells out: wider than a spot even at the knob's end, where the
// cells grow 2.8 times, so the spots themselves average out and what is left is the picture's
// light). Up, bright places grow big spots and dark places small ones; down, the reverse. The middle is a brightness of 0.35, not 0.5, because a
// patterned area is half gaps and its average rarely climbs past 0.6. At the knob's end the cells
// reach 2.8 times bigger in bright places (0.6 and up) and smaller in dark ones (0.1 and down), and
// the cell never leaves knob A's own range (a quarter to four times the plain 6 pixels), so the
// reads never spread thin.
float dappleCellByLight(vec2 p, float cell) {
    float reach = 7.0 * cell;
    vec3 around = at(p + vec2(reach, 0.3 * reach)) + at(p + vec2(-0.3 * reach, reach)) +
                  at(p + vec2(-reach, -0.3 * reach)) + at(p + vec2(0.3 * reach, -reach));
    float light = clamp(lum(0.25 * around), 0.0, 1.0);
    float sized = cell * exp2(clamp(uKnobDE.y * (light - 0.35) * 3.0, -1.5, 1.5));
    return clamp(sized, 1.5 * uPixel, 24.0 * uPixel);
}

vec3 dapple(vec2 p, float e, vec2 k) {
    float cell = 6.0 * grow(k.x, 1.0) * uPixel;
    if (uKnobDE.y != 0.0) cell = dappleCellByLight(p, cell);
    float gain = 0.15 * grow(k.y, 1.5) * e * uFrames;
    vec3 c = at(p);
    vec3 near, far;
    if (uFlavour == 1) {
        near = stripeBlur(p, 0.3 * cell, 0.6 * cell, 6, 0.3, true);
        far = stripeBlur(p, 0.8 * cell, 1.6 * cell, 16, 1.1, false);
    } else if (uFlavour == 3) {
        vec3 scale = vec3(0.7, 1.0, 1.45);
        for (int i = 0; i < 3; ++i) {
            near[i] = spiralBlur(p, 0.3 * cell * scale[i], 0.6 * cell * scale[i], 6, 0.3, true)[i];
            far[i] = spiralBlur(p, 0.8 * cell * scale[i], 1.6 * cell * scale[i], 16, 1.1, false)[i];
        }
    } else {
        near = spiralBlur(p, 0.3 * cell, 0.6 * cell, 6, 0.3, true);   // the activator
        far = spiralBlur(p, 0.8 * cell, 1.6 * cell, 16, 1.1, false);  // the inhibitor
    }
    if (uFlavour == 2) gain *= 1.6;
    vec3 sharp = c + gain * (near - far);
    float phase = uTime * 0.25;
    uint slide = uint(floor(phase));
    ivec2 cellAt = ivec2(gl_FragCoord.xy);
    float grain = mix(cellRandom(cellAt, 83u + slide), cellRandom(cellAt, 84u + slide), fract(phase)) - 0.5;
    sharp += grain * 0.003 * (uKnobC != 0.0 ? exp2(2.0 * uKnobC) : 1.0) * e * uFrames;
    if (uKnobDE.x != 0.0) sharp = dappleColour(c, near, far, gain, sharp, e);
    else if (uFlavour != 3) sharp = mix(sharp, vec3(lum(sharp)), min(1.0, 0.03 * e * uFrames));
    if (uFlavour == 2) sharp = mix(sharp, smoothstep(0.3, 0.7, sharp), min(1.0, 0.05 * e * uFrames));
    return clamp(sharp, 0.0, 1.05);
}

// ---- Modes with a picture of their own (study notes, 2026-10-18), read as uSide ----

// Liquid: the memory is paint on a slow-stirred liquid. The liquid itself is the kept flow in uSide
// (RG, screen heights per 1/60 s, half size), updated by liquid.glsl just before this pass: eddies
// that live on, a stirrer going round the loop centre, the memory's own bright edges stirring it.
// Here the memory is carried along it: a soft read from a little upstream (the flow times the time
// this pass stands for), mixed in by the amount, so 10% is a faint sway and full is the churn
// entire. Both knobs act in the flow's pass (stir: the liquid's speed, a quarter to four times;
// eddy size: the largest eddy, a tenth of the screen height plain). The flow is capped at 8 pixels
// per 1/60 s there, so nothing can fling the memory. Liquid is the costliest stage (one half-size
// pass of about 85 reads plus this pass). Written for Thauma from the stirred-fluid idea.
//
// Knob C "streak" and the flavours (18 Oct 2026) act here only, so the flow itself is untouched:
// streak above the middle averages reads further along the flow (paint drawn into strokes), below
// it sharpens along the flow (the paint's leading edge crisp). Water is the liquid as it was; Oil
// carries red, green and blue at slightly different speeds and tints the paint by how fast it moves,
// as a film of oil does; Ink lets the darker of the paint and the carried paint win, so dark
// tendrils creep through the light; Mercury lights the carried paint as a mirror-bright surface
// whose relief is its own brightness, and greys it toward silver.
vec3 liquid(vec2 p, float e, vec2 k) {
    vec2 d = sideAt(p).xy * uFrames;
    float c = clamp(uKnobC, -2.0, 2.0);
    vec3 carried = at(p - d);
    if (c > 0.0) {
        vec3 along = (carried + at(p - d * (1.0 + 0.5 * c)) + at(p - d * (1.0 + c)) + at(p - d * (1.0 + 1.5 * c))) * 0.25;
        carried = mix(carried, along, min(1.0, c));
    } else if (c < 0.0) {
        carried += (carried - at(p - 2.0 * d)) * (-0.5 * c);
    }
    vec3 here = at(p);
    if (uFlavour == 1) {
        // Oil: the channels part along the flow, and a thin-film tint follows the speed.
        vec3 split = vec3(at(p - d * (0.85 - 0.1 * c)).r, carried.g, at(p - d * (1.15 + 0.1 * c)).b);
        float speed = length(sideAt(p).xy) / max(uPixel, 1e-6);  // pixels at 1080p per 1/60 s
        vec3 film = 0.5 + 0.5 * cos(6.2831853 * (0.18 * speed + vec3(0.0, 0.33, 0.67)));
        carried = split * mix(vec3(1.0), 0.6 + 0.8 * film, clamp(0.25 * speed, 0.0, 0.5));
    } else if (uFlavour == 2) {
        // Ink: the darker wins, a little more strongly where the flow is quick.
        carried = min(here, carried);
    } else if (uFlavour == 3) {
        // Mercury: the paint's brightness as a relief, lit from above left, toward silver.
        float r = 2.0 * uPixel;
        vec2 slope = vec2(lum(at(p - d + vec2(r, 0.0))) - lum(at(p - d - vec2(r, 0.0))),
                          lum(at(p - d + vec2(0.0, r))) - lum(at(p - d - vec2(0.0, r))));
        vec3 n = normalize(vec3(-slope * 6.0, 1.0));
        float lit = max(0.0, dot(n, normalize(vec3(-0.5, 0.6, 0.65))));
        float shine = pow(lit, 24.0);
        vec3 silver = vec3(lum(carried)) * (0.55 + 0.45 * lit);
        carried = mix(carried, silver, 0.6) + shine * 0.35;
    }
    vec3 out_ = mix(here, carried, e);
    return uFlavour == 0 && c == 0.0 ? out_ : clamp(out_, 0.0, 1.05);  // Water at the middle: exactly as before
}

// Monitor (camera at a screen, 18 Oct 2026): each pass the loop is filmed off a screen, so it sits
// a little smaller inside the screen's frame, takes the screen's own pixels and glows. Knob A the
// tilt (the camera looks at the screen from the side; plain straight on, the ends tilt it either
// way), knob B the screen's grain (its pixels and lines; plain faint), knob C the glow (up, bright
// parts bloom; down, the picture dims towards the frame's edge). Flavours: Tube (a curved glass
// screen with lines and red, green and blue stripes); Panel (a flat screen with a square pixel
// grid); Phone (held at an angle, with a moire shimmer and a sheen across it); Projector (thrown on
// a wall: soft, with a bright middle and corners that fall off). Written for Thauma.
// Monitor's knob D, frame (15 Nov 2026, docs/design/stage-rework/monitor.md): the screen sits smaller
// in the camera's view (a twentieth each side at the shown ends) and the band around it, which the
// camera sees off the screen, is drawn instead of left black. Up, the screen's own frame (Tube a
// rounded grey case, Panel a thin dark bezel, Phone glossy black, Projector the dark wall) with a lip
// lit by the glass beside it; filmed again every pass, it nests into a tunnel of screens. Down, no
// frame: the glass edge goes soft and the screen's light spills onto the dark around it, so the
// tunnel is of fading glows. q is where the camera reads the screen, c the picture so far. The lip
// and spill are under half and 0.7 of the memory at the glass's edge plus a dim grey case, so each
// pass is bounded (a dark edge settles near 0.12) and nothing builds round the loop.
vec3 monitorFrame(vec3 c, vec2 q, float t) {
    float d = clamp(uKnobDE.x, -2.0, 2.0);
    vec2 half_ = vec2(0.5 * uAspect, 0.5);
    float band = max(0.05 * abs(d) * t, 1e-4);  // the band's width beyond the glass, screen heights
    float r = uFlavour == 0 ? 0.06 : (uFlavour == 1 ? 0.008 : (uFlavour == 2 ? 0.04 : 0.0));
    vec2 b = abs(q) - half_ + r;
    float out_ = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - r;  // > 0 off the glass
    vec2 edge = clamp(q, -half_ + 2.0 * uPixel, half_ - 2.0 * uPixel);
    float come = min(1.0, 4.0 * abs(d)) * t;  // eases in just off the middle
    if (d > 0.0) {
        if (out_ <= 0.0) return c;
        float u = clamp(out_ / band, 0.0, 1.0);  // 0 at the glass, 1 at the case's outer edge
        vec3 glass = at(edge);
        vec3 frame;
        if (uFlavour == 3) {
            frame = vec3(0.01) + 0.35 * glass * exp(-2.5 * u);  // a dark wall the picture spills onto
        } else {
            float grey = uFlavour == 0 ? 0.035 : (uFlavour == 1 ? 0.015 : 0.006);
            frame = vec3(grey * (0.8 + 0.4 * smoothstep(-0.5, 0.5, q.y)));  // lit a little from above
            float bevel = (u - 0.85) / 0.08;
            frame += 0.025 * exp(-bevel * bevel);  // the case's outer bevel
            frame += 0.45 * glass * exp(-7.0 * u);  // the lip, lit by the glass beside it
            if (uFlavour == 2) frame += 0.03 * (1.0 - smoothstep(0.0, 0.25, abs(q.x - q.y - 0.3)));  // a sheen
        }
        return mix(c, frame, come);
    }
    // Down: the glass edge fades over the band, and its light spills outward into the dark.
    if (out_ < -band) return c;
    if (out_ <= 0.0) return c * mix(1.0, 0.55 + 0.45 * smoothstep(0.0, band, -out_), come);
    float u = out_ / band;
    if (u > 4.0) return mix(c, vec3(0.0), come);  // past the glow's reach: dark, no reads
    float reach = (1.0 + u) * band * 0.5;
    vec3 spill = (at(clamp(edge + vec2(reach, 0.0), -half_, half_)) + at(clamp(edge - vec2(reach, 0.0), -half_, half_)) +
                  at(clamp(edge + vec2(0.0, reach), -half_, half_)) + at(clamp(edge - vec2(0.0, reach), -half_, half_))) * 0.25;
    return mix(c, 0.7 * spill * exp(-1.5 * u), come);
}

vec3 monitor(vec2 p, float e, vec2 k) {
    float t = min(1.0, e * uFrames);
    float tilt = 0.12 * k.x + (uFlavour == 2 ? 0.08 : 0.0);
    // The camera's view of the screen: a slight zoom out and a keystone from the tilt.
    vec2 q = p * (1.0 + 0.02 * t);
    if (uKnobDE.x != 0.0) q *= 1.0 + 0.1 * min(abs(uKnobDE.x), 2.0) * t;  // knob D: room for the frame
    q.x *= 1.0 + tilt * q.y * t;
    q.y *= 1.0 - 0.5 * tilt * q.x * t;
    if (uFlavour == 0) q *= 1.0 + 0.04 * t * dot(q, q);  // curved glass
    vec3 c = uFlavour == 3 ? soft5(q, 1.5 * uPixel) : at(q);
    // The screen's own pixels, at about three pixels each.
    float grain = 0.15 * grow(k.y, 1.5) * t;
    vec2 cell = gl_FragCoord.xy / 3.0;
    vec3 mask = vec3(1.0);
    if (uFlavour == 0) {
        float stripe = mod(floor(gl_FragCoord.x), 3.0);
        mask = vec3(stripe == 0.0 ? 1.0 : 0.6, stripe == 1.0 ? 1.0 : 0.6, stripe == 2.0 ? 1.0 : 0.6);
        mask *= 0.8 + 0.2 * cos(kTurn * gl_FragCoord.y / 3.0);
    } else if (uFlavour == 1) {
        vec2 f = fract(cell);
        mask = vec3(smoothstep(0.0, 0.15, min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y))));
    } else if (uFlavour == 2) {
        float moire = 0.5 + 0.5 * cos(kTurn * (gl_FragCoord.x * 0.31 + gl_FragCoord.y * 0.29) + 0.3 * uTime);
        mask = vec3(0.75 + 0.25 * moire);
        c += 0.03 * t * smoothstep(0.3, 0.0, abs(p.x + 0.6 * p.y - 0.2 * sin(0.1 * uTime)));
    } else {
        float spot = 1.0 - 0.35 * dot(p, p);
        mask = vec3(spot);
    }
    c *= mix(vec3(1.0), mask, grain);
    if (uKnobC > 0.0) c += 0.06 * uKnobC * t * max(soft5(q, 6.0 * uPixel) - 0.5, vec3(0.0));
    else if (uKnobC < 0.0) c *= 1.0 + 0.05 * uKnobC * t * dot(p, p);
    if (uKnobDE.x != 0.0) c = monitorFrame(c, q, t);
    return c;
}

// Ring (temporal resonance, 18 Oct 2026): each pass a pixel is pushed on past where it was going
// by part of its last change, so a change overshoots and rings back down over a few passes, like
// a struck bell; in a feedback loop the rings echo outwards. Knob A how far it overshoots (plain:
// a third of the change), knob B the damping (how soon the ringing settles), knob C the colour
// split (up, red, green and blue ring at different strengths, so edges ring in colour; down, the
// three move together). Flavours: Ripple (as described); Shimmer (a scatter of pixels rings hard
// and catches the light while the rest hold still, a sparkle); Light only (lightness alone rings, half as hard again, colour holds still); Glide (the opposite: each
// pixel lags behind its change, a smooth trail of where things were). Written for Thauma.
// Ring and the loop (Ring stage flicker, 13 Nov 2026). The push goes round the loop: the join
// keeps most of the memory, the carry brings it back, and Ring pushes it on again. Any push
// that lifts a pixel past its surroundings lifts it again next pass, so a fine pattern that
// moves half its own width a pass grew by 1 + 2 * push every pass until it clipped: a crawling
// grating, which the strobe check read as flicker at some starts of the scene and not others
// (the laptop, 13 Nov 2026). The 19 Oct note's "the push is held under 0.8 so a ring always
// dies" was true of one pass, not of the loop: in a loop no push past the surroundings ever
// dies while the keep is near 1. So now the pushed pixel may go no further than the darkest
// and brightest of its eight neighbours in the carried memory: it is still pushed on past
// where it was going, fringes still split by colour and Shimmer's scatter still races ahead,
// but nothing is ever lifted above its surroundings, so nothing can grow round the loop.
vec3 ringStage(vec2 p, float e, vec2 k) {
    vec3 c = at(p);
    vec3 was = fetch(uRaw, vUV).rgb;
    float t = min(1.0, e * uFrames);
    float push = 0.33 * grow(k.x, 1.0) * e;
    float damp = clamp(0.5 + 0.2 * k.y, 0.05, 0.95);
    vec3 r = vec3(push * (1.0 - 0.5 * damp));
    if (uKnobC > 0.0) r *= 1.0 + 0.4 * uKnobC * vec3(-1.0, 0.0, 1.0);
    // Shimmer: three pixels in ten (a fixed scatter, so nothing flickers) ring three times as hard
    // (up to the cap), the rest hold still, so the ringing sparkles instead of spreading evenly.
    float glint = 0.0;
    if (uFlavour == 1) {
        glint = step(0.7, cellRandom(ivec2(gl_FragCoord.xy), 113u));
        r = glint * min(vec3(0.8), 3.0 * r);
    }
    r = min(r, vec3(0.8));  // below 1, so a ring always dies away instead of running off
    if (uFlavour == 3) {
        // Glide only lags behind its change: it lifts nothing, so it needs none of the bounds below.
        vec3 result = mix(c, was, clamp(1.5 * r.g, 0.0, 0.9));
        return clamp(mix(c, result, t), 0.0, 1.05);
    }
    // The change is read softened over the pixel and its eight neighbours (a 3 x 3 tent), so the
    // push never makes the finest pattern there is (two pixels wide), and the darkest and brightest
    // of those neighbours bound the result (above).
    vec3 lo = c, hi = c, cSoft = 4.0 * c, wasSoft = 4.0 * was;
    for (int y = -1; y <= 1; ++y)
        for (int x = -1; x <= 1; ++x) {
            if (x == 0 && y == 0) continue;
            vec2 o = vec2(float(x), float(y)) * uTexel;
            vec3 n = fetch(uMemory, vUV + o).rgb;
            float w = (x == 0 || y == 0) ? 2.0 : 1.0;
            lo = min(lo, n);
            hi = max(hi, n);
            cSoft += w * n;
            wasSoft += w * fetch(uRaw, vUV + o).rgb;
        }
    cSoft /= 16.0;
    wasSoft /= 16.0;
    vec3 change = cSoft - wasSoft;
    if (uKnobC < 0.0) change = mix(change, vec3(dot(change, vec3(1.0 / 3.0))), min(1.0, -0.5 * uKnobC));
    vec3 result;
    if (uFlavour == 2) {
        // Lightness alone rings, and harder (half as much again), so it differs from Ripple even
        // on a grey picture, where the two would otherwise move the same.
        float l = lum(c), d = lum(cSoft) - lum(wasSoft);
        result = c * (l + min(0.8, 1.5 * r.g) * d) / max(l, 1e-4);
    } else {
        result = c + r * change;
        if (uFlavour == 1) result += 0.5 * glint * abs(change);  // and each glint catches the light
    }
    result = clamp(result, lo, hi);
    return clamp(mix(c, result, t), 0.0, 1.05);
}

// Current (flowing noise warp, 18 Oct 2026): the memory drifts on a slow current made of several
// sizes of noise, each folded through the next (a warped noise), so it bends and pools instead of
// swirling evenly. Knob A the speed (plain: 3 pixels a pass), knob B the size of the current's
// swirls, knob C the turbulence (up, the smaller sizes take over and it boils; down, only the
// largest flow is left). Flavours: River (the current runs one way, left to right, round its
// bends); Marble (deeply folded, so it draws long veins); Eddies (it turns round its own swirls);
// Storm (fast and gusting, the sizes racing past each other). Written for Thauma.
vec2 currentFlow(vec2 p, float size, float turb, float time) {
    vec2 q = p / size;
    vec2 fold = vec2(softNoise(q + vec2(0.0, time), 127u), softNoise(q + vec2(5.2, -time), 131u)) - 0.5;
    float depth = uFlavour == 1 ? 3.0 : 1.2;
    vec2 f = swirl(q + depth * fold, time, 137u);
    f += turb * 0.5 * swirl(2.1 * q + depth * fold, 1.7 * time, 139u);
    f += turb * turb * 0.25 * swirl(4.3 * q, 2.9 * time, 149u);
    return f;
}

vec3 current(vec2 p, float e, vec2 k) {
    float speed = 3.0 * grow(k.x, 1.5) * uPixel * e * uFrames;
    float size = 0.6 * grow(k.y, 1.2);
    float turb = clamp(1.0 + 0.5 * uKnobC, 0.0, 2.0);
    float time = uTime * (uFlavour == 3 ? 0.25 : 0.05);
    vec2 f = currentFlow(p, size, turb, time);
    if (uFlavour == 0) f = f * 0.6 + vec2(0.8, 0.0);
    else if (uFlavour == 2) f = vec2(-f.y, f.x) + 0.6 * vec2(-p.y, p.x) / (0.3 + length(p));
    else if (uFlavour == 3) speed *= 1.0 + 1.5 * smoothstep(0.4, 0.8, softNoise(vec2(uTime * 0.6, 0.0), 151u));
    // Knob D, heading (15 Nov 2026, docs/design/stage-rework/current.md): River's steady drift turns
    // round, up to half a turn each way (a quarter up runs it upward); in Marble, Eddies and Storm,
    // which have no one way, every arrow of the current turns, up to a quarter turn: up, the swirls
    // turn into drains and the memory gathers into pools and lines; down, into springs it spreads from.
    if (uKnobDE.x != 0.0) {
        float kd = clamp(uKnobDE.x, -2.0, 2.0);
        if (uFlavour == 0) {
            float a = kd * 0.25 * kTurn;
            f += 0.8 * vec2(cos(a) - 1.0, sin(a));
        } else {
            float a = kd * 0.125 * kTurn;
            f = mat2(cos(a), sin(a), -sin(a), cos(a)) * f;
        }
    }
    if (uKnobDE.y == 0.0) return at(p - speed * f / max(1.0, length(f) * 0.6));
    // Knob E, crispness: every pass the carry reads between pixels, blending the four nearest, and
    // that softens the memory a little each pass, so a long current goes soft.
    vec2 from = p - speed * f / max(1.0, length(f) * 0.6);
    float ke = clamp(uKnobDE.y, -2.0, 2.0);
    float t = e * min(1.0, uFrames);
    vec3 c = at(from);
    if (ke > 0.0) {
        // Up: the carried point is read through a sharper curve over the sixteen pixels round it (the
        // Catmull-Rom cubic, in five blended reads, its four corner pixels left out), which hardly
        // softens at all, eased in from the plain read (all of it from a quarter of the way up, at full amount).
        // It is kept between the darkest and brightest of its five reads, so the curve's overshoot
        // never lifts anything above its surroundings and nothing builds round the loop (Ring's
        // 13 Nov lesson, docs/design/stages.md).
        vec2 size = 1.0 / uTexel;
        vec2 at0 = toUV(from) * size;
        vec2 mid = floor(at0 - 0.5) + 0.5;
        vec2 g = at0 - mid;
        vec2 w0 = g * (-0.5 + g * (1.0 - 0.5 * g));
        vec2 w1 = 1.0 + g * g * (-2.5 + 1.5 * g);
        vec2 w2 = g * (0.5 + g * (2.0 - 1.5 * g));
        vec2 w3 = g * g * (-0.5 + 0.5 * g);
        vec2 w12 = w1 + w2;
        vec2 u0 = (mid - 1.0) / size, u3 = (mid + 2.0) / size, u12 = (mid + w2 / w12) / size;
        vec3 s0 = fetch(uMemory, vec2(u12.x, u0.y)).rgb, s1 = fetch(uMemory, vec2(u0.x, u12.y)).rgb;
        vec3 s2 = fetch(uMemory, u12).rgb, s3 = fetch(uMemory, vec2(u3.x, u12.y)).rgb;
        vec3 s4 = fetch(uMemory, vec2(u12.x, u3.y)).rgb;
        float k0 = w12.x * w0.y, k1 = w0.x * w12.y, k2 = w12.x * w12.y, k3 = w3.x * w12.y, k4 = w12.x * w3.y;
        vec3 sharp = (s0 * k0 + s1 * k1 + s2 * k2 + s3 * k3 + s4 * k4) / (k0 + k1 + k2 + k3 + k4);
        vec3 lo = min(min(min(s0, s1), min(s2, s3)), s4);
        vec3 hi = max(max(max(s0, s1), max(s2, s3)), s4);
        // Past half way up the curve's own lift over the plain read is added again, up to once more
        // at the end, so the far end of the knob sharpens a little past where it started.
        sharp += max(0.0, ke - 1.0) * (sharp - c);
        return mix(c, clamp(sharp, lo, hi), min(1.0, 2.0 * ke * t));
    }
    // Down: the carried pixel is drawn toward the average of the four pixels round it (four more
    // reads), so the current softens faster, like wet watercolour.
    float h = uTexel.y;
    vec3 around = 0.25 * (at(from + vec2(h, 0.0)) + at(from - vec2(h, 0.0)) + at(from + vec2(0.0, h)) + at(from - vec2(0.0, h)));
    return mix(c, 0.2 * (c + 4.0 * around), min(1.0, -0.75 * ke * t));
}

// Delay (delay line, 18 Oct 2026): copies of the memory from up to two seconds ago are laid back
// over it every pass, screen-like (never past white), each older one fainter, and fed round the
// loop again, so a movement repeats as a train of echoes. Knob A the delay to the oldest copy
// (a quarter of a second to two, half a second plain), knob B the feedback (how strongly the
// copies come back; past the middle they build into a long tail), knob C the spacing (up, the
// copies bunch towards the oldest; down, towards the newest). Flavours: Even (as described);
// Ping-pong (copies alternate left and right of where they were); Shrink (each older copy smaller,
// a tunnel of echoes); Spectrum (each older copy's colour turned further round the wheel). The
// copies are kept at a third of the size, so they come back a little soft. Written for Thauma.
vec3 echoTap(sampler2D tap, vec2 p, int i) {
    vec2 q = p;
    // Knob E "echo turn" (15 Nov 2026; docs/design/stage-rework/delay.md): each older copy is turned
    // a little further about the middle of the screen (the newest by 0.08 radian at +100%, the oldest
    // by four times that), so the echoes, fed round the loop, wind into a spiral; down turns the
    // other way. A fixed turn per copy: nothing moves with time.
    if (uKnobDE.y != 0.0) q = turn(q, 0.08 * uKnobDE.y * float(i + 1));
    if (uFlavour == 1) q.x += (i % 2 == 0 ? 1.0 : -1.0) * 0.02 * float(i + 1);
    else if (uFlavour == 2) q *= 1.0 + 0.08 * float(i + 1);
    vec3 c = fetch(tap, toUV(q)).rgb;
    if (uFlavour == 3) c = turnHue(c, 0.6 * float(i + 1));
    return c;
}

// Knob D "echo blend" (15 Nov 2026; docs/design/stage-rework/delay.md), only off its middle. The middle is
// the copies laid on screen-like, as above. Down, the copies darken the memory instead (each one
// multiplies it, channel by channel, so a white copy leaves a dark ghost and a red one a cyan shade):
// shadow ghosts. Up, the copies are laid on solid: oldest first, each covers the memory where it has
// something in it (a soft key on its brightness, at most half a pass), so the newest lies on top
// and mostly covers what is under it. Halfway each way is half the one and half the other; past the ends the new way grows
// stronger (twice at the far end). Neither way can add light: a darkened pixel only falls, and a
// solid copy is a mix of the memory and a copy of the memory's own past, never past the brighter of
// the two; each copy covers at most half a pass, so a copy never snaps in.
vec3 delayBlend(vec2 p, vec3 c, vec3 add, float level, vec3 sum) {
    float d = uKnobDE.x, u = min(abs(d), 1.0), more = 1.0 + max(abs(d) - 1.0, 0.0);
    vec3 screen = 1.0 - (1.0 - clamp(c, 0.0, 1.0)) * (1.0 - add) + max(c - 1.0, vec3(0.0));
    vec3 other;
    if (d < 0.0) {
        // Only where a copy is clearly brighter than the memory is now: where something was and has
        // gone. A still background matches its own copies (in Even, with E at rest) and stays as it is,
        // and the copies' softness (a third of the size) at a still edge falls under the 0.06 margin, so
        // edges do not grow rims. Where the copies are moved (Ping-pong, Shrink, E) or recoloured
        // (Spectrum), a still picture gets thin offset shadows at its edges; it settles there, as the
        // new picture comes back each pass, and is not eaten away.
        float weights = dot(uTapOn, vec4(1.0, 0.75, 0.55, 0.4));
        vec3 gone = max(sum - weights * (clamp(c, 0.0, 1.0) + 0.06), vec3(0.0));
        other = c * (1.0 - clamp(more * 1.5 * level * gone, 0.0, 1.0));
    } else {
        other = c;
        vec3 t;
        t = echoTap(uTap3, p, 3);
        other = mix(other, t, min(0.5, uTapOn.w * 0.4 * more * 2.0 * level * smoothstep(0.03, 0.2, lum(t))));
        t = echoTap(uTap2, p, 2);
        other = mix(other, t, min(0.5, uTapOn.z * 0.55 * more * 2.0 * level * smoothstep(0.03, 0.2, lum(t))));
        t = echoTap(uTap1, p, 1);
        other = mix(other, t, min(0.5, uTapOn.y * 0.75 * more * 2.0 * level * smoothstep(0.03, 0.2, lum(t))));
        t = echoTap(uTap0, p, 0);
        other = mix(other, t, min(0.5, uTapOn.x * 1.0 * more * 2.0 * level * smoothstep(0.03, 0.2, lum(t))));
    }
    return mix(screen, other, u);
}

vec3 delayStage(vec2 p, float e, vec2 k) {
    vec3 c = at(p);
    float level = 0.18 * grow(k.y, 1.2) * e * min(1.0, uFrames);
    vec3 sum = vec3(0.0);
    sum += uTapOn.x * 1.0 * echoTap(uTap0, p, 0);
    sum += uTapOn.y * 0.75 * echoTap(uTap1, p, 1);
    sum += uTapOn.z * 0.55 * echoTap(uTap2, p, 2);
    sum += uTapOn.w * 0.4 * echoTap(uTap3, p, 3);
    vec3 add = clamp(level * sum, 0.0, 1.0);
    if (uKnobDE.x != 0.0) return delayBlend(p, c, add, level, sum);
    return 1.0 - (1.0 - clamp(c, 0.0, 1.0)) * (1.0 - add) + max(c - 1.0, vec3(0.0));
}

// Ferment (reaction-diffusion, 25 Oct 2026): a culture grows over the memory. The culture is the
// kept chemistry in uSide (U in red, V in green; ferment.glsl, Gray and Scott's reaction on
// Pearson's 1993 map), stepped several times just before this pass and seeded by the memory's
// bright parts, so shapes feed what grows out of them. Here V, the grown part, is drawn into the
// memory: a soft threshold of V (the pattern), coloured by the memory around it (a soft read six
// pixels out, at least as bright as a dim pale culture colour, which shows where the memory is
// dark), mixed in
// by the amount. Knob A "feed" moves Pearson's F about the flavour's point, knob B "cell size"
// slows or speeds the reaction against the spreading (larger or smaller cells) and knob C
// "growth" sets how many steps run a pass; all three act in the chemistry's pass. Flavours, each a
// point on Pearson's map and a way of drawing it: Coral (branching mazes, lit, dark between);
// Cells (spots that split and multiply, lit, with bright rims); Waves (restless fronts that chase
// each other, drawn as glowing lines over the picture); Etch (holes in a sheet, cut dark into the
// picture). Written for Thauma from the published equations.
vec3 ferment(vec2 p, float e, vec2 k) {
    float v = sideAt(p).g;
    vec3 here = at(p);
    vec3 around = soft5(p, 6.0 * uPixel);
    float top = max(max(around.r, around.g), around.b);
    // The culture takes the colour of the memory around it at that brightness, never darker than a
    // dim pale culture colour, so it shows in the dark and never lifts a lit place toward white.
    vec3 ink = mix(vec3(0.3, 0.27, 0.2), around / max(top, 1e-3) * max(top, 0.3), smoothstep(0.02, 0.15, top));
    float pat = smoothstep(0.12, 0.3, v);
    // Knob D "grows in" (15 Nov 2026, docs/design/stage-rework/ferment.md), its up half: the culture
    // shows only on the lit parts (the brightest channel of the soft read around above 0.35 to 0.5,
    // which the culture's own dim pale colour on black never reaches, and which a lit place keeps
    // under the culture's lines, as they take its colour). The chemistry still grows everywhere, so
    // a shape moving into the dark finds the culture already there. Its down half is in ferment.glsl.
    if (uKnobDE.x > 0.0) pat *= mix(1.0, smoothstep(0.35, 0.5, top), min(uKnobDE.x, 1.0));
    vec3 result;
    if (uFlavour == 1) {
        float rim = 4.0 * pat * (1.0 - pat);
        result = mix(here * 0.6, ink * 0.8, pat) + 0.5 * rim * ink;
    } else if (uFlavour == 2) {
        float front = 4.0 * pat * (1.0 - pat);
        result = mix(here * (1.0 - 0.7 * pat), ink, front);
    } else if (uFlavour == 3) {
        result = here * (1.0 - 0.85 * pat);
    } else {
        result = mix(here * 0.55, ink, pat);
    }
    return clamp(mix(here, result, e), 0.0, 1.05);
}

// Mould (slime-mould agents, 25 Oct 2026): a swarm of simple agents crawls over the memory, each
// following the trail the others leave (Jeff Jones, Artificial Life 16, 2010), so the trail draws
// itself into living veins and networks that join the picture's bright parts (they are projected
// into the trail as food). The trail map is the kept picture in uSide (red; mould_agents.glsl,
// mould_trail.glsl and the points pass, stepped just before this pass). Here the veins are drawn
// into the memory: how much trail lies here, softly limited (1 - e^(-trail / 25)), in the colour
// of the memory around at that brightness (as Ferment draws, never darker than a dim pale yellow),
// mixed in by the amount. Knob A "network size" scales the sensor offset (finer or coarser networks),
// knob B "branching" the sensor angle (the pattern family), knob C "fade" how long the trail lasts;
// all three act in the agents' passes. Flavours: Network (the paper's classic veins, lit); Swarm
// (agents twice as fast with a wide sensor and turn: streams and loops that keep moving); Lace
// (a narrow sensor and a small turn: fine, crossing threads); Rot (the network's veins eat dark
// into the picture). Written for Thauma from the published method.
vec3 mould(vec2 p, float e, vec2 k) {
    float vein = 1.0 - exp(-max(sideAt(p).r, 0.0) / 25.0);
    vec3 here = at(p);
    vec3 around = soft5(p, 6.0 * uPixel);
    float top = max(max(around.r, around.g), around.b);
    vec3 ink = mix(vec3(0.32, 0.3, 0.12), around / max(top, 1e-3) * max(top, 0.32), smoothstep(0.02, 0.15, top));
    vec3 result = uFlavour == 3 ? here * (1.0 - 0.85 * vein) : mix(here * 0.5, ink, vein);
    return clamp(mix(here, result, e), 0.0, 1.05);
}

// Culture (continuous Life, 25 Oct 2026): living blobs, worms and gliders crawl over the memory.
// The life field is the kept picture in uSide (red; culture.glsl, Rafler's SmoothLife, stepped just
// before this pass), brought to life wherever the memory is bright. Here the living part (a soft
// threshold of the field, 0.3 to 0.7) is drawn into the memory in the colour of the memory around
// it, as Ferment draws, mixed in by the amount. Knob A "birth" moves the birth and survival
// ranges, knob B "creature size" the creatures' size, knob C "pace" how many life steps run a pass; all
// three act in the life pass. Flavours: Gliders (the paper's numbers and its step of whole
// generations: crescents that glide and split); Worms (the same numbers with a smooth step: a
// slowly settling maze); Boil (wider birth and survival with a smooth step: cells that churn and
// bud); Bubbles (Boil's life drawn as bright rims round dark insides). Written for Thauma from the
// published equations.
vec3 culture(vec2 p, float e, vec2 k) {
    float f = sideAt(p).r;
    float life = smoothstep(0.3, 0.7, f);
    vec3 here = at(p);
    vec3 around = soft5(p, 6.0 * uPixel);
    float top = max(max(around.r, around.g), around.b);
    vec3 ink = mix(vec3(0.2, 0.3, 0.28), around / max(top, 1e-3) * max(top, 0.3), smoothstep(0.02, 0.15, top));
    vec3 result;
    if (uFlavour == 3) {
        float rim = 4.0 * life * (1.0 - life);
        result = mix(here * (1.0 - 0.6 * life), ink, rim);
    } else {
        result = mix(here * 0.5, ink, life);
    }
    if (uKnobDE.x != 0.0) {
        // Knob D "ghosts" (15 Nov 2026, docs/design/stage-rework/culture.md): where a creature has just
        // died its ghost (the dead part, kept in green by culture.glsl) fades out. Up, the ghost is pale
        // ink, at most half the ink the living draw and never darker than the stage draws there today,
        // so it adds no light round the loop and Gliders' whole-generation steps no longer blink out;
        // down, it is a shadow that darkens the picture where the creature was.
        float d = clamp(uKnobDE.x, -2.0, 2.0);
        float g = sideAt(p).g;
        float fade = smoothstep(0.0, 0.5, abs(d));
        if (d > 0.0)
            result = max(result, mix(result, ink * 0.5, g * g * fade));
        else
            result *= 1.0 - 0.8 * g * fade;
    }
    return clamp(mix(here, result, e), 0.0, 1.05);
}

// Palindrome (25 Oct 2026): the memory's last moments read backwards and fed back in, so trails
// run the wrong way: a ghost shrinks back into what made it. The read head (engine_trails.cpp,
// palindromeAge) moves back through Delay's ring of the past faster than time goes forward, turns
// and comes home; the two ring pictures either side of it arrive as uTap0 and uTap1 with their
// shares in uTapOn.xy. Knob A the length (how far back), knob B the reverse share (how much of the
// past replaces the memory each pass; past the middle it takes over), knob C the turn shape.
// Flavours: Pendulum (a smooth swing through time); Bounce (an even speed and a hard turn, the past
// rushing back a little larger); Bar rewind (the last beat of each bar runs backwards, cooled like a
// rewound tape); Tape stop (the past slows to a halt, softened and warmed, then lurches home). The
// tints keep each colour's lightness, so a tint fed back settles instead of building. Written for Thauma.
vec3 palindrome(vec2 p, float e, vec2 k) {
    vec3 c = at(p);
    if (uTapOn.z <= 0.0) return c;
    vec2 q = uFlavour == 1 ? p * 0.985 : p;
    vec3 past = uTapOn.x * fetch(uTap0, toUV(q)).rgb + uTapOn.y * fetch(uTap1, toUV(q)).rgb;
    if (uFlavour == 3) {
        vec2 d = vec2(2.0 * uPixel, 0.0);
        vec3 around = uTapOn.x * (fetch(uTap0, toUV(q + d)).rgb + fetch(uTap0, toUV(q - d)).rgb) +
                      uTapOn.y * (fetch(uTap1, toUV(q + d)).rgb + fetch(uTap1, toUV(q - d)).rgb);
        past = 0.5 * past + 0.25 * around;
    }
    if (uFlavour == 2 || uFlavour == 3) {
        vec3 tint = uFlavour == 2 ? vec3(0.8, 0.97, 1.3) : vec3(1.15, 0.97, 0.75);
        past = mix(past, lum(past) * tint / lum(tint), 0.3);
    }
    float share = clamp(0.3 * grow(k.y, 1.2) * e * min(1.0, uFrames), 0.0, 0.9);
    return mix(c, past, share);
}

// ---- The stages that listen (26 Oct 2026, docs/design/feedback-modes.md). Written for Thauma. ----

float soundWave(float t) { return texture(uSoundTex, vec2((clamp(t, 0.0, 1.0) * 511.0 + 0.5) / 512.0, 0.25)).r; }
float soundChannel(int c) { return texelFetch(uSoundTex, ivec2(clamp(c, 0, 63), 1), 0).r; }

// Clockwork: the memory cut into rings, each turned by its own share of a cycle (2, 3, 4, 5... times
// a cycle, there and back), so between downbeats the picture shears and on the one every ring is
// home. The engine works out each ring's turn this pass (uTurn); kicks nudge them a notch.
// Flavours: Rings; Slices (pie slices slide out and back instead of turning); Squares (nested
// squares turn); Gears (neighbouring rings turn opposite ways). Knob B the rings, C the cycle.
// Knob D seams (16 Nov 2026, docs/design/stage-rework/clockwork.md): the lines where one ring (slice,
// square) meets the next. Up, the seams darken a little each pass, so the rings read as separate
// parts, as gears do; down, they take the brightest colour just across and along them, so they glow
// in the picture's own colours, never brighter than the memory around them and never past 1.
vec2 clockworkFrom(vec2 p, float e, int n) {
    if (uFlavour == 1) {
        float a = atan(p.y, p.x) / kTurn + 0.5;
        int i = clamp(int(a * float(n)), 0, n - 1);
        return p * (1.0 - 0.35 * uTurn[i] * e);
    }
    float r = uFlavour == 2 ? max(abs(p.x), abs(p.y)) : length(p);
    int i = clamp(int(r / 0.95 * float(n)), 0, n - 1);
    float a = uTurn[i] * e;
    if (uFlavour == 3 && (i & 1) == 1) a = -a;
    return turn(p, -a);
}

vec3 clockworkSeams(vec2 p, float e, int n, vec3 c) {
    float d = uKnobDE.x;
    float hw = uPixel * (1.5 + 1.5 * min(abs(d), 2.0));
    float r, gap;
    vec2 across, along;
    if (uFlavour == 1) {
        // Slices: the seams are the spokes between slices; the distance is the arc to the nearest one.
        r = length(p);
        float a = (atan(p.y, p.x) / kTurn + 0.5) * float(n);
        gap = r > 0.0 ? r * abs(a - floor(a + 0.5)) / float(n) * kTurn : 0.0;
        along = r > 0.0 ? p / r : vec2(1.0, 0.0);
        across = vec2(-along.y, along.x);
    } else {
        // Rings, Squares, Gears: the seams are the borders between rings, none past the outer one.
        bool square = uFlavour == 2;
        r = square ? max(abs(p.x), abs(p.y)) : length(p);
        float w = 0.95 / float(n);
        float j = clamp(floor(r / w + 0.5), 1.0, float(n - 1));
        gap = abs(r - j * w);
        if (square) across = abs(p.x) > abs(p.y) ? vec2(sign(p.x), 0.0) : vec2(0.0, sign(p.y));
        else across = r > 0.0 ? p / r : vec2(1.0, 0.0);
        along = vec2(-across.y, across.x);
    }
    float m = 1.0 - smoothstep(0.5 * hw, hw, gap);
    if (m <= 0.0) return c;
    if (d > 0.0) return c * (1.0 - m * clamp(0.25 * d * e * uFrames, 0.0, 1.0));
    float reach = hw + 2.0 * uPixel;
    vec3 bright = max(max(at(clockworkFrom(p + across * reach, e, n)), at(clockworkFrom(p - across * reach, e, n))),
                      max(at(clockworkFrom(p + along * 4.0 * reach, e, n)), at(clockworkFrom(p - along * 4.0 * reach, e, n))));
    return mix(c, min(max(c, bright), vec3(1.0)), m * clamp(-0.6 * d * e * uFrames, 0.0, 1.0));
}

vec3 clockwork(vec2 p, float e, vec2 k) {
    int n = clamp(int(floor(5.0 + 1.5 * k.y + 0.5)), 2, 8);
    vec3 c = at(clockworkFrom(p, e, n));
    if (uKnobDE.x != 0.0) c = clockworkSeams(p, e, n, c);
    return c;
}

// Skyline: each column belongs to a band of pitch, bass on the left, and the louder its band the
// more that column of the memory is stretched away from the floor, so the trails rise in towers that
// jump with the music. Flavours: Bars (from the bottom up); Mirror (bass in the middle, from a
// middle line both ways); Sunburst (bands round the centre, stretched outwards); Icicles (hanging
// from the top). Knob A the height, B the columns (sizing the strip's channels), C moves the floor,
// D the gaps (16 Nov 2026, docs/design/stage-rework/skyline.md): up, black gaps between the columns;
// down, the columns melt into mountains.

// Knob D down: each column's push becomes a tent-weighted share of its neighbours' (x is the place in
// columns), so the steps turn into slopes: at -100% straight ridges from one column's middle to the
// next; past it, on a mover, wider rounded hills over up to two and a half columns each way. Only
// moves where the memory is read, never adds light. The edge columns stand in for the ones past them.
float skylineMelt(float x, float n, float steps) {
    float d = -uKnobDE.x;
    float r = 1.0 + 1.5 * clamp(d - 1.0, 0.0, 1.0);
    int c = int(floor(x));
    float sum = 0.0, weights = 0.0;
    for (int j = -2; j <= 2; ++j) {
        float w = max(0.0, 1.0 - abs(float(c + j) + 0.5 - x) / r);
        sum += w * soundChannel(clamp(c + j, 0, int(n) - 1));
        weights += w;
    }
    return mix(steps, sum / max(weights, 1e-4), clamp(d, 0.0, 1.0));
}

// Knob D up: how much of a black gap this place is in, on the lines between the columns (not the
// picture's edges, nor the middle line Mirror and Sunburst fold on): a fifth of a column wide at
// +100%, two fifths at a mover's far end, its edges one pixel soft (x the place in columns, perPixel
// columns a pixel). Where the gap would be thinner than a pixel (Sunburst's middle) it fades out
// instead of turning everything grey.
float skylineGap(float x, float n, float perPixel) {
    if (n < 2.0) return 0.0;
    float half_ = 0.1 * clamp(uKnobDE.x, 0.0, 2.0);
    float dist = abs(x - clamp(floor(x + 0.5), 1.0, n - 1.0));
    float soft = 0.5 * perPixel;
    return (1.0 - smoothstep(half_ - soft, half_ + soft, dist)) * clamp(2.0 * half_ / max(perPixel, 1e-6), 0.0, 1.0);
}

vec3 skyline(vec2 p, float e, vec2 k) {
    float n = max(1.0, uSound.z);
    float u;
    if (uFlavour == 1) u = abs(p.x) / (0.5 * uAspect);
    else if (uFlavour == 2) u = abs(atan(p.x, p.y)) / kHalfTurn;
    else u = p.x / uAspect + 0.5;
    int c = clamp(int(u * n), 0, int(n) - 1);
    float f = 0.025 * grow(k.x, 1.0) * soundChannel(c) * e * min(uFrames, 4.0);
    // Knob D: down melts the columns' pushes together; up darkens the gaps a share each pass (half at
    // full), so they sink to black in a few frames and stay put.
    float dark = 0.0;
    if (uKnobDE.x < 0.0) f = 0.025 * grow(k.x, 1.0) * skylineMelt(u * n, n, soundChannel(c)) * e * min(uFrames, 4.0);
    if (uKnobDE.x > 0.0) {
        float perPixel = uFlavour == 2 ? uTexel.y / (kHalfTurn * max(length(p), 1e-4)) : (uFlavour == 1 ? 2.0 : 1.0) * uTexel.x;
        dark = skylineGap(u * n, n, n * perPixel) * clamp(0.5 * e * uFrames, 0.0, 1.0);
    }
    if (uFlavour == 2) {
        vec2 centre = vec2(0.0, 0.2 * uKnobC);
        if (dark > 0.0) return at(centre + (p - centre) / (1.0 + f)) * (1.0 - dark);
        return at(centre + (p - centre) / (1.0 + f));
    }
    float floorY = uFlavour == 3 ? 0.5 : (uFlavour == 1 ? 0.0 : -0.5);
    floorY = clamp(floorY + 0.2 * uKnobC, -0.5, 0.5);
    float side = p.y - floorY;
    if ((uFlavour == 0 && side < 0.0) || (uFlavour == 3 && side > 0.0)) return at(p);
    if (dark > 0.0) return at(vec2(p.x, floorY + side / (1.0 + f))) * (1.0 - dark);
    return at(vec2(p.x, floorY + side / (1.0 + f)));
}

// Lathe: the memory turns in rings and the sound's own wave is the needle: each ring is nudged
// forwards or back by its moment of the wave (the engine steadies and scales it, uSoundTex row 0),
// so bass swirls broad S-shapes into the rings and noise shatters them into fine grooves.
// Flavours: Rings (the wave runs outwards); Spokes (it runs round, and pushes the rings in and out);
// Spiral (laid along one groove, as on a record); Flat (rows pushed sideways). Knob A the cut, B the
// spin (bars a turn; the engine's uTurn[0]), C the lock.
vec3 lathe(vec2 p, float e, vec2 k) {
    float cut = 0.07 * grow(k.x, 0.7) * e * min(uFrames, 4.0);
    float spin = uTurn[0] * e;
    float r = length(p), ang = atan(p.y, p.x);
    if (uFlavour == 1) {
        float w = soundWave(ang / kTurn + 0.5);
        return at(turn(p, -spin) * (1.0 - 0.5 * cut * w));
    }
    if (uFlavour == 3) {
        float w = soundWave(p.y + 0.5);
        return at(p - vec2(0.5 * cut * w + 0.05 * spin, 0.0));
    }
    float t = uFlavour == 2 ? fract(4.0 * r / 0.95 - ang / kTurn) : r / 0.95;
    return at(turn(p, -(spin + cut * soundWave(t))));
}

// Filings: three magnets in a triangle, as strong as the bass, the mids and the highs, comb the
// memory into fur along their field lines (the memory is averaged along each line, eight reads each
// way), so the fur swings towards whatever is loudest. Flavours: Three magnets; Bar magnet (the
// bass a north pole, the highs a south one); Hit flip (the triangle upside down, and each hit swaps
// the poles over, eased by the engine's uSound.y); Orbit (the magnets circle once a bar). Knob A the fur, B the spread, C turns
// the triangle (the engine's uSound.w). Knob D pole colours (16 Nov 2026,
// docs/design/stage-rework/filings.md): up, the fur takes the colour of whichever magnet combs it
// most (bass amber, mids teal, highs magenta); down, the fur darkens away from the magnets. At
// rest the stage runs its old lines.
vec2 filingsField(vec2 p, float spread) {
    vec2 b = vec2(0.0);
    float flip = uFlavour == 2 ? uSound.y : 1.0;
    if (uFlavour == 1) {
        vec2 axis = vec2(cos(uSound.w), sin(uSound.w)) * spread;
        vec2 d0 = p - axis, d1 = p + axis;
        b += (0.05 + soundChannel(0)) * d0 / (dot(d0, d0) + 0.002);
        b -= (0.05 + soundChannel(2)) * d1 / (dot(d1, d1) + 0.002);
        return b;
    }
    for (int i = 0; i < 3; ++i) {
        float a = uSound.w + kTurn * float(i) / 3.0 + (uFlavour == 2 ? 0.75 : 0.25) * kTurn;
        vec2 d = p - spread * vec2(cos(a), sin(a));
        float pole = (i == 1 ? -1.0 : 1.0) * flip;
        b += pole * (0.05 + soundChannel(i)) * d / (dot(d, d) + 0.002);
    }
    return b;
}

// Knob D on the combed fur. Up: each magnet's pull here (its eased sound over its distance
// squared, then squared again, so the nearest magnet mostly wins and a loud one widens its share)
// picks the colour, and the fur turns to that colour at its own brightest channel, so no channel
// ever rises above the brightest the fur already holds (the loop cannot build light). Down
// (filingsFar): how far this point lies from every magnet, 0 at a pole to 1 far away (a soft
// circle a quarter screen height plus half the spread), which filings fades by each pass. Neither
// reads the time; the colours follow the sound through the magnets, as the fur's direction does.
vec2 filingsPole(int i, vec2 p, float spread) {  // from magnet i (0 bass, 1 mids, 2 highs) to p
    if (uFlavour == 1) {  // the bar's two poles: bass north, highs south
        vec2 axis = vec2(cos(uSound.w), sin(uSound.w)) * spread;
        return i == 0 ? p - axis : p + axis;
    }
    float a = uSound.w + kTurn * float(i) / 3.0 + (uFlavour == 2 ? 0.75 : 0.25) * kTurn;
    return p - spread * vec2(cos(a), sin(a));
}
vec3 filingsPoles(vec2 p, float spread, vec3 fur) {
    const vec3 kPole[3] = vec3[3](vec3(1.0, 0.45, 0.1), vec3(0.1, 0.7, 1.0), vec3(1.0, 0.25, 0.95));
    vec3 tint = vec3(0.0);
    float pull = 0.0;
    for (int i = 0; i < 3; ++i) {
        if (uFlavour == 1 && i == 1) continue;  // the bar has no mids pole
        vec2 d = filingsPole(i, p, spread);
        float w = (0.3 + soundChannel(i)) / (dot(d, d) + 0.002);
        w *= w;
        tint += w * kPole[i];
        pull += w;
    }
    tint /= max(pull, 1e-12);
    tint /= max(max(tint.r, max(tint.g, tint.b)), 1e-3);
    return mix(fur, tint * max(fur.r, max(fur.g, fur.b)), min(uKnobDE.x, 1.0));
}
float filingsFar(vec2 p, float spread) {
    float nearest = 1e9;
    for (int i = 0; i < 3; ++i) {
        if (uFlavour == 1 && i == 1) continue;
        vec2 d = filingsPole(i, p, spread);
        nearest = min(nearest, dot(d, d));
    }
    float reach = 0.25 + 0.5 * spread;
    return 1.0 - exp(-nearest / (reach * reach));
}

// The fur is combed one way along the lines (what lies upstream weighs a little more), so swapping
// the poles over turns the combing round.
vec3 filings(vec2 p, float e, vec2 k) {
    float spread = 0.3 * grow(k.y, 0.5);
    float step = 0.01 * grow(k.x, 1.0);  // screen heights, so the fur is as long at any size
    vec3 sum = at(p);
    float weight = 1.0;
    vec2 fwd = p, back = p;
    for (int i = 0; i < 8; ++i) {
        vec2 bf = filingsField(fwd, spread), bb = filingsField(back, spread);
        fwd += step * bf / max(length(bf), 1e-5);
        back -= step * bb / max(length(bb), 1e-5);
        sum += 0.6 * at(fwd) + 1.4 * at(back);
        weight += 2.0;
    }
    float strength = clamp(uSound.x, 0.0, 1.5);
    if (uKnobDE.x != 0.0) {
        float rate = min(1.0, 0.3 * e * min(uFrames, 4.0) * (0.3 + strength));
        if (uKnobDE.x > 0.0) return mix(at(p), filingsPoles(p, spread, sum / weight), rate);
        // Down: the old combing, then a fade at a pace with no sound in it, so it never pulses.
        float fade = min(-uKnobDE.x, 1.0) * filingsFar(p, spread) * min(1.0, 0.3 * e * min(uFrames, 4.0));
        return mix(at(p), sum / weight, rate) * (1.0 - fade);
    }
    return mix(at(p), sum / weight, min(1.0, 0.3 * e * min(uFrames, 4.0) * (0.3 + strength)));
}

// The pyramid at `size` screen heights: the memory blurred to that size (finer than its first
// level reads the first level).
vec3 pyramidAt(vec2 p, float size) {
    vec2 uv = toUV(p);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec3(0.0);
    return textureLod(uPyramid, uv, max(0.0, log2(size / (2.0 * uTexel.y)))).rgb;
}

// The pyramid at `size`, smoothed: four reads round the point, so the coarse sizes (a few texels
// across) do not show their blocks (Octaves adds them back up, where blocks would show).
vec3 pyramidSoft(vec2 p, float size) {
    vec2 uv = toUV(p);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec3(0.0);
    float lod = max(0.0, log2(size / (2.0 * uTexel.y)));
    vec2 d = 0.7 * exp2(floor(lod) + 1.0) * uTexel;
    return 0.25 * (textureLod(uPyramid, uv + vec2(d.x, d.y), lod).rgb + textureLod(uPyramid, uv + vec2(-d.x, d.y), lod).rgb +
                   textureLod(uPyramid, uv + vec2(d.x, -d.y), lod).rgb + textureLod(uPyramid, uv - d, lod).rgb);
}

// Mass: how heavy the memory is here, at one size: its brightness, or for Holes its darkness.
float massHeavy(vec2 p, float size) {
    float l = lum(pyramidAt(p, size));
    return uFlavour == 1 ? 1.0 - l : l;
}

// Mass: the memory has weight, and everything flows round its heavy parts along their contours
// (lines of equal weight), as if the trails were gravity that bends space round its own light.
// The weight is read at five sizes (about 1% to 20% of the screen), so a mass pulls from far
// away; reach (knob B) leans that towards the large sizes. Flavours: Orbit (bright is heavy:
// trails circle round their own light); Holes (dark is heavy, and the dark parts flow while the
// bright ones stay put); Counter (the near pull turns one way and the far pull the other, so
// the picture shears into bands); Rings (the flow gathers the picture onto rings of equal
// weight round each mass). Knob A the weight, B the reach, C the pull: up, the trails fall
// into the masses as they circle; down, they are flung out.
// Knob D horizon (15 Nov 2026, docs/design/stage-rework/mass.md): up, the heart of each heavy mass
// goes black, as if the light fell in past a horizon and was lost, leaving a dark core in a bright
// rim; down, the heart glows instead, filled with the mass's own softened light. Heavy here is the
// light standing above its surroundings (a tenth of the screen against a third), in every flavour,
// so it finds the masses' hearts and not the whole bright screen. The glow only ever lifts a point
// towards the soft light round it, never past it or 1, so it cannot build round the loop.
vec3 massHorizon(vec3 c, vec2 p, float e) {
    float near = lum(pyramidAt(p, 0.08)), far = lum(pyramidAt(p, 0.32));
    float heart = smoothstep(0.15, 0.7, (near - far) / max(near, 0.02));
    heart *= heart;
    float t = min(1.0, abs(uKnobDE.x) * heart * e * min(uFrames, 4.0));
    if (uKnobDE.x > 0.0) return c * (1.0 - 0.25 * t);
    vec3 soft = min(pyramidSoft(p, 0.03), vec3(1.0));
    return mix(c, max(c, soft), 0.5 * t);
}

vec3 mass(vec2 p, float e, vec2 k) {
    vec2 g = vec2(0.0);
    float weight = 0.0, total = 0.0;
    for (int i = 0; i < 5; ++i) {
        float s = 0.012 * exp2(float(i));
        float w = exp2(0.6 * k.y * (float(i) - 2.0));
        float turnWay = (uFlavour == 2 && i >= 2) ? -1.0 : 1.0;
        vec2 slope = vec2(massHeavy(p + vec2(s, 0.0), s) - massHeavy(p - vec2(s, 0.0), s),
                          massHeavy(p + vec2(0.0, s), s) - massHeavy(p - vec2(0.0, s), s));
        g += turnWay * w * slope;
        weight += w * massHeavy(p, s);
        total += w;
    }
    g /= total;
    weight /= total;
    vec2 circle = vec2(-g.y, g.x);
    vec2 v = circle + 0.5 * uKnobC * g;
    if (uFlavour == 3) v = 2.0 * g * sin(kTurn * 4.0 * weight) + 0.5 * circle;
    v *= 4.0;
    if (uFlavour == 1) v *= 2.0 * massHeavy(p, 0.006);
    float m = length(v);
    if (m > 1.0) v /= m;
    vec3 c = at(p - v * 0.004 * grow(k.x, 1.0) * e * min(uFrames, 4.0));
    if (uKnobDE.x != 0.0) c = massHorizon(c, p, e);
    return c;
}

// Drape: the memory is printed on a cloth that the wind (and the kick) blows about, and the loop
// films the cloth each pass, so the trails stream along its folds and bellies (a cloth blown
// towards the viewer pours the picture outwards); where it turns from the light or shows its
// back it darkens, and the creases build up as the picture is drawn through them again and
// again. The cloth itself is worked out on the CPU (cloth.cpp: Silk, Canvas, Flag, Sheet; knob A
// the wind, B the stiffness, C the gust).
vec3 drape(vec2 p, float e, vec2 k) {
    vec2 n = vec2(textureSize(uCloth, 0));
    vec4 cloth = texture(uCloth, (vUV * (n - 1.0) + 0.5) / n);
    float t = e * min(uFrames, 4.0);
    vec3 c = at(p - 0.08 * t * cloth.xy);
    return c * mix(1.0, clamp(cloth.z, 0.0, 1.0), min(1.0, 0.15 * t));
}

// Octaves: the memory split into six sizes, from the finest detail to the softest glow (each the
// difference between two blurs, three times apart: a Laplacian pyramid, Burt and Adelson 1983),
// each kept and turned on its own, then added back together (untouched, they add up to the
// memory exactly). Flavours: Room (fine detail fades first, as high notes do in a hall);
// Skeleton (the soft glow fades first, sharp edges stay); Vocoder (each size lives as long as
// its own band of the sound is loud: bass the glow, highs the detail); Counter (neighbouring
// sizes turn opposite ways). Knob A how strongly the sizes' lives differ, B how far apart they
// turn, C drift (the soft sizes float up or sink while the fine ones stay). The sound (the strip)
// spins the sizes faster. Knob D size colours (16 Nov 2026, docs/design/stage-rework/octaves.md):
// up, the fine detail turns icy blue and the soft glow amber, the sizes between running from one to
// the other; down the reverse. At rest the stage returns through its old line.
//
// Knob D on one size (the difference between two blurs, so it can be negative): its colour, at
// its own brightness and sign. The brightness is the size's brightness (signed) as the colour
// would show it, but never more than its strongest channel, so no channel rises above the
// strongest the size already holds (the stage's last line holds the sum under the old stage's
// strongest channel). Reads no time.
vec3 octavesTint(vec3 band, int i) {
    const vec3 kCool = vec3(0.2, 0.6, 1.0), kWarm = vec3(1.0, 0.55, 0.15);
    float share = float(i) / 5.0;
    vec3 tint = mix(kCool, kWarm, uKnobDE.x > 0.0 ? share : 1.0 - share);
    tint /= max(tint.r, max(tint.g, tint.b));
    float l = dot(band, kLuma);
    float most = max(abs(band.r), max(abs(band.g), abs(band.b)));
    return tint * sign(l) * min(abs(l) / dot(tint, kLuma), most);
}
vec3 octaves(vec2 p, float e, vec2 k) {
    float t = min(uFrames, 4.0) * e;
    float listen = clamp(uSound.x, 0.0, 2.0);
    vec3 sum = vec3(0.0);
    // Knob D: each pass every size is drawn a share of the way to its colour (the share grows with
    // the knob's distance from the middle and the stage's amount), so older trails wear the colours.
    vec3 tinted = vec3(0.0);
    float pull = min(1.0, 0.12 * min(abs(uKnobDE.x), 2.0) * t);
    for (int i = 0; i < 6; ++i) {
        float way = uFlavour == 3 ? ((i % 2 == 0) ? 1.5 : -1.5) : float(i) - 2.5;
        vec2 q = turn(p, 0.002 * grow(k.y, 1.0) * way * t * (1.0 + 2.0 * listen));
        q.y -= 0.0015 * uKnobC * max(0.0, float(i) - 2.0) * t;
        vec3 finer = i == 0 ? at(q) : pyramidSoft(q, 2.0 * pow(3.0, float(i - 1)) / 1080.0);
        vec3 coarser = i == 5 ? vec3(0.0) : pyramidSoft(q, 2.0 * pow(3.0, float(i)) / 1080.0);
        float share = float(i) / 5.0;
        float fade = uFlavour == 1 ? share : (uFlavour == 2 ? 1.0 - clamp(soundChannel(5 - i), 0.0, 1.0) : 1.0 - share);
        sum += (1.0 - min(0.5, 0.03 * grow(k.x, 1.0) * fade * t)) * (finer - coarser);
        if (uKnobDE.x != 0.0) {
            vec3 band = (1.0 - min(0.5, 0.03 * grow(k.x, 1.0) * fade * t)) * (finer - coarser);
            tinted += mix(band, octavesTint(band, i), pull);
        }
    }
    // Knob D: never brighter in any channel than the strongest channel the stage gives here today,
    // so the colours cannot build light round the loop.
    if (uKnobDE.x != 0.0) return min(tinted, vec3(max(0.0, max(sum.r, max(sum.g, sum.b)))));
    return sum;
}

// Knead: the loop shows its dough (shaders/trails/knead.glsl), fading from before the last fold
// to after it over the time between folds, so a fold never jumps.
vec3 knead(vec2 p, float e, vec2 k) {
    vec2 uv = toUV(p);
    vec3 dough = mix(texture(uSideOld, uv).rgb, texture(uSide, uv).rgb, smoothstep(0.0, 1.0, uFold));
    return mix(at(p), dough, e);
}

// Overprint: the memory printed like a screen print, in inks over paper rather than light, from
// plates that slowly slip out of register. Ink subtracts: where two plates overlap it gets darker,
// not brighter. The black (key) plate stays in register, as the plate the others are lined up
// to, so dark stays dark; the colour plates each drift on a slow clock of their own, so colours
// part into offset layers along edges. Each pass the ink spreads a little (dot gain), so fine
// lines thicken into blots. Flavours: Four-colour (cyan, magenta, yellow and black); Riso (two
// spot inks, fluorescent pink and blue, over the black); Gocco (three inks, the spread heavy);
// Cyanotype (one Prussian-blue ink). Knob A the slip, B the dot gain, C the paper (up cream,
// down aged and dim). With no slip and no spread Four-colour gives the memory back exactly.
// Knob D halftone (below): a black screen, up as dots, down as lines, sized by how dark the memory is
// against the light round it. Knob E misprint (in the stage): up, streaks where the ink did not take;
// down, blots where it pooled and dragged.
vec3 overprintInk(vec2 q, float k) {  // cyan, magenta, yellow under the black k at q
    vec3 c = clamp(at(q), 0.0, 1.0);
    return (1.0 - k) > 1e-4 ? clamp((1.0 - c - k) / (1.0 - k), 0.0, 1.0) : vec3(0.0);
}
// Knob D halftone (15 Nov 2026): the print takes a black screen, fixed to the picture at 45 degrees,
// cells 4 to 16 pixels across (28 past the end): up as round dots, down as lines. A dot is as big as
// the memory there is dark against the brightest of it a couple of cells round (so a fading trail
// breaks into dots that grow as it fades, and the fresh picture, the brightest, stays whole). The
// screen only adds ink (a dot takes the darkest ink of the flavour; paper is never put back), and the
// dots depend only on how dark a point is against its neighbours, so the loop fades exactly as before,
// with its dots: a print of dots on paper fed back each pass held the fading memory up or drifted to
// black, white or false colours in the cloud tests, however the dots were measured back.
float overprintCellSize() { return (4.0 + 12.0 * abs(uKnobDE.x)) * max(uPixel, uTexel.y); }
float overprintShare(vec2 p) {  // the ink a point needs to be covered: 0 at a dot's middle, 1 at its cell's corner
    vec2 u = turn(p, -0.25 * kHalfTurn) / overprintCellSize();
    vec2 d = u - floor(u) - 0.5;
    if (uKnobDE.x < 0.0) return 2.0 * abs(d.y);  // lines: twice the distance from the line's middle
    float r = min(length(d), 0.70710678);  // dots: the share of the cell a round dot out to r covers
    float a = acos(0.5 / max(r, 0.5));  // 0 inside the circle that fits the cell
    return kHalfTurn * r * r - 4.0 * (r * r * a - 0.5 * sqrt(max(r * r - 0.25, 0.0)));
}
// A memory read along the misprint's streak or drag, kept on the picture (off it reads black).
vec3 overprintBeside(vec2 p, vec2 q) {
    vec2 uv = toUV(q);
    return at(uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 ? p : q);
}

vec3 overprint(vec2 p, float e, vec2 k) {
    float t = e * min(uFrames, 4.0);
    vec3 here = clamp(at(p), 0.0, 1.0);
    float key = 1.0 - max(here.r, max(here.g, here.b));
    float slip = 0.0006 * grow(k.x, 1.2) * t * (uFlavour == 2 ? 0.5 : 1.0);
    float spread = 1.5 * uPixel * grow(k.y, 0.6);
    float gain = min(1.0, 0.12 * grow(k.y, 1.0) * t * (uFlavour == 2 ? 3.0 : 1.0));
    // Each colour plate read where its slip has carried it, its ink spread over four neighbours.
    vec3 ink;
    for (int i = 0; i < 3; ++i) {
        float a = uTime * (0.07 + 0.03 * float(i)) + 2.1 * float(i);
        vec2 q = p - slip * vec2(cos(a), sin(a));
        float own = overprintInk(q, key)[i];
        float most = own;
        for (int n = 0; n < 4; ++n) {
            vec2 d = spread * vec2(n == 0 ? 1.0 : (n == 1 ? -1.0 : 0.0), n == 2 ? 1.0 : (n == 3 ? -1.0 : 0.0));
            most = max(most, overprintInk(q + d, key)[i]);
        }
        ink[i] = mix(own, most, gain);
    }
    vec3 paper = mix(vec3(1.0), vec3(1.0, 0.93, 0.8), clamp(uKnobC, 0.0, 1.0)) * (1.0 - 0.2 * clamp(-uKnobC, 0.0, 2.0));
    vec3 c;
    if (uFlavour == 1) {
        // Riso: the colour's inks fold into two, pink where it lacks green, blue where it lacks red.
        float pink = clamp(ink.y + 0.4 * ink.z, 0.0, 1.0), blue = clamp(ink.x + 0.3 * ink.y, 0.0, 1.0);
        c = paper * pow(vec3(1.0, 0.28, 0.62), vec3(pink)) * pow(vec3(0.15, 0.45, 0.95), vec3(blue));
    } else if (uFlavour == 3) {
        // Cyanotype: one blue ink, as dense as the picture is dark (the key plate is this ink
        // too), so the dark parts go a deep Prussian blue and the light parts stay paper.
        float dense = clamp(1.0 - pow(dot(1.0 - ink, kLuma) * (1.0 - key), 0.7), 0.0, 1.0);
        c = paper * pow(vec3(0.08, 0.3, 0.62), vec3(5.0 * dense));
    } else {
        c = paper * (1.0 - ink);
    }
    if (uFlavour != 3) c *= 1.0 - key;
    if (uKnobDE.x != 0.0) {
        // Knob D halftone (above): how dark the memory is here against the brightest of it two cells
        // round, printed as the screen's dot, in black (Cyanotype: its deepest blue). Turning it up grows
        // the dots (over its first half: a covered point darkens and stays covered, so a part-way ink
        // would only set how fast they come) and widens the screen (all the way).
        float reach = 2.0 * overprintCellSize();
        vec3 round4 = max(max(at(p + vec2(reach, 0.0)), at(p - vec2(reach, 0.0))), max(at(p + vec2(0.0, reach)), at(p - vec2(0.0, reach))));
        float lightHere = max(here.r, max(here.g, here.b));
        float light = max(lightHere, max(round4.r, max(round4.g, round4.b)));
        float dark = light > 1e-4 ? 1.0 - lightHere / light : 0.0;
        float share = overprintShare(p);
        dark *= min(1.0, 2.0 * abs(uKnobDE.x));
        float cover = dark > 0.0 ? smoothstep(share - 0.03, share + 0.03, dark) : 0.0;
        vec3 deepest = uFlavour == 3 ? paper * pow(vec3(0.08, 0.3, 0.62), vec3(5.0)) : vec3(0.0);
        c = mix(c, min(c, deepest), cover);
    }
    if (uKnobDE.y != 0.0) {
        // Knob E misprint. Up: streaks across the sheet where the ink did not take, slowly wandering;
        // there the print takes the light of the memory beside it along the streak, on this paper, a
        // few pixels each pass (never more than the brightest of that and 1, so no light builds round
        // the loop, and the paper still dims it as at rest). Down, the more the bigger:
        // blots where the ink pooled (the print darkens there towards the flavour's darkest ink) and was
        // dragged across the sheet (it takes the dark of the memory just behind it along the drag).
        float take = min(1.0, 0.3 * abs(uKnobDE.y) * t);
        vec2 reach = vec2((2.0 + 2.0 * abs(uKnobDE.y)) * uPixel, 0.0);
        if (uKnobDE.y > 0.0) {
            float streak = smoothstep(0.6, 0.8, softNoise(vec2(2.0 * p.x + 0.05 * uTime, 28.0 * p.y - 0.6 * uTime), 151u));
            vec3 light = min(max(overprintBeside(p, p + reach), overprintBeside(p, p - reach)), vec3(1.0)) * paper;
            c = mix(c, max(c, light), streak * take);
        } else {
            float edge = 0.86 - 0.2 * min(abs(uKnobDE.y), 1.5);  // the blots grow with the knob
            float blot = smoothstep(edge, edge + 0.12, softNoise(5.0 * p + vec2(0.07, -0.05) * uTime, 157u));
            vec3 dark = min(overprintBeside(p, p - 1.5 * reach), overprintBeside(p, p - 3.0 * reach));
            vec3 pooled = uFlavour == 3 ? paper * pow(vec3(0.08, 0.3, 0.62), vec3(5.0)) : vec3(0.0);
            c = mix(c, min(min(c, max(dark, vec3(0.0))), mix(c, pooled, blot)), blot * take);
        }
    }
    return mix(at(p), c, min(1.0, t));
}

// Cavity: the light of the wave the stage keeps bouncing between two mirrors (its own passes,
// shaders/trails/spectral.glsl, at the Fourier part's size; uSide is that light, the mirror's
// shape in alpha). Outside the mirror no light is kept: the memory there fades a little each pass.
vec3 cavity(vec2 p, float e) {
    vec4 light = texture(uSide, toUV(p));
    float inside = clamp(light.a, 0.0, 1.0);
    if (uKnobDE.x != 0.0) {
        // Knob D, mirror tilt (docs/design/stage-rework/cavity.md): the walked light piles up in
        // fringes at the mirror's far rim, so it is held under the brightest of the memory there and
        // 1 (as Chord is): fed back round the loop, the fringes can never build up light.
        vec3 c = at(p);
        vec3 held = min(light.rgb, vec3(max(1.0, max(max(c.r, c.g), c.b))));
        return mix(c * (1.0 - 0.15 * e), held, e * inside);
    }
    return mix(at(p) * (1.0 - 0.15 * e), min(light.rgb, vec3(2.0)), e * inside);
}

// Graft: the grafted picture (uSide, at the Fourier part's size), with the memory's own detail
// finer than that size added back so it stays sharp, eased in a third of the way each 1/60 s so a
// shape that jumps does not make the picture jump.
vec3 graft(vec2 p, float e) {
    vec3 low = pyramidAt(p, sqrt(uAspect) / 256.0);  // the transform's texel, between its height and width
    vec3 grafted = max(texture(uSide, toUV(p)).rgb + (at(p) - low), vec3(0.0));
    return mix(at(p), grafted, e * min(1.0, 0.35 * uFrames));
}

// Sandplate: the shaking of a plate at q (screen heights from the middle) for the figure mn, and
// its slope: x how hard it shakes (0 still .. 1 hardest), yz the slope of the shaking squared,
// scaled so each figure gathers at the same pace. Square plate (Chladni 1787): a screen height
// across, cos(n pi x) cos(m pi y) - cos(m pi x) cos(n pi y), carrying on mirrored past its
// sides. Round plate: m still lines across the middle and n still rings out to half a screen height.
vec3 plateAt(vec2 q, vec2 mn) {
    float m = mn.x, n = mn.y, psi, norm;
    vec2 g;
    if (uFlavour == 1) {
        float r = length(q), a = atan(q.y, q.x);
        float kr = (n + 0.5) * kTurn;
        float sr = r > 1e-4 ? sin(kr * r) / r : kr;
        vec2 out_ = r > 1e-4 ? q / r : vec2(1.0, 0.0), round_ = vec2(-out_.y, out_.x);
        psi = cos(m * a) * sin(kr * r);
        g = cos(m * a) * kr * cos(kr * r) * out_ - m * sin(m * a) * sr * round_;
        norm = kr * kr + 16.0 * m * m;
    } else {
        vec2 x = (q + 0.5) * 0.5 * kTurn;  // pi x, pi y
        psi = cos(n * x.x) * cos(m * x.y) - cos(m * x.x) * cos(n * x.y);
        g = 0.5 * kTurn * vec2(-n * sin(n * x.x) * cos(m * x.y) + m * sin(m * x.x) * cos(n * x.y),
                               -m * cos(n * x.x) * sin(m * x.y) + n * cos(m * x.x) * sin(n * x.y));
        norm = 0.25 * kTurn * kTurn * (m * m + n * n);
    }
    return vec3(0.25 * psi * psi, 2.0 * psi * g / norm);
}
vec3 plate(vec2 q) { return mix(plateAt(q, uPlate.xy), plateAt(q, uPlate.zw), uPlateMix); }

// Sandplate: the memory is sand on a plate that the music shakes. The sand runs down the slope of
// the shaking, away from where the plate moves and onto the lines where it stays still, and it is
// carried as sand is (where the flow gathers it, it piles up brighter; where it leaves, it thins),
// so the picture collects into the plate's symmetrical figure. Where the plate shakes hardest the
// grains bounce about. Flavours: Square plate and Round plate (knob B the figure, one of twelve);
// Listen (the square plate's figure moves up from knob B's by up to six as the sound brightens,
// three before it has heard anything); Bar (one to six figures on from it, one more each bar).
// The figure changes over half a second. Knob A the shake, C the bounce; the strip shakes the plate
// harder, and the grains jump on each hit in its band (uHeard.x, 0..1).
vec3 sandplate(vec2 p, float e, vec2 k) {
    float t = e * min(uFrames, 4.0);
    float shake = 0.15 + clamp(uSound.x, 0.0, 2.0);
    float rate = min(0.08, 0.03 * grow(k.x, 1.2) * shake * t);
    vec3 here = plate(p);
    // How much the flow gathers here: the spread of the flow -rate * slope, worked out across a
    // few pixels (the sand piles up where it closes in and thins where it opens out).
    const float h = 0.003;
    float spread = -rate * ((plate(p + vec2(h, 0.0)).y - plate(p - vec2(h, 0.0)).y) +
                            (plate(p + vec2(0.0, h)).z - plate(p - vec2(0.0, h)).z)) / (2.0 * h);
    float piled = clamp(1.0 - spread, 0.8, 1.25);
    float hit = 0.15 + 1.5 * clamp(uSound.x, 0.0, 2.0) + uHeard.x;  // each hit in its band makes the grains jump
    vec2 bounce = 0.02 * grow(uKnobC, 1.5) * hit * here.x * min(1.0, e * uFrames) * swirl(p * 60.0, uTime * 1.5, 41u);
    bounce *= min(1.0, 0.03 / max(length(bounce), 1e-6));  // a grain jumps a thirtieth of the screen at most
    // Sand piles up to full brightness and no further (where it was brighter already, it stays),
    // so the still lines fill up instead of burning out.
    vec3 c = at(p + rate * here.yz + bounce);
    return min(c * piled, max(c, vec3(1.0)));
}

// Dipole: the memory pours out of one point and drains into another along the curved lines
// between them, the field lines of a magnet. A Moebius map (it keeps circles circles) with the
// two points fixed: in w = (z - a) / (z - b) each pass is w -> k w, and the pass reads the memory
// where that came from. Flavours: Spring (k = e^pour: straight out of a and into b along the
// field's arcs; twist adds a spiral); Double whirl (it spirals out of one and into the other);
// Orbit (it circles round both points without falling in, on the circles about them); Petal
// (both points in one, so the flow loops out and back in like petals, w = 1 / (z - a) sliding
// along, twist turning the petals). Knob A the pour, B the twist, C how far apart the two points
// are (half a screen height plain). Knob D axis (15 Nov 2026, docs/design/stage-rework/dipole.md):
// turns the line between the two points about the screen's middle, a quarter turn at either end
// (up the pour runs upwards, down downwards); the whole field turns with it, so a mover on it
// swings the flow round. At rest neither helper below turns anything.
vec2 dipoleTimes(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }
vec2 dipoleOver(vec2 a, vec2 b) { return vec2(a.x * b.x + a.y * b.y, a.y * b.x - a.x * b.y) / max(dot(b, b), 1e-12); }
// Knob D: the axis as a unit turn, and the memory read in the screen's own frame.
vec2 dipoleAxis() { float turn = 0.25 * kTurn * uKnobDE.x; return vec2(cos(turn), sin(turn)); }
vec3 dipoleAt(vec2 q) {
    if (uKnobDE.x != 0.0) q = dipoleTimes(q, dipoleAxis());
    return at(q);
}
vec3 dipole(vec2 p, float e, vec2 k) {
    if (uKnobDE.x != 0.0) p = dipoleTimes(p, dipoleAxis() * vec2(1.0, -1.0));  // into the turned frame
    float t = e * min(uFrames, 4.0);
    float pour = 0.02 * grow(k.x, 1.0) * t;
    float s = 0.25 * grow(uKnobC, 0.7);
    vec2 a = vec2(-s, 0.0), b = vec2(s, 0.0);
    if (uFlavour == 3) {
        // Petal: w = 1 / (z - a) slides by `slide` each pass (screen heights^-1), turned by twist.
        float turnBy = 0.4 * k.y;
        vec2 slide = pour * 0.5 / s * vec2(cos(turnBy), sin(turnBy));
        vec2 w = dipoleOver(vec2(1.0, 0.0), p - a);
        vec2 from = a + dipoleOver(vec2(1.0, 0.0), w - slide);
        return dipoleAt(length(p - a) < 1e-5 ? p : from);
    }
    vec2 rate;  // log k: x how much it pours, y how much it turns about the points
    if (uFlavour == 1) rate = vec2(pour, 3.0 * pour + 0.01 * k.y * t);
    else if (uFlavour == 2) rate = vec2(0.1 * pour * k.y, 2.0 * pour);
    else rate = vec2(pour, 0.01 * k.y * t);
    if (length(p - b) < 1e-5) return dipoleAt(p);
    vec2 w = dipoleOver(p - a, p - b);
    vec2 back = exp(-rate.x) * vec2(cos(rate.y), -sin(rate.y));
    vec2 w0 = dipoleTimes(w, back);
    vec2 from = dipoleOver(a - dipoleTimes(b, w0), vec2(1.0, 0.0) - w0);
    return dipoleAt(from);
}

// How much of the stage shows here (Where): 1 everywhere, else by the memory's brightness, its
// edges, or a shape's picture, with a boundary from sharp to soft.
float whereWeight(vec2 p) {
    if (uWhere < 0) return 0.0;
    float s = 0.05 + 0.45 * clamp(uWhereSoft, 0.0, 1.0);
    if (uWhere == 1 || uWhere == 2) {
        // Bright means above mid-grey, or a tenth above what is around it (8 reads a tenth of the
        // screen height away), whichever is lower, so a dim loop still has bright parts.
        float around = 0.0;
        for (int i = 0; i < 8; ++i) {
            float a = float(i) * kTurn / 8.0;
            around += lum(at(p + 0.1 * vec2(cos(a), sin(a))));
        }
        float t = clamp(around / 8.0 + 0.1, 0.1, 0.5);
        float b = smoothstep(t - s * 2.0 * t, t + s * 2.0 * t, lum(at(p)));
        return uWhere == 1 ? b : 1.0 - b;
    }
    if (uWhere == 3) {
        float reach = 1.5 * uPixel;
        vec2 slope = vec2(lum(at(p + vec2(reach, 0.0))) - lum(at(p - vec2(reach, 0.0))),
                          lum(at(p + vec2(0.0, reach))) - lum(at(p - vec2(0.0, reach))));
        return smoothstep(0.02, 0.02 + 0.4 * s, length(slope));
    }
    vec4 shape = texture(uWhereTex, vUV);
    return smoothstep(0.5 - s, 0.5 + s, shape.r * shape.b);
}

// Caustic: the light on a pool floor under the trails, drawn forwards as a mesh of light cells
// (shaders/trails/caustic.vert; uSide: the light that landed, a how squeezed, 1 even). The floor
// is the memory softened over four wave sizes (as the surface is), so each pass's light takes the
// floor's colour and nets breed nets without the light piling up pass after pass. Pool lays the
// light on the floor over the picture; Glass sends the new picture's light through the trails'
// surface instead; Sun is only the light, gold; Moon darkens where the light would gather,
// silver, so the nets are dark. Each eases in a share each 1/60 s (knobs: A depth, B wave size,
// C focus limit, all in caustic.vert's uniforms but the wave size, which the floor needs too).
vec3 caustic(vec2 p, float e, vec2 k) {
    vec4 light = texture(uSide, toUV(p));
    vec3 now = at(p);
    vec3 floor_ = pyramidSoft(p, 0.04 * grow(k.y, 1.0));
    float r = min(1.0, 0.25 * e * uFrames);
    if (uFlavour == 1) return mix(now, max(now, light.rgb), r);
    if (uFlavour == 2) return mix(now, vec3(1.25, 0.975, 0.5) * lum(floor_) * light.a, r);
    if (uFlavour == 3) return mix(now, vec3(0.85, 0.9, 1.0) * now * clamp(2.0 - light.a, 0.25, 1.0), r);
    return mix(now, floor_ * light.a, r);
}

// Latch: the kept state (uSide, moved on each pass by shaders/trails/latch.glsl) laid over the
// memory: stains that hold until the picture pushes them past the gap.
vec3 latch(vec2 p, float e) { return mix(at(p), texture(uSide, toUV(p)).rgb, e); }

// Raster: the picture read as one long thread, like a page, and fed back a little further along
// it, so each pass mixes in what lies `d` cells back along the thread: a comb filter in one
// dimension (1 + g z^-d). A cell is a 216th of the screen height. Rows reads line after line
// (an offset of a few lines and a few cells leans the echoes into ladders and combs); Columns
// reads down the columns; Spiral reads round a spiral out from the middle; Hilbert along a
// Hilbert curve (a zigzag that fills the screen keeping neighbours together; 512 cells across),
// so the echoes come out as blocky, fractal smears. Knob A the offset (four cells to four lines
// and four cells on), B the taps (one, two or three echoes, each 0.6 of the last), C the sway
// (the offset breathes slowly, up to 30% either way). Knob D cell size (16 Nov 2026,
// docs/design/stage-rework/raster.md): the cell, and so every step of the thread, grows or
// shrinks, a quarter (about a pixel) at the panel's bottom end, four times at its top end (a
// mover may take it up to sixteen times, never below a quarter); the offsets stay counted in
// cells, so the echoes, the spiral's rings and Hilbert's blocks all scale with it.
const float kRasterCell = 1.0 / 216.0;
float rasterSize() { return exp2(2.0 * clamp(uKnobDE.x, -1.0, 2.0)); }
vec2 rasterBack(vec2 q, float d) {
    float cell = kRasterCell;
    if (uKnobDE.x != 0.0) cell *= rasterSize();
    if (uFlavour == 2) {
        // Spiral: rings a = six cells apart, r = a (k + angle / 2 pi); the arc so far is about
        // a Theta^2 / 4 pi.
        float a = 6.0 * cell;
        float r = length(q), phi = atan(q.y, q.x) + kHalfTurn;
        float k = floor(r / a - phi / kTurn + 0.5);
        float theta = max(0.0, kTurn * k + phi);
        float arc = a * theta * theta / (2.0 * kTurn) - d * cell;
        float back = sqrt(max(0.0, arc) * 2.0 * kTurn / a);
        float r2 = max(0.0, r + a * (back - theta) / kTurn);
        return r2 * vec2(cos(back - kHalfTurn), sin(back - kHalfTurn));
    }
    if (uFlavour == 3) {
        // Hilbert: a 512-cell square as wide as the screen; the cell's place along the curve,
        // d cells back (between two cells, by the fine part), and where that cell is.
        int n = 512;
        float side = uAspect / float(n);
        if (uKnobDE.x != 0.0) {
            // Knob D: the same curve (the 512 square is the 2048 one's first corner); side above
            // is still the 512 cell, scaled here.
            n = 2048;
            side *= rasterSize();
        }
        ivec2 c = clamp(ivec2(floor((q + 0.5 * uAspect) / side)), ivec2(0), ivec2(n - 1));
        int place = 0;
        ivec2 v = c;
        for (int s = n / 2; s > 0; s /= 2) {
            int rx = (v.x & s) > 0 ? 1 : 0, ry = (v.y & s) > 0 ? 1 : 0;
            place += s * s * ((3 * rx) ^ ry);
            if (ry == 0) {
                if (rx == 1) v = ivec2(s - 1) - v;
                v = v.yx;
            }
        }
        float back = float(place) - d;
        int b = int(floor(back));
        b = ((b % (n * n)) + n * n) % (n * n);
        int t = b;
        ivec2 w = ivec2(0);
        for (int s = 1; s < n; s *= 2) {
            int rx = 1 & (t / 2), ry = 1 & (t ^ rx);
            if (ry == 0) {
                if (rx == 1) w = ivec2(s - 1) - w;
                w = w.yx;
            }
            w += s * ivec2(rx, ry);
            t /= 4;
        }
        vec2 inCell = fract((q + 0.5 * uAspect) / side);
        return (vec2(w) + inCell) * side - 0.5 * uAspect;
    }
    bool rows = uFlavour == 0;
    vec2 g = rows ? vec2((q.x + 0.5 * uAspect) / cell, (0.5 - q.y) / cell) : vec2((0.5 - q.y) / cell, (q.x + 0.5 * uAspect) / cell);
    float across = rows ? uAspect / cell : 1.0 / cell;  // cells in a line
    float line = floor(g.y), within = g.y - line;
    float back = line * across + g.x - d;
    float line2 = floor(back / across);
    vec2 g2 = vec2(back - line2 * across, line2 + within);
    return rows ? vec2(g2.x * cell - 0.5 * uAspect, 0.5 - g2.y * cell) : vec2(g2.y * cell - 0.5 * uAspect, 0.5 - g2.x * cell);
}
vec3 raster(vec2 p, float e, vec2 k) {
    float across = uFlavour == 1 ? 1.0 / kRasterCell : uAspect / kRasterCell;
    if (uKnobDE.x != 0.0) across /= rasterSize();
    float t = clamp((k.x + 2.0) / 4.0, 0.0, 1.0);
    float sway = 0.3 * clamp((uKnobC + 2.0) / 4.0, 0.0, 1.0) * sin(kTurn * 0.15 * uTime);
    float d = (4.0 + t * 4.0 * across) * (1.0 + sway);
    int taps = int(clamp(floor((k.y + 2.0) / 4.0 * 2.999) + 1.0, 1.0, 3.0));
    vec2 half_ = vec2(0.5 * uAspect, 0.5);
    vec3 sum = at(p);
    float weight = 1.0, g = 1.0;
    for (int i = 1; i <= 3; ++i) {
        if (i > taps) break;
        g *= 0.6;
        sum += g * at(clamp(rasterBack(p, d * float(i)), -half_, half_));
        weight += g;
    }
    return mix(at(p), sum / weight, min(1.0, 0.5 * e * uFrames));
}

// Avalanche: the pile of light (uSide, at grain size, toppled by shaders/trails/avalanche.glsl)
// laid over the memory a quarter of the way each 1/60 s at full amount, so the grains' quick
// topples reach the picture as slides, not flicker.
vec3 avalanche(vec2 p, float e) { return mix(at(p), texture(uSide, toUV(p)).rgb, min(1.0, 0.25 * e * uFrames)); }

// Quanta: the light of the wave (uSide: its real and imaginary parts and its light, stepped on by
// shaders/trails/quanta.glsl; the light read smoothly between cells, where reading the parts
// and squaring them would cancel fine fringes into the dark), in the memory's colour
// there (white where the memory is dark) turned towards the wave's phase as a hue by knob C
// (none at its bottom, a quarter plain, all of it at its top); laid over the memory a third of
// the way each 1/60 s at full amount.
vec3 quanta(vec2 p, float e) {
    vec3 w = texture(uSide, toUV(p)).rgb;
    vec3 now = at(p);
    vec3 shade = (now + 0.02) / (lum(now) + 0.02);
    vec3 hue = 0.5 + 0.5 * cos(atan(w.g, w.r) + vec3(0.0, 2.0944, 4.18879));
    float h = clamp((uKnobC + 1.0) * 0.5, 0.0, 1.0);
    vec3 light = mix(shade, hue / max(lum(hue), 0.05), h * h) * min(max(w.b, 0.0), 4.0);
    return mix(now, light, min(1.0, 0.33 * e * uFrames));
}

// Harp: the trails printed on strings (harp.h rings them on the CPU), uSound.z of them across
// the picture (Piano: up and down it), each band moved across its string by how far the string
// moved since the last frame, so the trails ride the strings and come home as they settle. A
// string's shape is its four harmonics (sin of h pi along it); Sitar's strings buzz on a bridge
// an eighth of a string height out, flattened there with a fine rattle. Full amount moves a
// string 5% of the screen height at a string height. Knob D string tilt (16 Nov 2026,
// docs/design/stage-rework/harp.md): the strings slant about the screen's middle, an eighth of a
// turn at either end of the knob (halfway between Harp's strings and Piano's), a quarter turn at a
// mover's far reach; all the strings still fit across the screen, and each band moves square to
// its slanted string. At rest it is the old path.
float harpShape(int j, int row, float s) {
    vec4 c = texelFetch(uStrings, ivec2(j, row), 0);
    float y = dot(c, sin(vec4(1.0, 2.0, 3.0, 4.0) * kHalfTurn * s));
    if (uFlavour == 2) {
        float over = max(0.0, y - 0.12);
        y -= 0.85 * over - 0.4 * over * sin(kTurn * 24.0 * s);
    }
    return y;
}
vec3 harp(vec2 p, float e) {
    float n = max(1.0, uSound.z);
    bool cols = uFlavour == 1;
    if (uKnobDE.x != 0.0) {
        float t = 0.125 * kTurn * uKnobDE.x;
        vec2 u = vec2(cos(t), sin(t)), w = vec2(-u.y, u.x);  // Harp's string and its square, turned
        vec2 a = cols ? w : u, c = cols ? u : w;            // along the string, across the strings
        float lenA = uAspect * abs(a.x) + abs(a.y), lenC = uAspect * abs(c.x) + abs(c.y);  // the screen's reach each way
        int tj = int(clamp(floor((dot(p, c) / lenC + 0.5) * n), 0.0, n - 1.0));
        float ts = dot(p, a) / lenA + 0.5;
        float td = 0.05 * e * (harpShape(tj, 0, ts) - harpShape(tj, 1, ts));
        return at(p - td * c);
    }
    float across = cols ? (p.x + 0.5 * uAspect) / uAspect : p.y + 0.5;
    float along = cols ? p.y + 0.5 : (p.x + 0.5 * uAspect) / uAspect;
    int j = int(clamp(floor(across * n), 0.0, n - 1.0));
    float d = 0.05 * e * (harpShape(j, 0, along) - harpShape(j, 1, along));
    return at(p - (cols ? vec2(d, 0.0) : vec2(0.0, d)));
}

// Scratch (26 Oct 2026, docs/design/feedback-modes.md): the music plays the trails like a record.
// Delay's ring of the past is the record, and the read head sits where the platter's turning has
// left it (engine_trails.cpp, sound_stages.cpp ScratchPlatter): the music turns it, so loud parts
// run the trails forward, quiet ones let them slide back into the past, and each kick knocks the
// platter back a moment. The two ring pictures either side of the read head arrive as uTap0 and
// uTap1 with their shares in uTapOn.xy; the past takes the memory's place by most of the way,
// blended with the live loop so a fast read never jumps the whole picture. The past is turned back
// about the loop's centre by how far back the read head sits (uHeard.y, seconds; 0.9 radians, about
// 50 degrees, a second), so the trails turn with the record as it is scratched. Tape stop dims
// what it plays as the tape slows (uHeard.x: the platter's speed, 1 real time), as a deck losing power does.
// Knob D record turn (16 Nov 2026, docs/design/stage-rework/scratch.md) scales that turn: none at the
// bottom (the past plays straight, only time is scratched), double at the top; at rest the old line.
vec3 scratch(vec2 p, float e) {
    vec3 c = at(p);
    if (uTapOn.z <= 0.0) return c;
    float back = -0.9 * uHeard.y;
    if (uKnobDE.x != 0.0) back *= 1.0 + 0.5 * uKnobDE.x;
    vec2 q = toUV(turn(p, back));
    vec3 past = uTapOn.x * fetch(uTap0, q).rgb + uTapOn.y * fetch(uTap1, q).rgb;
    vec2 edge = min(q, 1.0 - q);  // past the turned picture's edge the live loop shows, faded in over 2%
    past = mix(c, past, smoothstep(0.0, 0.02, min(edge.x, edge.y)));
    if (uFlavour == 2) past *= mix(0.55, 1.0, clamp(uHeard.x, 0.0, 1.0));
    return mix(c, past, clamp(0.7 * e * min(1.0, uFrames), 0.0, 0.85));
}

// Room (26 Oct 2026): the trails take on the space of the music. engine_trails.cpp works out how
// long the music rings (sound_decay.cpp) and passes the memory's dimming for this pass (uHeard.x,
// down 60 dB over the trail time it chose), the mist (uHeard.y: the music's wet share times knob
// B) and the echo's share (uHeard.z). Flavours: Room (dimming and mist), Length only, Mist only,
// Echo (dimming, and the ring of the past fed back at the echo's delay: uTap0 and uTap1).
// Room's knob D, reflections (16 Nov 2026, docs/design/stage-rework/room.md): the trails spread out
// from the middle as they ring (up) or draw in towards it (down), a little each pass in step with
// the dimming, so over the time the music rings they grow (or shrink) by about the same share
// whatever that time is (the cap, a tenth each 60th of a second, only slows the shortest trails);
// with the stage not listening (its depth or the Sound master at 0, so dimming 1) they stay put.
// Up, they also soften as they spread, like a hall. It only moves where the memory is read and
// averages it, so it adds no light.
// Returns where to read the memory from; `soft` how much to soften it there (0..1).
vec2 roomReflect(vec2 p, float e, out float soft) {
    float step = 0.15 * clamp(uKnobDE.x, -2.0, 2.0) * min(1.0 - uHeard.x, 0.1 * max(uFrames, 1.0)) * e;
    soft = clamp(4.0 * step, 0.0, 1.0);
    return p * exp(-step);
}

// Room with knob D off its middle: the stage as below, read from where the reflections have
// carried the trails (their softening rides the mist's own blur, so it costs no more reads where
// the mist is on). In Echo the past also comes back larger (up) or smaller (down) than it was, by
// a fifth each return at +100%; past the picture's edge it reads black, which max() ignores.
vec3 roomMore(vec2 p, float e) {
    float soft;
    vec2 q = roomReflect(p, e, soft);
    vec3 c = at(q);
    float mist = (uFlavour == 0 || uFlavour == 2) ? clamp(uHeard.y * e, 0.0, 1.0) : 0.0;
    if (mist > 0.0 || soft > 0.0) c = mix(c, soft5(q, 8.0 * uPixel), 1.0 - (1.0 - mist) * (1.0 - soft));
    if (uFlavour == 3 && uTapOn.z > 0.0) {
        vec2 r = toUV(p * exp(-0.18 * clamp(uKnobDE.x, -2.0, 2.0)));
        vec3 past = uTapOn.x * fetch(uTap0, r).rgb + uTapOn.y * fetch(uTap1, r).rgb;
        c = mix(c, max(c, past), clamp(uHeard.z * e * min(1.0, uFrames), 0.0, 1.0));
    }
    if (uFlavour != 2) c *= mix(1.0, uHeard.x, e);
    return c;
}

vec3 room(vec2 p, float e) {
    if (uKnobDE.x != 0.0) return roomMore(p, e);
    vec3 c = at(p);
    if (uFlavour == 0 || uFlavour == 2) c = mix(c, soft5(p, 8.0 * uPixel), clamp(uHeard.y * e, 0.0, 1.0));
    if (uFlavour == 3 && uTapOn.z > 0.0) {
        vec3 past = uTapOn.x * fetch(uTap0, toUV(p)).rgb + uTapOn.y * fetch(uTap1, toUV(p)).rgb;
        c = mix(c, max(c, past), clamp(uHeard.z * e * min(1.0, uFrames), 0.0, 1.0));
    }
    if (uFlavour != 2) c *= mix(1.0, uHeard.x, e);
    return c;
}

// Fuse (26 Oct 2026): each hit sets a spark off from the live shapes that runs out along the
// trails' bright lines. uSide is how long a spark takes to reach each place (shaders/trails/
// fuse.glsl: quick through bright trails, slow through dark gaps); each spark in uSparks lights
// the band where that time is close to its age times the speed (uHeard.x), as wide as the spark's
// length (uHeard.y). A spark comes up over its first 0.12 s, fades as it ages and as it travels,
// and only lights where the trails are: the dark parts it crosses stay dark. A spark raises the
// trails it passes towards its own light, never adds to them, so its light cannot build up through
// the loop (added light spread from the trails' glow over the whole background, a spark at a
// time). Its light is held under 0.7 a pixel, so a hit never flashes the screen.
// Fuse's knob D, spark colour (16 Nov 2026, docs/design/stage-rework/fuse.md), reached only while
// D is off its middle: the sparks' summed light keeps its strongest channel (so the 0.7 cap and the
// band's shape are as before) and only its colour moves. Up, towards white at that strength, the
// hot middle of a band first (half way up, a full-strength spark is already white and its faint
// edges half way); down, towards the trails' own colour where it passes, so a spark runs through
// them as a brighter glow of themselves. Past either end (a mover's overshoot) it stays at the end.
vec3 fuseSparkColour(vec3 light, vec3 c) {
    float m = max(max(light.r, light.g), light.b);
    float w = min(abs(uKnobDE.x), 1.0);
    vec3 to;
    if (uKnobDE.x > 0.0) {
        to = vec3(m);
        w = min(1.0, w * (1.0 + min(m, 0.7) / 0.7));
    } else {
        to = c / max(max(max(c.r, c.g), c.b), 1e-3) * m;
    }
    return mix(light, to, w);
}

vec3 fuse(vec2 p, float e) {
    vec3 c = at(p);
    float t = sideAt(p).r;
    vec3 light = vec3(0.0);
    for (int i = 0; i < 8; ++i) {
        float age = uSparks[i].x;
        if (age < 0.0) continue;
        float d = (t - uHeard.x * age) / max(uHeard.y, 1e-3);
        light += 1.5 * uSparks[i].yzw * exp(-d * d) * smoothstep(0.0, 0.12, age) * exp(-age / 1.2) * exp(-t / 1.5);
    }
    if (uKnobDE.x != 0.0) light = fuseSparkColour(light, c);
    float lit = smoothstep(0.1, 0.4, lum(c));
    return max(c, min(light, vec3(0.7)) * lit * e);
}

// Pressure (26 Oct 2026): the loop follows the song's shape (song_shape.cpp). engine_trails.cpp
// passes the charge as the stage shows it (uHeard.x, 0..1, times how hard it listens), the burst's
// age (uHeard.y, seconds; under 0 none) and power (uHeard.z), and how fast a build squeezes
// (uHeard.w: 1 at knob C's middle; a longer build squeezes more gently, so the whole build-up
// squeezes about as far whatever its length). As the charge fills, the trails are drawn in towards
// the middle a little each pass (Inflate: pushed out) and their colour deepens; on the drop a ring
// sweeps out from the middle to the corners in 0.7 s (Implode: in from the corners), pushing the
// trails ahead of it, and the trails it has passed fade for a second, so the old picture is blown
// off the screen. Nothing here adds light: the squeeze and the ring only move what is there, the
// colour keeps its brightness and the fade only darkens, so a drop never flashes.
// Pressure's burst: where the place at distance r from the middle reads from, the ring of width
// 0.06 at `front` pushing by `push` (outwards when positive), eased off near the middle so the
// middle never tears.
float pressureFrom(float r, float front, float push) {
    float d = (r - front) / 0.06;
    return max(0.0, r - push * exp(-d * d) * r / (r + 0.03));
}

vec3 pressure(vec2 p, float e, vec2 k) {
    float squeeze = 0.006 * grow(k.x, 1.2) * uHeard.x * uHeard.w * e * uFrames;
    if (uFlavour == 1) squeeze = -squeeze;
    vec2 q = p * (1.0 + squeeze);  // read from further out: the trails close in
    if (uKnobDE.x != 0.0) {
        // Knob D swirl (16 Nov 2026, docs/design/stage-rework/pressure.md): the squeeze twists as it
        // builds, up clockwise, down the other way, in either flavour. Each pass turns the trails by
        // 4 times the squeeze's size times D (radians), most at the middle and easing off outwards
        // (a quarter at 0.6 screen heights out), so the trails wind into a spiral as the charge
        // fills; at most 0.08 radians a pass at the middle. It only moves the light that is there.
        float r = length(p);
        float swirl = clamp(4.0 * uKnobDE.x * abs(squeeze), -0.08 * uFrames, 0.08 * uFrames);
        q = turn(q, swirl / (1.0 + r * r / 0.12));
    }
    float fade = 0.0, thin = 1.0;
    if (uHeard.y >= 0.0) {
        float corner = length(vec2(uAspect, 1.0)) * 0.5;
        float r = length(p), age = uHeard.y / 0.7;
        bool inward = uFlavour == 2;
        float front = corner * (inward ? 1.0 - age : age);
        float push = (inward ? -0.04 : 0.04) * uHeard.z * grow(k.y, 1.0) * e;
        // Each place reads from pressureFrom(r), nearer the middle (Implode: further out); what the
        // ring spreads over a wider ring thins to match (the push's area change, never above 1),
        // so the burst moves the light it finds and never makes more of it.
        float h = 0.002, from = pressureFrom(r, front, push);
        float spread = (pressureFrom(r + h, front, push) - pressureFrom(max(r - h, 0.0), front, push)) / (r + h - max(r - h, 0.0));
        thin = clamp(from / max(r, 1e-4) * spread, 0.0, 1.0);
        q *= from / max(r, 1e-4);
        float passed = inward ? smoothstep(0.03, -0.03, front - r) : smoothstep(0.03, -0.03, r - front);
        fade = 0.012 * uHeard.z * grow(k.y, 0.5) * passed * (1.0 - smoothstep(0.7, 1.4, uHeard.y)) * e * min(1.0, uFrames);
    }
    vec3 c = at(q) * thin;
    float l = lum(c);
    c = clamp(mix(vec3(l), c, 1.0 + 0.03 * uHeard.x * e * min(1.0, uFrames)), vec3(0.0), vec3(max(max(c.r, c.g), c.b)));
    return c * (1.0 - fade);
}

// Chord (26 Oct 2026): the combed picture (uSide, at the Fourier part's size; spectral.glsl step 5)
// with the memory's own detail finer than that size added back, as Graft does, eased in over a
// few frames. The comb lifts some patterns and lowers others: it is held under the brightest of
// the memory there and 1, so feeding back through the loop it can never build up light.
vec3 chord(vec2 p, float e) {
    vec3 c = at(p);
    vec3 low = pyramidAt(p, sqrt(uAspect) / 256.0);
    vec3 combed = clamp(texture(uSide, toUV(p)).rgb + (c - low), vec3(0.0), vec3(max(1.0, max(max(c.r, c.g), c.b))));
    return mix(c, combed, e * min(1.0, 0.5 * uFrames));
}

// Measure (26 Oct 2026): every step of the bar keeps its own trails (uSide: one cell a step, at a
// third of the picture's size; engine_trails.cpp measureSide) and the step now brings its cell back
// over the memory by uHeard.x (its recall, coming up and easing off across the step), while the
// step just left (uSparks[0].x, Fuse's sparks are not in use) hands over by uSparks[0].y. uHeard.y
// is the step's cell, z and w the cells across and down. Each cell is read inside its own edges, so
// a neighbour never bleeds in.
vec3 measureCell(vec2 p, float cell, vec2 grid) {
    vec2 corner = vec2(mod(cell, grid.x), floor(cell / grid.x));
    vec2 lo = corner / grid + 0.5 * uSideTexel, hi = (corner + 1.0) / grid - 0.5 * uSideTexel;
    return texture(uSide, clamp((corner + toUV(p)) / grid, lo, hi)).rgb;
}

vec3 measure(vec2 p, float e) {
    vec3 c = at(p);
    vec2 grid = max(uHeard.zw, vec2(1.0));
    float now = clamp(uHeard.x * e, 0.0, 1.0);
    float was = uSparks[0].x >= 0.0 ? clamp(uSparks[0].y * e, 0.0, 1.0 - now) : 0.0;
    vec3 r = mix(c, measureCell(p, uHeard.y, grid), now);
    if (was > 0.0) r += was * (measureCell(p, uSparks[0].x, grid) - c);
    return r;
}

// Linotype (26 Oct 2026): the trails re-set in type. Each slot of the drifting grid shows the
// letter its page holds (linotype.glsl picks it by brightness, or spells the word), drawn in the
// trails' colour there (the pyramid at the slot's size), lit so the slot holds as much light as
// it did: the glyph's ink over the letter's mean ink, held under the brightest of the memory there
// and 1. Knob B weighs the ink (up: bolder strokes). Fed back, the letters are re-set into letters.
vec3 linotypeSpaced(vec2 p, float e, vec2 k);
vec3 linotype(vec2 p, float e, vec2 k) {
    if (uKnobDE.x != 0.0) return linotypeSpaced(p, e, k);  // knob D, spacing (16 Nov 2026)
    vec3 c = at(p);
    vec2 grid = max(uLino.xy, vec2(1.0));
    vec2 uv = toUV(p);
    float sy = uv.y * grid.y + uLino.w;
    float row = floor(sy);
    float slotY = mod(row, grid.y);
    float slide = 0.0;
    if (uFlavour == 3) {
        float m = mod(slotY, 4.0);
        slide = uLinoTick * (m < 1.0 ? 1.0 : (m < 2.0 ? -2.0 : (m < 3.0 ? 2.0 : -1.0)));
    }
    float sx = uv.x * grid.x + uLino.z + slide;
    float col = floor(sx);
    vec2 slot = vec2(mod(col, grid.x), slotY);
    vec4 page = texelFetch(uSide, ivec2(min(slot, grid - 1.0)), 0);
    if (page.a < 0.5) return c;
    int rank = clamp(int(page.r + 0.5), 0, 94);
    // The glyph: the letter's cell in the letters picture, at the detail the slot's size can show.
    float lod = clamp(log2(48.0 * grid.y * uTexel.y), 0.0, 4.0);
    vec2 margin = 0.5 * exp2(lod) / vec2(32.0, 48.0);
    vec2 local = clamp(vec2(fract(sx), 1.0 - fract(sy)), margin, 1.0 - margin);
    vec2 at16 = (vec2(float(rank % 16), float(rank / 16)) + local) / vec2(16.0, 6.0);
    float ink = pow(textureLod(uLetters, at16, lod).r, exp2(-k.y));
    vec2 centre = (vec2(col, row) + 0.5 - vec2(uLino.z + slide, uLino.w)) / grid;
    vec3 colour = pyramidAt(toPlane(clamp(centre, vec2(0.0), vec2(1.0))), 1.0 / grid.y);
    vec3 letter = min(colour * ink / max(uInk[rank], 0.04), vec3(max(1.0, max(max(c.r, c.g), c.b))));
    return mix(c, letter, e * min(1.0, 0.35 * uFrames));
}

// Linotype's knob D, spacing (16 Nov 2026, docs/design/stage-rework/linotype.md): each letter set
// at g times its slot, about the slot's middle, g = 2^(-0.75 D): 0.59 at the knob's top and 1.68 at
// its bottom; a mover may take it on to 0.35 but never past 1.68 (further crowding flickered more in
// the cloud stand-in). Up, the letters shrink and the gaps between them widen; down, they grow past
// their slots and crowd and overlap their neighbours (each point looks at the four slots nearest it,
// enough for a letter reaching a third of a slot past its own; overlapping ink adds). Each letter is
// lit by 1 / g^2 and coloured by the memory over its slot (over its own reach when it is bigger), so
// it spreads the light it stands for over its own size and the loop neither builds nor drains at the
// crowded end; held, by scaling, under the brightest of the memory there and 1 (so the small letters
// of the wide end keep their colour, and lose light where they would pass it). The page pass is
// unchanged: the same letters, only set at another size. It reads no time.
vec3 linotypeSpaced(vec2 p, float e, vec2 k) {
    vec3 c = at(p);
    if (texelFetch(uSide, ivec2(0), 0).a < 0.5) return c;  // no page set yet (the page is set all at once)
    vec2 grid = max(uLino.xy, vec2(1.0));
    vec2 uv = toUV(p);
    float g = clamp(exp2(-0.75 * uKnobDE.x), 0.35, 1.68);
    float lit = 1.0 / (g * g);
    float lod = clamp(log2(48.0 * grid.y * uTexel.y / g), 0.0, 4.0);
    vec2 margin = 0.5 * exp2(lod) / vec2(32.0, 48.0);
    float sy = uv.y * grid.y + uLino.w;
    float rowBase = floor(sy - 0.5);
    vec3 best = vec3(0.0);
    for (int j = 0; j < 2; ++j) {
        float row = rowBase + float(j);
        float slotY = mod(row, grid.y);
        float slide = 0.0;
        if (uFlavour == 3) {
            float m = mod(slotY, 4.0);
            slide = uLinoTick * (m < 1.0 ? 1.0 : (m < 2.0 ? -2.0 : (m < 3.0 ? 2.0 : -1.0)));
        }
        float sx = uv.x * grid.x + uLino.z + slide;
        float colBase = floor(sx - 0.5);
        for (int i = 0; i < 2; ++i) {
            float col = colBase + float(i);
            // Where this point falls on the slot's letter: 0..1 inside it, the slot's middle at 0.5.
            vec2 local = 0.5 + (vec2(sx - col, 1.0 - (sy - row)) - 0.5) / g;
            if (any(lessThan(local, vec2(0.0))) || any(greaterThan(local, vec2(1.0)))) continue;
            vec2 slot = vec2(mod(col, grid.x), slotY);
            vec4 page = texelFetch(uSide, ivec2(min(slot, grid - 1.0)), 0);
            int rank = clamp(int(page.r + 0.5), 0, 94);
            vec2 at16 = (vec2(float(rank % 16), float(rank / 16)) + clamp(local, margin, 1.0 - margin)) / vec2(16.0, 6.0);
            float ink = pow(textureLod(uLetters, at16, lod).r, exp2(-k.y));
            vec2 centre = (vec2(col, row) + 0.5 - vec2(uLino.z + slide, uLino.w)) / grid;
            vec3 colour = pyramidAt(toPlane(clamp(centre, vec2(0.0), vec2(1.0))), max(1.0, g) / grid.y);
            best += colour * ink * lit / max(uInk[rank], 0.04);
        }
    }
    float top = max(best.r, max(best.g, best.b)), cap = max(1.0, max(max(c.r, c.g), c.b));
    vec3 letter = top > cap ? best * (cap / top) : best;
    return mix(c, letter, e * min(1.0, 0.35 * uFrames));
}

// The stage recipes' stages (src/stages/, docs/design/stage-recipe.md): written after this file by
// the engine, with each recipe's own shader; any number it does not know draws as Linotype.
vec3 recipeStage(int mode, vec2 p, float e, vec2 k);

void main() {
    vec2 p = toPlane(vUV);
    float e = uStrength;
    vec2 k = uKnob;
    vec3 c;
#ifdef ONE_STAGE  // the engine's copy for one stage (docs/design/stage-programs.md): its line of the list below
    c = ONE_STAGE;
#else
    switch (uMode) {
        case 0: c = vapour(p, e, k); break;
        case 1: c = bleed(p, e, k); break;
        case 2: c = burrow(p, e, k); break;
        case 3: c = spectra(p, e, k); break;
        case 4: c = filament(p, e, k); break;
        case 5: c = facet(p, e, k); break;
        case 6: c = vidicon(p, e, k); break;
        case 7: c = patchwork(p, e, k); break;
        case 8: c = stasis(p, e, k); break;
        case 9: c = swell(p, e, k); break;
        case 10: c = sink(p, e, k); break;
        case 11: c = thaw(p, e, k); break;
        case 12: c = weather(p, e, k); break;
        case 13: c = lattice(p, e, k); break;
        case 14: c = tide(p, e, k); break;
        case 15: c = sift(p, e, k); break;
        case 16: c = spill(p, e, k); break;
        case 17: c = lens(p, e, k); break;
        case 18: c = dapple(p, e, k); break;
        case 19: c = liquid(p, e, k); break;
        case 20: c = monitor(p, e, k); break;
        case 21: c = ringStage(p, e, k); break;
        case 22: c = current(p, e, k); break;
        case 23: c = delayStage(p, e, k); break;
        case 24: c = ferment(p, e, k); break;
        case 25: c = mould(p, e, k); break;
        case 26: c = culture(p, e, k); break;
        case 27: c = palindrome(p, e, k); break;
        case 28: c = clockwork(p, e, k); break;
        case 29: c = skyline(p, e, k); break;
        case 30: c = lathe(p, e, k); break;
        case 31: c = filings(p, e, k); break;
        case 32: c = mass(p, e, k); break;
        case 33: c = drape(p, e, k); break;
        case 34: c = octaves(p, e, k); break;
        case 35: c = knead(p, e, k); break;
        case 36: c = overprint(p, e, k); break;
        case 37: c = cavity(p, e); break;
        case 38: c = graft(p, e); break;
        case 39: c = sandplate(p, e, k); break;
        case 40: c = dipole(p, e, k); break;
        case 41: c = caustic(p, e, k); break;
        case 42: c = latch(p, e); break;
        case 43: c = raster(p, e, k); break;
        case 44: c = avalanche(p, e); break;
        case 45: c = quanta(p, e); break;
        case 46: c = harp(p, e); break;
        case 47: c = scratch(p, e); break;
        case 48: c = room(p, e); break;
        case 49: c = fuse(p, e); break;
        case 50: c = pressure(p, e, k); break;
        case 51: c = chord(p, e); break;
        case 52: c = measure(p, e); break;
        case 53: c = linotype(p, e, k); break;
        default: c = recipeStage(uMode, p, e, k); break;
    }
#endif
    if (uWhere != 0) c = mix(at(p), c, whereWeight(p));
    fragColor = vec4(max(c, vec3(0.0)), 1.0);
}

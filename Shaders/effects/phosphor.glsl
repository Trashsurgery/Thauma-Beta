// Phosphor (an old picture tube): the picture drawn as rows of a beam, bright rows swelling into
// the dark gaps between them, seen through stripes of red, green and blue phosphor on a curved
// glass that glows around its bright parts. Knob A rows (100 coarse rows to 400 fine ones down
// the picture, even by ratio; on a picture too small to show them, rows 6 to 2.5 pixels tall),
// knob B mask (the phosphor stripes, from none to strong), knob C curve (from a flat screen to a
// bulging tube with rounded corners), knob D glow (the light spreading from the bright parts).
// The rows read a smaller copy of the picture and the glow a blurred one, both from Veil's blur
// (Engine::runBlur). Nothing moves, so a still picture stays still (unless Hum or Afterglow, set B,
// below, are off their middle). The amount fades the tube in.
// Past the tube's rounded edge the glass is lit by the picture's own blurred light, a little dimmed,
// not left black: a loop after the effects that zooms, turns or tiles the picture would carry a
// black corner into the middle and swing whole parts of the screen dark and light with its turn.
// Knobs 10 to 12 (deep rework, 16 Nov 2026; docs/design/phosphor-deep.md, reference notes in the
// project folder's plan/deep-rework/phosphor/LOOK-NOTES.md) rest at 0, where the tube is exactly as
// before: Glass (the thick front glass: its halo, the room's grey light on the unlit phosphor, the
// dimmer corners), Drive (the beam pushed hard: bright lines
// swell and soften, the picture swells with the light on it, the phosphor saturates) and Age (a worn
// tube: magnetised colour stains, a tired blue gun, browned middle, soft focus). Nothing they add
// flickers: each is fixed in place, or follows the picture's own light.
const float kRowsFew = 100.0;     // rows down the picture at knob A's bottom
const float kRowsMany = 400.0;    // and at its top
const float kRowLeast = 2.5;      // the thinnest row, in pixels of the picture
const float kRowMost = 6.0;       // the thickest row at knob A's bottom, on a small picture
const float kTubeLimit = 6.0;     // light far past white (from earlier effects) is eased under this
const float kBeamDark = 0.62;     // the beam's width for a black row, in rows
const float kBeamBright = 1.08;   // and for a white one
#define kBeamFocus (1.9 * exp2((uDetail - 0.5) * 2.0))     // how quickly a row's light falls off away from its middle
const float kRowLight = 1.55;     // makes up the light the gaps between rows take away
const float kGlowShare = 0.55;    // the blurred light added at full glow
const float kRimLight = 0.75;     // the blurred light on the glass past the tube's edge
const float kMaskDepth = 0.3;     // how far the stripes dim and brighten the channels at full mask

// From crt-lottes (libretro glsl-shaders, Warp), public domain, by Timothy Lottes. Changed for
// Thauma: one knob sets both bends.
vec2 tubeWarp(vec2 uv, float curve) {
    vec2 p = uv * 2.0 - 1.0;
    p *= vec2(1.0 + p.y * p.y * 0.09 * curve, 1.0 + p.x * p.x * 0.12 * curve);
    return p * 0.5 + 0.5;
}

// From crt-geom-mini (libretro glsl-shaders, its corner trick), MIT, Copyright DariusG 2024-2026.
// Changed for Thauma: the corners grow with the curve and the edge is a pixel soft, not cut.
float tubeEdge(vec2 q, float curve) {
    vec2 corner = min(q, 1.0 - q);
    if (corner.x <= 0.0 || corner.y <= 0.0) return 0.0;
    float inside = corner.x * corner.y - 0.06 * curve * 0.001;
    return clamp(inside / max(fwidth(inside), 1e-7) + 0.5, 0.0, 1.0);
}

// From crt-hyllian (libretro glsl-shaders), MIT, Copyright (C) 2011-2020 Hyllian. Changed for
// Thauma: the width follows each channel's screen brightness, and the widths and focus are
// Thauma's own. A row's light at `dist` rows from its middle; bright rows are wider.
vec3 beam(float dist, vec3 c) {
    vec3 width = mix(vec3(kBeamDark), vec3(kBeamBright), sqrt(clamp(c, 0.0, 1.0)));
    vec3 d = kBeamFocus * dist / width;
    return exp(-d * d);
}

// The same, for a beam pushed harder (Drive, knob 11) or a tired gun's softer focus (Age, knob 12):
// the spot grows with the current far past the plain beam's (a bright row swells into its
// neighbours, so the gaps close in the light and stay open in the dark), and `soften` widens all.
// Real guns: the crossover's image and the lens's spherical error both grow with the current.
vec3 beamDriven(float dist, vec3 c, float drive, float soften) {
    vec3 lit = sqrt(clamp(c, 0.0, 1.0 + 0.8 * drive));  // at Drive 0, the plain beam's own clamp
    vec3 width = mix(vec3(kBeamDark * (1.0 - 0.25 * drive)), vec3(kBeamBright * (1.0 + 1.6 * drive + 1.4 * drive * drive)), lit);
    vec3 d = kBeamFocus * dist / (width * (1.0 + soften));
    return exp(-d * d);
}

// From crt-lottes (libretro glsl-shaders, Mask, the aperture grille), public domain, by Timothy
// Lottes. Changed for Thauma: one strength knob, the dark and light levels kept either side of
// one, and stripes as wide as the picture's scale.
vec3 grille(float strength) {
    float stripe = max(1.0, floor(uPixelScale + 0.5));
    float which = mod(floor(gl_FragCoord.x / stripe), 3.0);
    vec3 m = vec3(1.0 - kMaskDepth * strength);
    float light = 1.0 + kMaskDepth * strength;
    if (which < 0.5) m.r = light;
    else if (which < 1.5) m.g = light;
    else m.b = light;
    return m;
}

// Mask Type (knob 6, set B, 15 Nov 2026): the real tube masks, morphing one into the next. The
// aperture grille above at the middle (as before); to the left the slot mask (the same stripes cut
// into staggered slots) and then, at the end, the shadow mask (round dots in triangles of red,
// green and blue); to the right the coarse round dots of a cheap home set, over twice the
// pitch. Since 16 Nov 2026 (Athron: "make the different mask types a bit more obvious") the slots
// and dots are bigger than the grille's stripes (slots two pixels wide, the shadow mask's dots four
// and a half, the home set's ten) and cut deeper (their colours 1.4 times the grille's, the dark
// between them nearly twice as dark), so each reads as its own mask; the grille itself is unchanged.
const float kTypeDepth = 1.4;     // the slots' and dots' colours against the grille's
const float kTypeGap = 2.2;       // the dark between slots and dots, against the grille's depth
vec3 maskTriad(int which, float strength) {
    vec3 m = vec3(1.0 - kTypeDepth * kMaskDepth * strength);
    float light = 1.0 + kTypeDepth * kMaskDepth * strength;
    if (which == 0) m.r = light;
    else if (which == 1) m.g = light;
    else m.b = light;
    return m;
}
vec3 slotMask(float strength) {
    float stripe = 2.0 * max(1.0, floor(uPixelScale + 0.5));
    vec2 at = gl_FragCoord.xy / stripe;
    float column = floor(at.x);
    float triad = floor(column / 3.0);
    // Slots three stripes tall with a stripe of dark between, every other triad half a slot down.
    float y = mod(at.y + 2.0 * mod(triad, 2.0), 4.0);
    vec3 m = maskTriad(int(mod(column, 3.0)), strength);
    return y < 1.0 ? vec3(1.0 - kTypeGap * kMaskDepth * strength) : m;
}
vec3 dotMask(float strength, float pitch) {
    // Round dots on rows a dot apart, every other row half a dot along: each dot one of the three
    // colours in turn, so any three neighbours make a triangle of red, green and blue.
    vec2 at = gl_FragCoord.xy / pitch;
    float row = floor(at.y);
    float x = at.x + 0.5 * mod(row, 2.0);
    float cell = floor(x);
    vec2 inside = vec2(x - cell, at.y - row) - 0.5;
    float dotShape = 1.0 - smoothstep(0.3, 0.48, length(inside));
    vec3 lit = maskTriad(int(mod(cell + 2.0 * mod(row, 2.0), 3.0)), strength);
    return mix(vec3(1.0 - kTypeGap * kMaskDepth * strength), lit, dotShape);
}
vec3 tubeMask(float strength, float type) {
    if (type == 0.5) return grille(strength);
    float stripe = max(1.0, floor(uPixelScale + 0.5));
    if (type > 0.5) return mix(grille(strength), dotMask(strength, 10.0 * stripe), smoothstep(0.0, 1.0, (type - 0.5) * 2.0));
    float t = (0.5 - type) * 4.0;  // 0 the grille, 1 the slots, 2 the shadow mask's dots
    return t <= 1.0 ? mix(grille(strength), slotMask(strength), t) : mix(slotMask(strength), dotMask(strength, 4.5 * stripe), t - 1.0);
}

// The picture at a row's middle, from the halved copy whose pixels fit inside a row (the picture
// itself when none does), so fine detail between rows is gathered, not skipped.
vec3 rowPicture(int level, vec2 uv) {
    if (level < 0) return texture(uPicture, uv).rgb;
    if (level == 0) return texture(uBlur0, uv).rgb;
    if (level == 1) return texture(uBlur1, uv).rgb;
    if (level == 2) return texture(uBlur2, uv).rgb;
    return texture(uBlur3, uv).rgb;
}

// The rows' light at q on the glass.
vec3 tubeRows(vec2 q, float rows, int level) {
    float y = q.y * rows - 0.5;
    float r0 = floor(y);
    float f = y - r0;
    vec3 a = rowPicture(level, vec2(q.x, (r0 + 0.5) / rows));
    vec3 b = rowPicture(level, vec2(q.x, (r0 + 1.5) / rows));
    return kRowLight * (a * beam(f, a) + b * beam(1.0 - f, b));
}

// The rows with Drive and Age's beam (knobs 11 and 12). The light a row gives is kept: a wider spot
// spreads the same light, so a swollen row is dimmer at its middle, as on the tube. A driven row also
// reads its picture a step softer where it is bright (the spot is bigger than a pixel there).
vec3 tubeRowsDriven(vec2 q, float rows, int level, float drive, float soften) {
    float y = q.y * rows - 0.5;
    float r0 = floor(y);
    float f = y - r0;
    vec2 ua = vec2(q.x, (r0 + 0.5) / rows), ub = vec2(q.x, (r0 + 1.5) / rows);
    vec3 a = rowPicture(level, ua);
    vec3 b = rowPicture(level, ub);
    if (drive > 0.0) {
        int soft = min(level + 2, min(uBlurTop - 1, 3));
        a = mix(a, rowPicture(soft, ua), drive * smoothstep(0.3, 1.2, maxChannel(a)));
        b = mix(b, rowPicture(soft, ub), drive * smoothstep(0.3, 1.2, maxChannel(b)));
    }
    vec3 ka = (vec3(kBeamDark) + (vec3(kBeamBright) - vec3(kBeamDark)) * sqrt(clamp(a, 0.0, 1.0)));
    vec3 wa = mix(vec3(kBeamDark * (1.0 - 0.25 * drive)), vec3(kBeamBright * (1.0 + 1.6 * drive + 1.4 * drive * drive)), sqrt(clamp(a, 0.0, 1.0 + 0.8 * drive))) * (1.0 + soften);
    vec3 kb = (vec3(kBeamDark) + (vec3(kBeamBright) - vec3(kBeamDark)) * sqrt(clamp(b, 0.0, 1.0)));
    vec3 wb = mix(vec3(kBeamDark * (1.0 - 0.25 * drive)), vec3(kBeamBright * (1.0 + 1.6 * drive + 1.4 * drive * drive)), sqrt(clamp(b, 0.0, 1.0 + 0.8 * drive))) * (1.0 + soften);
    // Each row keeps the light of its plain beam: scaled by the plain width over the new one.
    return kRowLight * (a * beamDriven(f, a, drive, soften) * ka / wa + b * beamDriven(1.0 - f, b, drive, soften) * kb / wb);
}

// The picture's mean light, from the most blurred copy at five places (Drive's swelling raster).
float meanLight() {
    vec3 sum = blurTopRead(vec2(0.5)) + blurTopRead(vec2(0.25, 0.25)) + blurTopRead(vec2(0.75, 0.25)) +
               blurTopRead(vec2(0.25, 0.75)) + blurTopRead(vec2(0.75, 0.75));
    return lum(sum) * 0.2;
}

// Glass (knob 10): the light that leaves the phosphor at a steep slant meets the front of the glass,
// half of it bounces back and lights the phosphor again in a ring about 3.5 glass thicknesses
// across (the halo). Here: the blurred picture read on a ring round the place, twelve reads. The
// ring is 0.5% to 4.5% of the screen's height out, as the glass goes from thin to an old set's slab.
vec3 glassHalo(vec2 q, float glass) {
    float radius = mix(0.005, 0.045, glass);
    vec3 sum = vec3(0.0);
    for (int i = 0; i < 12; ++i) {
        float a = kTurn * (float(i) + 0.5) / 12.0;
        sum += blurTopRead(q + radius * vec2(cos(a) / uAspect, sin(a)));
    }
    return sum / 12.0;
}

// Age (knob 12): the stains a magnetised mask leaves (the beams land on their neighbours' phosphor),
// as gains on red, green and blue: two or three soft patches, strongest toward the corners and edges.
vec3 purityStain(vec2 q, float age) {
    vec2 p = (q - 0.5) * vec2(uAspect, 1.0);
    float edge = smoothstep(0.05, 0.65, length(p));
    float a = softNoise(p * 2.2 + vec2(3.1, 7.7), 0x51a7u) - 0.5;
    float b = softNoise(p * 2.2 + vec2(11.3, 1.9), 0x7e21u) - 0.5;
    // Pushes toward magenta (a > 0), green (a < 0), and blue against yellow (b).
    vec3 tilt = vec3(a + 0.35 * b, -a, -0.8 * b);
    return max(vec3(0.0), vec3(1.0) + (2.6 + 2.0 * age * age) * age * (0.3 + edge) * tilt);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 q = tubeWarp(uv, uKnob.z);
    vec2 glassAt = q;  // the glass's own place: the raster below may swell or sway, the glass does not
    float glass = clamp(uKnob3.x, 0.0, 1.0), drive = clamp(uKnob3.y, 0.0, 1.0), age = clamp(uKnob3.z, 0.0, 1.0);
    // Drive: a bright picture loads the tube's high voltage, which sags, so the beams bend further and
    // the whole picture swells (up to about 7% across, by the mean light), and shrinks back in the dark.
    if (drive > 0.0) q = 0.5 + (q - 0.5) / (1.0 + (0.06 + 0.04 * drive) * drive * min(meanLight(), 1.2));
    // Hum (knob 9, set B; made true to the tube 16 Nov 2026): mains ripple in the supply. It bends the
    // sweep (the rows sway sideways, most where the bar is) and dims and lifts the light in a broad
    // band that crawls up the screen, as the mains and the picture's rate drift past each other. To
    // the right two bars (a full-wave supply, ripple at twice the mains), to the left one. Nothing at
    // the middle.
    float hum = (uKnob2.w - 0.5) * 2.0;
    float humBars = hum > 0.0 ? 2.0 : 1.0;
    float humWave = kTurn * (humBars * q.y - 0.22 * uPhase);
    if (hum != 0.0) q.x += abs(hum) * 0.0022 * sin(humWave + 0.6);
    float height = 1080.0 * uPixelScale;
    float fewest = min(kRowsFew, height / kRowMost), most = min(kRowsMany, height / kRowLeast);
    float rows = fewest * pow(most / fewest, uKnob.x);
    // The halved copies have 2, 4, 8 ... pixels to a texel; the one blurred for the glow is left out.
    int level = clamp(int(floor(log2(height / rows))) - 1, -1, min(uBlurTop - 1, 3));
    float soften = (0.8 + 0.6 * age) * age;  // a tired gun's focus
    bool driven = drive > 0.0 || age > 0.0;
    vec3 lit = driven ? tubeRowsDriven(q, rows, level, drive, soften) : tubeRows(q, rows, level);
    // Convergence (knob 8, set B; made true to the tube 16 Nov 2026): the red and blue beams land apart
    // from the green. To the right the corner error of a worn yoke, growing from nothing in the middle
    // to about a hundredth of the screen at the corners; to the left the whole-screen error of a
    // tube whose neck magnets have slipped: red and blue apart by the same amount everywhere, up to
    // two thirds of a row. Nothing at the middle.
    float converge = (uKnob2.z - 0.5) * 2.0;
    if (converge != 0.0) {
        vec2 off = converge > 0.0 ? 0.012 * converge * (q - 0.5) * 2.0 * length(q - 0.5) * 1.4
                                  : vec2(0.33, 0.12) * (-converge) / rows * vec2(1.0 / uAspect, 1.0) * 2.0;
        lit.r = (driven ? tubeRowsDriven(q + off, rows, level, drive, soften) : tubeRows(q + off, rows, level)).r;
        lit.b = (driven ? tubeRowsDriven(q - off, rows, level, drive, soften) : tubeRows(q - off, rows, level)).b;
    }
    // Afterglow (knob 7, set B; made true to the tube 16 Nov 2026): phosphor that keeps glowing after
    // the beam has passed, so bright things that move leave a trail where they were brighter than
    // now. To the right an amber terminal's phosphor: one colour, a smooth fall. To the left a radar
    // tube's two layers: a quick blue-white flash that dies first, then a long yellow-green glow. The
    // trail's length grows with the knob, from a twentieth of a second to most of one. Reads the
    // picture history only while the knob is off its middle (effectReadsHistory).
    float after = (uKnob2.y - 0.5) * 2.0;
    if (after != 0.0) {
        float reach = abs(after);
        vec2 at = clamp(q, 0.0, 1.0);
        float now = lum(nowAsAny(at, 0.05));
        float hold = mix(0.05, 0.6, reach * reach);  // the glow's fall time, seconds to a third
        vec3 trail = vec3(0.0);
        // Each place reads its own moments, a fixed fraction of a step apart from its neighbours', so a
        // fast light leaves one smooth smear, not six copies (the pattern never changes, so it never flickers).
        float j = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715))));
        for (int k = 0; k < 6; ++k) {
            float t = hold * (float(k) + j + 0.25) / 4.5;
            float gone = max(lum(pastFast(at, t)) - now, 0.0);
            vec3 glow = after > 0.0 ? vec3(1.0, 0.62, 0.18) * exp(-1.1 * t / hold)
                                    : vec3(0.55, 1.0, 0.3) * exp(-0.8 * t / hold) + vec3(0.6, 0.7, 1.0) * exp(-6.0 * t / hold);
            trail = max(trail, gone * glow);
        }
        lit += 1.6 * mix(0.4, 1.0, reach) * reach * trail;
    }
    // Hum's band: the light rises and falls by up to a third as the band passes.
    if (hum != 0.0) {
        float band = cos(humWave);
        lit *= 1.0 - 0.33 * abs(hum) * (0.5 + 0.5 * band) * (0.5 + 0.5 * band) + 0.06 * abs(hum) * band;
    }
    // Drive: phosphor gives less light per electron as the current climbs, so the brightest parts flatten
    // toward white instead of shooting past it.
    if (drive > 0.0) {
        float peak = maxChannel(lit);
        float sat = mix(1e3, 1.25, drive);
        if (peak > 0.0) lit = mix(lit, lit * (sat * (1.0 - exp(-peak / sat)) / peak), drive) + (0.08 + 0.14 * drive * drive) * drive * vec3(lum(lit) * lum(lit));
    }
    // Age: a magnetised mask's stains, a tired blue gun that cannot reach full light, and the middle of
    // the screen, which the beam has worked hardest, gone a little brown and dim.
    if (age > 0.0) {
        lit *= purityStain(glassAt, age);
        lit.b *= 1.0 - (0.45 + 0.25 * age * age) * age * smoothstep(0.1, 0.9, lit.b);
        vec2 mid = (glassAt - 0.5) * vec2(uAspect, 1.0);
        lit *= mix(vec3(1.0), mix(vec3(0.88, 0.78, 0.6), vec3(0.8, 0.66, 0.45), age * age), age * exp(-2.5 * dot(mid, mid)));
        // Near the top, worn phosphor: the coating has burned unevenly, in fine blotches fixed in place.
        lit *= 1.0 - 0.35 * age * age * age * softNoise(mid * 34.0 + vec2(5.3, 2.1), 0x2b3du);
    }
    vec3 mask = tubeMask(uKnob.y, uKnob2.x);
    vec3 glow = blurPicture(uBlurTop, q);
    vec3 rim = kRimLight * blurPicture(uBlurTop, clamp(q, 0.0, 1.0));
    vec3 face = lit * mask + kGlowShare * uKnob.w * glow;
    // Drive: the overdriven spot's flare, a haze round the brightest parts over the mask.
    // Near the top the overloaded picture amplifier cannot fall back fast enough after a bright part, so
    // its light streaks off to the right along the rows.
    if (drive > 0.0) {
        face += (0.45 + 0.5 * drive) * drive * drive * brightPart(glow, 0.5);
        vec2 streak = vec2(0.03 / uAspect, 0.0);
        vec3 trail = 0.5 * blurPicture(uBlurTop, q - streak) + 0.3 * blurPicture(uBlurTop, q - 2.0 * streak) + 0.2 * blurPicture(uBlurTop, q - 3.5 * streak);
        face += 1.1 * drive * drive * drive * brightPart(trail, 0.35);
    }
    // Glass: the halo (the light bounced back off the front of the glass), the grey of the unlit phosphor
    // in a lit room (raised blacks, showing the mask's own stripes faintly), the corners dimmer (a
    // longer, slanting path for the beam and thicker glass; a fifth to a third darker). No reflection
    // of the room: Athron did not want a shine on the glass (16 Nov 2026).
    if (glass > 0.0) {
        face += (0.02 + 0.1 * glass + 0.12 * glass * glass) * glass * glassHalo(glassAt, glass);
        vec2 c = glassAt - 0.5;
        float corner = 1.0 - (0.08 + 0.3 * glass + 0.15 * glass * glass) * glass * smoothstep(0.0, 0.5, dot(c * vec2(1.6, 1.9), c * vec2(1.6, 1.9)));
        face *= corner;
        // A thick old slab of glass is tinted, a little green-grey, and takes some light on the way out.
        face *= mix(vec3(1.0), vec3(0.86, 0.95, 0.9), glass * glass);
        face += glass * glass * 0.008 * vec3(0.9, 1.0, 0.95) * (0.6 + 0.4 * mask);
    }
    vec3 tube = mix(rim, face, tubeEdge(q, uKnob.z));
    return fadeIn(base, limitBrightness(tube, kTubeLimit), uAmount);
}

// Dropout (worn video tape): the picture sent down one cable and played back from a tired tape.
// Brightness and colour share one signal, so colour smears sideways, lags behind the brightness
// and shimmers into rainbow edges and crawling dots; edges ring a little; at the bottom the lines
// tear sideways where the tape heads switch; a band of rough, noisy lines rolls slowly down the
// picture; the lines' edges waver; specks of snow streak along the lines and now and then a line
// loses its colour. Knob A bleed (colour smear, lag, ringing and hue unrest, from a good tape to
// a worn one), knob B tracking (the torn bottom, the rolling band and the wavering edges, from
// none to bad), knob C snow (snow and lines losing their colour), knob D speed (how fast it all
// moves: half a field to 60 fields a second; it moves uPhase, which counts fields). Everything
// that is new each field eases into the next field's, so it moves as smoothly as the clock.
// Sideways sway is Warble's, so the lines here only waver by a few pixels. Patterns are counted
// in the lines and pixels of a 480-line tape stretched over the picture, so they look the same at
// any size. The amount fades it all in.
//
// The steps follow ntsc-rs (apply_effect_to_yiq_field): snow, head switching and tracking noise
// on the joined signal, then the split back into brightness and colour, then the colour's phase
// error and delay, the edge wave, the tape's softening, and colour loss. The long filters along
// each line become short sums over neighbouring pixels.
#define kTapeLines (480.0 * exp2((uDetail - 0.5) * 2.0))    // lines of tape down the picture
const float kBandRoll = 720.0;     // fields for the tracking band to roll down the picture once
// The tracking band's extra roll, 0..1 (set B, 15 Nov 2026): Tracking Speed (knob 6, a sixth as
// fast to 6 times) rolls the band faster or slower than the clock; the engine keeps how far ahead
// or behind that has put it (stepClocks), 0 at the middle, so the knob slides the band and never
// jumps it.
uniform float uDropoutBand;

// From tiny_ntsc (libretro glsl-shaders, rgb_yiq and yiq_rgb), MIT, Copyright DariusG 2025-2026.
// Changed for Thauma: written as dot products.
vec3 toYiq(vec3 c) {
    return vec3(dot(c, vec3(0.3, 0.59, 0.11)), dot(c, vec3(0.6, -0.275, -0.32)), dot(c, vec3(0.21, -0.52, 0.31)));
}
vec3 fromYiq(vec3 c) {
    return vec3(c.x + 0.956 * c.y + 0.621 * c.z, c.x - 0.272 * c.y - 0.647 * c.z, c.x - 1.106 * c.y + 1.703 * c.z);
}

// Smooth noise across neighbouring lanes (lines, or stretches of a line) for clock step `n`.
float laneNoise(float x, float n, uint salt) {
    float i = floor(x);
    float f = x - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(stepRandom(n, kDamageWrap, int(i), salt), stepRandom(n, kDamageWrap, int(i) + 1, salt), f);
}

// Smooth noise down the lines (a knot every unit of `lanes`) and along the clock (a knot every
// unit of `t`, repeating every `steps`).
float sheetNoise(float lanes, float t, float steps, uint salt) {
    float i = floor(lanes);
    float f = lanes - i;
    f = f * f * (3.0 - 2.0 * f);
    return mix(clockNoise(t, steps, int(i), salt), clockNoise(t, steps, int(i) + 1, salt), f);
}

// From ntsc-rs (row_speckles), MIT, Copyright (c) valadaptive. Changed for Thauma: each stretch of
// 64 tape pixels along a line holds at most one speck, found by the pixel itself, instead of a
// running draw along the line. A speck is a short ringing streak that fades along the line.
float snow(float x, float line, float field, float chance) {
    if (chance <= 0.0) return 0.0;
    const float kStretch = 64.0;
    uint salt = mixBits(uint(mod(field, kDamageWrap)) + 0x3cu);
    float total = 0.0;
    float here = floor(x / kStretch);
    for (int k = 0; k < 2; ++k) {
        ivec2 c = ivec2(int(here) - k, int(line));
        if (cellRandom(c, salt) >= chance) continue;
        float start = (float(c.x) + cellRandom(c, salt + 1u)) * kStretch;
        float len = mix(8.0, 64.0, cellRandom(c, salt + 2u));
        float freq = len * mix(3.0, 5.0, cellRandom(c, salt + 3u));
        float d = x - start;
        if (d < 0.0 || d >= len) continue;
        float fall = 1.0 - d / len;
        total += cos(kHalfTurn * d / freq) * fall * fall * mix(-1.0, 2.0, cellRandom(c, salt + 4u));
    }
    return total;
}

// From ntsc-rs (head_switching), MIT, Copyright (c) valadaptive. Changed for Thauma: its height and
// push follow the tracking knob, and each line's jitter eases from one field to the next. How far
// (in tape pixels) the bottom lines are pushed right; the top of the band is pushed furthest.
float headSwitch(float line, float n, float into, float track) {
    float rows = 3.0 + 9.0 * track;
    float fromBottom = kTapeLines - 1.0 - line;
    if (track <= 0.0 || fromBottom >= rows) return 0.0;
    float push = 72.0 * track * pow((fromBottom + 3.0) / (rows + 3.0), 1.5);
    float jitter = mix(stepRandom(n, kDamageWrap, int(line), 0x5au), stepRandom(n + 1.0, kDamageWrap, int(line), 0x5au), into);
    return push + jitter - 0.5;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float bleed = uKnob.x, snowy = uKnob.z;
    // Tracking (1.1, set B ranges): the old travel over the knob's first 0.6 (look format 19 takes an
    // older look's place there), then much rougher to 2.2 times the old top: a taller torn bottom, a
    // wider band, edges wavering harder. The snow and grain in the band stay at the old top's.
    float track = uKnob.y <= 0.6 ? uKnob.y / 0.6 : 1.0 + 3.0 * (uKnob.y - 0.6);
    float trackSnow = min(track, 1.0);
    float field = uPhase;
    float n = floor(field);
    float into = field - n;
    float tapeWidth = kTapeLines * uAspect;
    float lineAt = (1.0 - uv.y) * kTapeLines;  // from the top, as a tape is played
    float line = floor(lineAt);
    float x = uv.x * tapeWidth;

    // Where along its line each pixel is read from: the head switch, the tracking band and the
    // edge wave push lines sideways.
    float pushed = headSwitch(line, n, into, track);
    float shift = pushed;
    // From ntsc-rs (tracking_noise), MIT, Copyright (c) valadaptive. Changed for Thauma: the band
    // rolls slowly down the whole picture instead of sitting at the bottom, and is as tall as the
    // tracking knob asks. Inside it, lines shift, grain and snow more towards its lower edge.
    float bandRows = 6.0 + 30.0 * track;
    // Tracking Speed (set B): rolled faster than the clock, the band smears taller, up to three
    // times at the top, so the speed reads at a glance. As before from the middle down.
    float smear = (uKnob2.x - 0.5) * 2.0;
    if (smear > 0.0) bandRows *= 1.0 + 2.0 * smear;
    float bandTop = fract(field / kBandRoll + 0.37 + uDropoutBand) * (kTapeLines + bandRows) - bandRows;
    float inBand = track > 0.0 ? (lineAt - bandTop) / bandRows : -1.0;
    float band = inBand >= 0.0 && inBand <= 1.0 ? inBand : 0.0;
    if (band > 0.0) {
        float wobble = mix(laneNoise(line * 0.5, n, 0x71u), laneNoise(line * 0.5, n + 1.0, 0x71u), into);
        shift += (2.0 * wobble - 1.0) * band * 5.0 * track;
    }
    // From ntsc-rs (vhs_edge_wave), MIT, Copyright (c) valadaptive. Changed for Thauma: two layers of
    // smooth noise down the lines and along the clock, a few pixels wide at full tracking.
    float wave = (sheetNoise(line / 20.0, field / 5.0, kDamageWrap / 5.0, 0x23u) - 0.5) +
                 0.5 * (sheetNoise(line / 7.0, field / 2.0, kDamageWrap / 2.0, 0x24u) - 0.5);
    shift += 2.6 * track * wave;
    float readAt = x - shift;
    float blankBelow = pushed > 0.0 ? 0.0 : -1e9;  // the head switch leaves black behind it

    // The joined signal, back into brightness and colour (tiny_ntsc's carrier, below).
    float v = uv.y;
    float lineTurn = mod(line, 2.0) * kHalfTurn;
    float crawl = mod(field * 0.5, 4.0) * 0.5 * kHalfTurn;
    // From tiny_ntsc (libretro glsl-shaders, its main), MIT, Copyright DariusG 2025-2026. Changed for
    // Thauma: the carrier turns a quarter each tape pixel along the picture's own coordinates, its
    // dots crawl on the effect's clock, brightness is summed over one carrier turn (and over two
    // for the tape's edge ringing), and colour over a window as wide and as late as the bleed knob
    // asks, centred to the left so colour trails behind brightness.
    float yNear = 0.0, yWide = 0.0, wideWeight = 0.0;
    {
        float t = readAt - 3.5;
        float phase = t * 0.5 * kHalfTurn + lineTurn + crawl;
        vec2 carrier = vec2(cos(phase), sin(phase));
        for (int k = -4; k < 4; ++k, t += 1.0) {
            vec3 yiq = t < blankBelow ? vec3(0.0) : toYiq(toScreen(texture(uPicture, vec2(clamp(t, 0.0, tapeWidth) / tapeWidth, v)).rgb));
            float signal = yiq.x + dot(yiq.yz, carrier);
            float w = 0.75 + 0.25 * cos(float(k) * 0.25 * kHalfTurn);
            yWide += signal * w;
            wideWeight += w;
            if (k >= -2 && k < 2) yNear += 0.25 * signal;
            carrier = vec2(-carrier.y, carrier.x);
        }
    }
    yWide /= wideWeight;
    float y = yNear + mix(0.3, 1.1, bleed) * (yNear - yWide);

    int taps = 4 * int(2.0 + 6.0 * bleed + 0.5);
    float lag = mix(1.0, 6.0, bleed);
    vec2 iq = vec2(0.0);
    float colourWeight = 0.0;
    {
        float t = readAt - lag - 0.5 * float(taps - 1);
        float phase = t * 0.5 * kHalfTurn + lineTurn + crawl;
        vec2 carrier = vec2(cos(phase), sin(phase));
        for (int j = 0; j < 32; ++j, t += 1.0) {
            if (j >= taps) break;
            vec3 yiq = t < blankBelow ? vec3(0.0) : toYiq(toScreen(texture(uPicture, vec2(clamp(t, 0.0, tapeWidth) / tapeWidth, v)).rgb));
            float signal = yiq.x + dot(yiq.yz, carrier);
            float w = 0.5 - 0.5 * cos(kTurn * (float(j) + 0.5) / float(taps));
            iq += 2.0 * signal * carrier * w;
            colourWeight += w;
            carrier = vec2(-carrier.y, carrier.x);
        }
    }
    iq *= 1.15 / colourWeight;

    // From ntsc-rs (chroma_phase_error and chroma_phase_noise), MIT, Copyright (c) valadaptive.
    // Changed for Thauma: both follow the bleed knob, and the noise eases between fields.
    float unrest = mix(stepRandom(n, kDamageWrap, int(line), 0x91u), stepRandom(n + 1.0, kDamageWrap, int(line), 0x91u), into);
    iq = turn(iq, kTurn * bleed * (0.015 + 0.05 * (unrest - 0.5)));
    // From ntsc-rs (chroma_loss), MIT, Copyright (c) valadaptive. Changed for Thauma: the chance
    // follows the snow knob, and a line's colour fades out and back between fields.
    float lose = 0.06 * snowy;
    iq *= 1.0 - mix(step(stepRandom(n, kDamageWrap, int(line), 0x92u), lose),
                    step(stepRandom(n + 1.0, kDamageWrap, int(line), 0x92u), lose), into);

    // Snow along the lines, thickest at the tracking band's lower edge, and the band's grain.
    float chance = 0.12 * snowy * snowy + 0.5 * trackSnow * band * band;
    y += 0.5 * mix(snow(readAt, line, n, chance), snow(readAt, line, n + 1.0, chance), into);
    float grain = mix(laneNoise(x * 0.25, n, 0x93u + uint(line)), laneNoise(x * 0.25, n + 1.0, 0x93u + uint(line)), into);
    y += (grain - 0.5) * 0.6 * trackSnow * band * band;

    vec3 played = fromScreen(clamp(fromYiq(vec3(y, iq)), 0.0, 1.0));
    return fadeIn(base, played, uAmount);
}

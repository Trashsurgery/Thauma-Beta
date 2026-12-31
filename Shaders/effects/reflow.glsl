// Reflow: the picture is read like a page of text, one long sentence of picture, and set again
// at a new line length. What runs off the end of one line carries on at the start of the next,
// so the picture slants and staggers down the frame like a badly set page. Lines can be stretched
// to fill the width or keep their own size, so their starts step across. A slow scroll crawls the
// sentence along, or slides it on the bar like a carriage return.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A lines: uKnob.x, 3 fat bands to 48 fine lines (8 counts, each cross-fading to the next).
// Knob B measure: uKnob.y, each line holds half a line, the plain picture in the middle, to two.
// Knob C order: uChoice.z, across, ox-plough (every other line reversed), down in columns, or
// columns ox-plough (up and down, every other column reversed; knobs set A, 15 Nov 2026, look
// format 19 keeps an old look's order: src/knob_ranges.cpp).
// Knob D scroll: uKnob.w, runs the clock uPhase: still to half a line a second (on the bar it
// picks a slide every 4, 2 or 1 bars).
// The fifth control, Leading: uDetail, no gaps to dark gaps half a line deep.
// Knob 6 sync: uChoice2.x, free crawl, or a slide on the bar.
// Knob 7 justify: uKnob2.y, ragged (lines keep their size, only their starts step) to justified.
// 3 reads a pixel, 12 at most inside both short cross-fades. Follows the bar.
// Thauma's own maths.

const float kReflowList[8] = float[8](3.0, 4.0, 6.0, 8.0, 12.0, 16.0, 24.0, 48.0);

int gRfOrder;
bool reflowColumns() { return gRfOrder == 2 || gRfOrder == 3; }
bool reflowPlough() { return gRfOrder == 1 || gRfOrder == 3; }
float gRfN, gRfYin2;

vec2 reflowFromText(float l, float q) {
    return reflowColumns() ? vec2(l, 1.0 - q) : vec2(q, 1.0 - l);
}

vec3 reflowRead(float s) {
    float j = floor(s), f = s - j;
    float line = mod(j, gRfN);
    if (reflowPlough() && mod(line, 2.0) >= 1.0) f = 1.0 - f;
    return texture(uPicture, clamp(reflowFromText((line + gRfYin2) / gRfN, f), 0.0, 1.0)).rgb;
}

// The colour for N lines, with the stream moved by s0Eff.
vec3 reflowLayout(float N, float l, float q0, float s0Eff, float a, float mEff, float px) {
    gRfN = N;
    float b = floor(l * N), yin = fract(l * N);
    float q = q0;
    if (reflowPlough() && mod(b, 2.0) >= 1.0) q = 1.0 - q;
    float pxAcross = reflowColumns() ? px * N / uAspect : px * N;
    float pxAlong = reflowColumns() ? px : px / uAspect;
    // (6) Leading.
    float g = 0.5 * pow(uDetail, 1.5) * a;
    gRfYin2 = g > 0.0 ? clamp((yin - g) / (1.0 - g), 0.0, 1.0) : yin;
    float gapCover = clamp((g - yin) / pxAcross + 0.5, 0.0, 1.0) * clamp(g / pxAcross, 0.0, 1.0);
    // (7) The stream position, with justify.
    float c = 0.5 * N, off = reflowPlough() ? 0.5 * a : 0.0;
    float st = mix(1.0, mEff, uKnob2.y);
    float sStart = (b - c) * mEff + c + s0Eff + off;
    float s = sStart + q * st, sEnd = sStart + st;
    // (9) Soften the join where a source line ends inside this line.
    vec3 col = reflowRead(s);
    float w0 = 1.5 * pxAlong * st, f = fract(s);
    float J0 = 0.0, wt = 0.0;
    vec3 other = col;
    if (f < w0) {
        J0 = floor(s); other = reflowRead(J0 - 1e-4); wt = 0.5 * (1.0 - f / w0);
    } else if (1.0 - f < w0) {
        J0 = floor(s) + 1.0; other = reflowRead(J0 + 1e-4); wt = 0.5 * (1.0 - (1.0 - f) / w0);
    }
    if (wt > 0.0) {
        wt *= clamp((J0 - sStart) / w0, 0.0, 1.0) * clamp((sEnd - J0) / w0, 0.0, 1.0);
        col = mix(col, other, wt);
    }
    return col * (1.0 - gapCover);
}

// The colour for N lines, with the scroll's half-line dissolve where the stream wraps.
vec3 reflowCount(float N, float l, float q, float a, float mEff, float px) {
    float s0;
    if (uChoice2.x == 1) {
        float sc = uKnob.w;
        if (sc <= 0.0) return reflowLayout(N, l, q, 0.0, a, mEff, px);
        float K = sc < 1.0 / 3.0 ? 4.0 : sc < 2.0 / 3.0 ? 2.0 : 1.0;
        float bs = max(uBarSeconds, 0.05);
        float stepL = N * K / 16.0;
        float tstep = (mod(uBarCount, K) + uBarPhase) * bs;
        float ts = min(0.35 * max(stepL, 1.0), 0.8 * K * bs);
        float sB = floor(uBarCount / K) * stepL + smoothstep(0.0, ts, tstep) * stepL;
        s0 = mod(sB, N);
    } else {
        s0 = mod(48.0 * uPhase, N);
    }
    float s0s = s0 < 0.5 * N ? s0 : s0 - N;
    float mixW = a < 0.999 ? smoothstep(0.5 * N - 0.5, 0.5 * N + 0.5, s0) : 0.0;
    if (mixW <= 0.0 || mixW >= 1.0) return reflowLayout(N, l, q, a * s0s, a, mEff, px);
    return mix(reflowLayout(N, l, q, a * s0, a, mEff, px), reflowLayout(N, l, q, a * (s0 - N), a, mEff, px), mixW);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    // Amount is a straight mix of the full effect, so it fades in evenly (the self-check's fades-in).
    float fa = a;
    a = 1.0;
    float px = 1.0 / (1080.0 * uPixelScale);
    gRfOrder = clamp(uChoice.z, 0, 3);
    // (1) Text coordinates.
    float l = reflowColumns() ? uv.x : 1.0 - uv.y;
    float q = reflowColumns() ? 1.0 - uv.y : uv.x;
    // (2) Lines, from the list with a cross-fade.
    float t = 7.0 * uKnob.x;
    int i0 = int(min(floor(t), 6.0));
    float cw = smoothstep(0.4, 0.6, t - float(i0));
    // (4) Measure (at full; Amount is the mix at the end).
    float mEff = exp2(a * mix(-1.0, 1.0, uKnob.y));
    vec3 col = cw < 1.0 ? reflowCount(kReflowList[i0], l, q, a, mEff, px) : vec3(0.0);
    if (cw > 0.0) col = mix(col, reflowCount(kReflowList[i0 + 1], l, q, a, mEff, px), cw);
    return fadeIn(base, col, fa);
}

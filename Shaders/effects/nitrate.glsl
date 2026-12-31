// Nitrate (old film): the picture as a worn print through an old projector. Scratches run down
// the frame and wander, dust and hairs come and go with each frame, stains drift through the
// emulsion, the frame weaves in the gate and the light breathes, and the print fades towards
// brown with a dim edge and a bright middle. Knob A wear (from a clean print to a battered one:
// scratches, dust and stains), knob B weave (from a steady gate to a loose one: the frame's sway
// and the light's breathing; the frame is shown a little larger as it grows, so its edge never
// shows), knob C fade (from fresh colour to a brown, soft, faded print), knob D speed (the
// projector's pace, from all but stopped at a quarter of a frame a second to 24 frames a second;
// it moves uPhase, which counts frames). Each frame's dust fades into the next frame's, so dust
// and scratches move as smoothly as the clock. The light's breathing is slow (a new level at most
// four times a second, eased between) and shallow (under 5% each way), so it never flashes. The
// amount fades it all in.
#define kDustCells (9.0 * exp2((uDetail - 0.5) * 2.0))      // dust cells down the picture; each may hold one speck
const float kWeaveAcross = 0.0025; // the frame's sway at full weave, in picture heights
const float kWeaveDown = 0.004;
const float kBreathe = 0.045;      // the light's breathing at full weave, each way
const vec3 kSepia = vec3(112.0, 66.0, 20.0) / 255.0;

// From pixi-filters (old-film.frag, Overlay), MIT, Copyright (c) 2013-2025 Mathew Groves, Chad
// Engler. Changed for Thauma: written for all three channels at once.
vec3 overlay(vec3 src, vec3 dst) {
    return mix(2.0 * src * dst, 1.0 - 2.0 * (1.0 - dst) * (1.0 - src), step(0.5, dst));
}

// From pixi-filters (old-film.frag, its vignetting), MIT, Copyright (c) 2013-2025 Mathew Groves,
// Chad Engler. Changed for Thauma: takes the point from the middle in picture heights.
float vignetting(vec2 p, float size, float alpha, float blur) {
    const float kRoot2 = 1.414213;
    float outer = kRoot2 - size * kRoot2;
    float darker = clamp((outer - length(p / uAspect) * kRoot2) / (0.00001 + blur * kRoot2), 0.0, 1.0);
    return darker + (1.0 - darker) * (1.0 - alpha);
}

// One frame's dust at `p` (picture heights from the middle): 1 where a speck covers it, and
// whether the speck is light (dust on the negative prints white) or dark (dirt on the print).
vec2 dust(vec2 p, float frame, float wear) {
    vec2 cell = floor(p * kDustCells);
    ivec2 c = ivec2(cell) + ivec2(64, 64);
    uint salt = mixBits(uint(mod(frame, kDamageWrap)) + 0x51u);
    if (cellRandom(c, salt) >= 0.6 * wear) return vec2(0.0);
    vec2 at = (cell + 0.2 + 0.6 * vec2(cellRandom(c, salt + 1u), cellRandom(c, salt + 2u))) / kDustCells;
    float px = 1.0 / (1080.0 * uPixelScale);  // one pixel, in picture heights
    float shape = cellRandom(c, salt + 3u);
    float d;
    float size;
    if (shape < 0.2) {  // a hair: a short bent line
        float a = kTurn * cellRandom(c, salt + 4u);
        vec2 along = vec2(cos(a), sin(a));
        vec2 rel = p - at;
        float t = clamp(dot(rel, along), -0.025, 0.025);
        vec2 bend = vec2(-along.y, along.x) * 0.25 * (t * t / 0.025);
        d = length(rel - along * t - bend);
        size = max(0.7 * uPixelScale, 0.6) * px;
    } else {  // a speck
        d = length(p - at);
        size = max(mix(0.8, 3.5, shape * shape) * uPixelScale, 0.6) * px;
    }
    float cover = 1.0 - smoothstep(size - 0.5 * px, size + 0.5 * px, d);
    return vec2(cover, step(0.7, cellRandom(c, salt + 5u)));
}

// Scratch `k` (0 to 4) at `p`: each lives a while, appears and fades, wanders a little across and
// breaks up along its length. Returns its cover and whether it is light.
vec2 scratch(int k, vec2 p, float frame, float wear) {
    const float kLives[5] = float[5](16.0, 24.0, 40.0, 30.0, 20.0);  // frames; each divides kDamageWrap
    float life = kLives[k];
    float t = (frame + 7.0 * float(k)) / life;
    float n = floor(t);
    float lives = kDamageWrap / life;
    uint salt = 0x7a3u + uint(k) * 31u;
    if (stepRandom(n, lives, 0, salt) >= 0.85 * wear) return vec2(0.0);
    float f = t - n;
    float shown = smoothstep(0.0, 0.15, f) * smoothstep(1.0, 0.85, f);
    float x = (stepRandom(n, lives, 1, salt) - 0.5) * 0.9 * uAspect;
    x += 0.012 * (clockNoise(frame / 8.0, kDamageWrap / 8.0, 2 + k, salt) - 0.5);
    float px = 1.0 / (1080.0 * uPixelScale);
    float width = max(mix(0.6, 2.2, stepRandom(n, lives, 2, salt)) * uPixelScale, 0.7) * px;
    float cover = 1.0 - smoothstep(width - 0.5 * px, width + 0.5 * px, abs(p.x - x));
    float whole = smoothstep(0.3, 0.45, softNoise(vec2(p.y * 6.0, 3.0 * float(k)) + 17.0 * stepRandom(n, lives, 3, salt), salt));
    return vec2(cover * shown * whole, step(0.35, stepRandom(n, lives, 4, salt)));
}

// Stains in the emulsion at `p`, 0..1: soft blotches that drift from one shape to the next over
// two seconds of film (48 frames, which divides kDamageWrap).
float stains(vec2 p, float frame) {
    float t = frame / 48.0;
    float n = floor(t);
    float f = smoothstep(0.0, 1.0, t - n);
    const float kKnots = kDamageWrap / 48.0;
    vec2 a = 40.0 * vec2(stepRandom(n, kKnots, 0, 0x5du), stepRandom(n, kKnots, 1, 0x5du));
    vec2 b = 40.0 * vec2(stepRandom(n + 1.0, kKnots, 0, 0x5du), stepRandom(n + 1.0, kKnots, 1, 0x5du));
    float blot = mix(softNoise(p * 3.5 + a, 0x5eu), softNoise(p * 3.5 + b, 0x5eu), f);
    return smoothstep(0.55, 0.85, blot);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float wear = uKnob.x, weave = uKnob.y, fade = uKnob.z;
    float frame = uPhase;

    // The gate: the frame sways a little, shown larger so its edge stays out of sight.
    vec2 sway = vec2(kWeaveAcross * (2.0 * clockNoise(frame / 3.0, kDamageWrap / 3.0, 0, 0x11u) - 1.0),
                     kWeaveDown * (2.0 * clockNoise(frame / 2.0, kDamageWrap / 2.0, 1, 0x11u) - 1.0));
    float grow = 1.0 + 2.2 * weave * kWeaveDown / 0.5;
    vec2 p = toPlane(uv) / grow + weave * sway;
    vec3 c = texture(uPicture, toUV(p)).rgb;

    // The print fades: colour to brown, blacks lift and whites dim, a dim edge and a bright middle.
    vec3 s = toScreen(c);
    float grey = (s.r + s.g + s.b) / 3.0;
    s = mix(s, overlay(kSepia, vec3(grey)), fade);
    s = mix(s, 0.07 + 0.83 * s, fade);
    s *= vignetting(toPlane(uv), 0.3, 0.75 * fade, 0.45);
    // From film_noise (libretro glsl-shaders, its hotspot), public domain, by hunterk. Changed for
    // Thauma: measured from the middle and as strong as the fade.
    s += 0.07 * fade * (1.0 - smoothstep(0.0, 0.6, length(toPlane(uv))));

    // Dust and scratches, on the film, so they sway with it. This frame's dust fades into the next.
    float at = floor(frame);
    float into = frame - at;
    vec2 d0 = dust(p, at, wear), d1 = dust(p, at + 1.0, wear);
    float lightMarks = mix(d0.x * d0.y, d1.x * d1.y, into);
    float darkMarks = mix(d0.x * (1.0 - d0.y), d1.x * (1.0 - d1.y), into);
    for (int k = 0; k < 5; ++k) {
        vec2 sc = scratch(k, p, frame, wear);
        lightMarks = max(lightMarks, sc.x * sc.y);
        darkMarks = max(darkMarks, sc.x * (1.0 - sc.y));
    }
    s *= 1.0 - 0.2 * wear * stains(p, frame);
    s = mix(s, 0.1 * s, 0.9 * darkMarks);
    s = mix(s, 1.0 - 0.15 * (1.0 - s), 0.8 * lightMarks);

    // Knob 6 Light Leak (effect upgrades train G, 13 Nov 2026): a warm bloom of light leaking in
    // from one edge of the frame, the left edge to the left of the middle and the right edge to the
    // right, stronger toward the ends; none in the middle. It flickers a little with the projector's
    // own breathing noise. Added in screen values, so it washes the print rather than burning it.
    if (abs(uKnob2.x - 0.5) > 1e-4) {
        float strength = abs(uKnob2.x - 0.5) * 2.0;
        float edgeX = uKnob2.x < 0.5 ? -0.5 * uAspect : 0.5 * uAspect;
        float away = abs(toPlane(uv).x - edgeX) / (0.55 * uAspect);
        float leak = exp(-away * away * 3.0) * (0.85 + 0.15 * (2.0 * clockNoise(frame / 5.0, kDamageWrap / 5.0, 3, 0x11u) - 1.0));
        s += vec3(1.0, 0.55, 0.22) * 0.7 * strength * leak;
    }
    // The projector's light breathes, slowly.
    float breathe = 1.0 + kBreathe * weave * (2.0 * clockNoise(frame / 6.0, kDamageWrap / 6.0, 2, 0x11u) - 1.0);
    return fadeIn(base, fromScreen(s) * breathe, uAmount);
}

// Flinch: the whole finished picture flinches in time. A hit knocks it away and it springs back
// with a small overshoot and a short tremor, smeared a little along the jolt. Its left and right
// halves can stamp in turn, like a pair of feet. Brightness never changes, only position.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A jump: uKnob.x, a twitch to a hard throw, 12% of the height.
// Knob B cue: uChoice.y, bob on every beat (the start), hits every beat, 2 beats, bar, 2 bars or
// 4 bars, a long-short knock, or hand (jump pushes the picture itself).
// Knob C settle: uKnob.z, one dead thud to a springy bounce with a tremor (never over 2.5 swings
// a second).
// Knob D split: uKnob.w, the whole frame as one, to the halves stamping in turn.
// The fifth control, Aim: uDetail, thrown straight down, on a slant, or sideways.
// Knob 6 smear: uKnob2.x, crisp to a long smear along every throw.
// 1 read a pixel, 4 with smear. Follows the bar.
// Thauma's own maths.

float gFlFs, gFlTd, gFlHmax;

float flSpring(float tau) {
    if (tau < 0.0) return 0.0;
    return (1.0 - exp(-tau / 0.03)) * exp(-tau / gFlTd) * cos(kTurn * gFlFs * tau) / gFlHmax;
}

// The push at tbt beats (the jolt before Aim and size).
float flPush(float tbt) {
    int cue = clamp(uChoice.y, 0, 7);
    float beatSec = 0.25 * uBarSeconds;
    if (cue == 7) return uKnob.x;
    if (cue == 0) {
        float per = beatSec < 0.4 ? 2.0 : 1.0;
        // An even bob, with a small knock on each beat that comes to rest as settle says.
        return 0.5 * cos(kTurn * (tbt / per + 0.125)) + 0.35 * flSpring(fract(tbt / per) * per * beatSec);
    }
    float x = 0.0;
    if (cue == 6) {
        bool both = 1.5 * beatSec >= 0.45;
        float bar = floor(tbt / 4.0) * 4.0;
        for (int i = 0; i < 4; ++i) {
            float b = bar - 4.0 * float(i / 2);
            bool shortOne = (i & 1) == 0;
            if (shortOne && !both) continue;
            float t = shortOne ? b + 2.5 : b;
            x += (shortOne ? 0.6 : 1.0) * flSpring((tbt - t) * beatSec);
        }
        return x;
    }
    float Ph = cue == 1 ? 1.0 : cue == 2 ? 2.0 : cue == 3 ? 4.0 : cue == 4 ? 8.0 : 16.0;
    while (Ph * beatSec < 0.45 && Ph < 64.0) Ph *= 2.0;
    float last = floor(tbt / Ph) * Ph;
    for (int i = 0; i < 4; ++i) x += flSpring((tbt - (last - float(i) * Ph)) * beatSec);
    return x;
}

vec2 flD(float tbt, vec2 aim) {
    float x = flPush(tbt);
    float size = uChoice.y == 7 ? 0.12 : 0.12 * pow(uKnob.x, 1.5);
    return size * x * aim;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float beatSec = 0.25 * uBarSeconds;
    float tbt = (uBarCount + uBarPhase) * 4.0;
    // (2) The spring.
    gFlFs = mix(1.6, 2.5, uKnob.z);
    gFlTd = mix(0.06, 0.35, uKnob.z);
    gFlHmax = 1e-4;
    for (int i = 1; i <= 8; ++i) {
        float tau = 0.02 * float(i);
        gFlHmax = max(gFlHmax, (1.0 - exp(-tau / 0.03)) * exp(-tau / gFlTd) * cos(kTurn * gFlFs * tau));
    }
    // (3) Aim; (4) split: the right half runs late.
    // A full circle since Athron's test notes (15 Nov 2026): the middle throws on a slant as before, a
    // quarter of the knob is a quarter turn (a quarter circle before; look format 19 moves old looks).
    float aimAt = 0.25 * kHalfTurn + kTurn * (uDetail - 0.5);
    vec2 aim = vec2(sin(aimAt), -cos(aimAt));
    float lateB = 0.5 * uKnob.w;
    float side = smoothstep(-0.03, 0.03, p.x);
    vec2 D = mix(flD(tbt, aim), flD(tbt - lateB, aim), side);
    // (5) Smear along the jolt.
    vec3 col;
    // The trail of the last 0.15 s of movement, so the smear lingers through the tremor.
    float dtB = 0.15 / max(beatSec, 1e-3);
    vec2 Dp = mix(flD(tbt - dtB, aim), flD(tbt - lateB - dtB, aim), side);
    vec2 v = D - Dp;
    float sl = uKnob2.x * length(v) * 1.5;
    if (sl > 0.0005) {
        vec2 dir = normalize(v);
        col = vec3(0.0);
        for (int i = 0; i < 4; ++i) col += mirrored(toUV((p - D + dir * sl * (float(i) / 3.0 - 0.5)) * 0.99)) / 4.0;
    } else {
        col = mirrored(toUV((p - D) * 0.99));
    }
    return fadeIn(base, col, a);
}

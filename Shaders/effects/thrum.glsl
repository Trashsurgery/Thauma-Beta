// Thrum: the picture is stretched on a drumskin and struck on every downbeat. The skin vibrates
// in one of its natural figures: lobes swinging in and out with still lines between them
// (diameters and rings on a drum, crossing curves on a plate, rings on a speaker cone). The
// vibration is too fast to see, so what shows is where the skin lingers, the two ends of its
// swing: each lobe shows the picture twice, two crisp ghosts, while the still lines stay razor
// sharp. Each strike rings down, then the next bar strikes a new figure. Brightness and colour never change.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A figure: uKnob.x, the whole skin breathing, to many lobes cut by fine still lines
// (neighbouring figures cross-fade as it turns).
// Knob B buzz: uKnob.y, a faint 6 px shiver to ghosts about 240 px each way.
// Knob C ring: uKnob.z, a dead thud to still ringing at the next strike.
// Knob D sway: uKnob.w, no slow sway to neighbouring lobes rocking strongly against each other.
// The fifth control, Still: uDetail, hairline still lines to broad sharp bands.
// Knob 6 form: uChoice2.x, speaker cone, drum, or square plate.
// 3 reads a pixel (the two ends of the swing). Follows the bar.
// Thauma's own maths.

const int kThrumOrder[16] = int[16](0, 2, 1, 3, 1, 0, 3, 2, 0, 3, 1, 2, 3, 0, 2, 1);
const int kThrumDrumM[16] = int[16](0, 1, 2, 0, 3, 1, 4, 2, 0, 5, 3, 6, 1, 4, 2, 0);
const float kThrumDrumJ[16] = float[16](2.4048, 3.8317, 5.1356, 5.5201, 6.3802, 7.0156, 7.5883, 8.4172,
                                        8.6537, 8.7715, 9.7610, 9.9361, 10.1735, 11.0647, 11.6198, 11.7915);
const float kThrumJmax[7] = float[7](1.0, 0.5819, 0.4865, 0.4344, 0.3997, 0.3746, 0.3532);
const int kThrumPlateM[16] = int[16](0, 0, 1, 0, 1, 2, 0, 1, 2, 3, 2, 1, 4, 3, 2, 5);
const int kThrumPlateN[16] = int[16](1, 2, 2, 3, 3, 3, 4, 4, 4, 4, 5, 6, 5, 6, 7, 6);

// The figure's shape psi (-1..1) and its slope g, for figure idx of the form.
vec3 thrumShape(int form, int idx, float theta0, float sigma, vec2 uv, vec2 p, float rho, float theta) {
    vec2 rhat = p / max(rho, 1e-4), that = vec2(-rhat.y, rhat.x);
    if (form == 1) {
        float R = 0.5 * sqrt(uAspect * uAspect + 1.0);
        if (rho >= R) return vec3(0.0);
        int m = kThrumDrumM[idx];
        float j = kThrumDrumJ[idx];
        float x = j * rho / R;
        float J = 0.0, Jd = 0.0;
        for (int i = 0; i < 16; ++i) {
            float tau = kHalfTurn * (float(i) + 0.5) / 16.0;
            float a = float(m) * tau - x * sin(tau);
            J += cos(a); Jd += sin(tau) * sin(a);
        }
        J /= 16.0; Jd /= 16.0;
        float c = cos(float(m) * (theta - theta0)), s = sin(float(m) * (theta - theta0));
        float jm = kThrumJmax[m];
        float psi = J * c / jm;
        float gr = (j / R) * Jd * c / jm;
        float gt = -float(m) * J * s / (jm * max(rho, 1e-4));
        return vec3(psi, (gr * rhat + gt * that) / (j / R));
    }
    if (form == 2) {
        float m = float(kThrumPlateM[idx]), n = float(kThrumPlateN[idx]);
        float X = 2.0 * uv.x - 1.0, Y = 2.0 * uv.y - 1.0;
        float pi = kHalfTurn;
        float psi = 0.5 * (cos(m * pi * X) * cos(n * pi * Y) + sigma * cos(n * pi * X) * cos(m * pi * Y));
        float dX = 0.5 * (-m * pi * sin(m * pi * X) * cos(n * pi * Y) - sigma * n * pi * sin(n * pi * X) * cos(m * pi * Y));
        float dY = 0.5 * (-n * pi * cos(m * pi * X) * sin(n * pi * Y) - sigma * m * pi * cos(n * pi * X) * sin(m * pi * Y));
        vec2 grad = vec2(dX * 2.0 / uAspect, dY * 2.0);
        return vec3(psi, grad / (kTurn * sqrt(m * m + n * n) / sqrt(uAspect)));
    }
    float nb = float(1 + idx / 2);
    float br = 0.15 + 0.05 * float(idx);
    float rock = (idx & 1) == 1 ? 0.35 : 0.0;
    float rc = rho / 0.5;
    float t = clamp((rc - 0.8) / 0.2, 0.0, 1.0);
    float edge = 1.0 - t * t * (3.0 - 2.0 * t);
    float edgeD = -6.0 * t * (1.0 - t) / 0.2;
    float f = (1.0 - br) + br * cos(kHalfTurn * nb * rc) + rock * rc * cos(theta - theta0);
    float fD = -br * kHalfTurn * nb * sin(kHalfTurn * nb * rc) + rock * cos(theta - theta0);
    float psi = edge * f / (1.0 + rock);
    float gr = 2.0 * (edgeD * f + edge * fD) / (1.0 + rock);
    float gt = -edge * rock * rc * sin(theta - theta0) / ((1.0 + rock) * max(rho, 1e-4));
    return vec3(psi, (gr * rhat + gt * that) / (kTurn * nb));
}

// The swing for strike n: the cross-faded figure, the still bands, then its direction.
vec2 thrumSwing(int n, int form, vec2 uv, vec2 p, float rho, float theta) {
    float wf = 12.0 * uKnob.x;
    int w0 = int(min(floor(wf), 11.0));
    float xf = smoothstep(0.35, 0.65, wf - float(w0));
    float theta0 = kTurn * cellRandom(ivec2(n, 7), 0x7468u);
    float sigma = cellRandom(ivec2(n, 3), 0x7468u) < 0.5 ? -1.0 : 1.0;
    int ia = w0 + kThrumOrder[n & 15];
    vec3 sh = thrumShape(form, ia, theta0, sigma, uv, p, rho, theta);
    if (xf > 0.0) sh = mix(sh, thrumShape(form, ia + 1, theta0, sigma, uv, p, rho, theta), xf);
    float psi = sh.x;
    vec2 g = sh.yz;
    float wb = 0.7 * uDetail;
    if (wb > 0.0) psi *= smoothstep(0.5 * wb, wb, abs(psi));
    vec2 Z = psi * p / max(rho, 0.15);
    vec2 T = 2.0 * psi * g;
    T *= min(1.0, abs(psi) / max(length(T), 1e-5));
    return 0.75 * Z + 0.25 * T;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    vec2 p = toPlane(uv);
    float rho = length(p), theta = atan(p.y, p.x);
    int form = clamp(uChoice2.x, 0, 2);
    // (1) Strikes on the bar, every other bar above 200 beats a minute.
    float bar = uBarSeconds > 0.05 ? uBarSeconds : 2.0;
    int n, prev;
    float tS, P;
    if (bar >= 1.2) {
        n = int(uBarCount) & 15; tS = uBarPhase * bar; P = bar; prev = (n - 1) & 15;
    } else {
        n = (int(uBarCount) >> 1) & 7; tS = (float(int(uBarCount) & 1) + uBarPhase) * bar; P = 2.0 * bar; prev = (n - 1) & 7;
    }
    // (6) Swing size over time.
    float buzz = uKnob.y;
    float U = 0.006 + 0.22 * pow(buzz, 1.2);  // strong enough to read at a glance (first look, 13 Nov)
    float tau = bar * mix(0.05, 2.0, uKnob.z * uKnob.z);
    // Between strikes the skin keeps a low hum (more with ring), so the ghosts never quite close;
    // each strike's hum shape takes over from the last one over the first 0.15 s, never in a jump.
    float hum = 0.3 + 0.4 * uKnob.z, xf = smoothstep(0.0, 0.15, tS);
    float Enew = max((1.0 - exp(-tS / 0.04)) * exp(-tS / tau), hum * xf);
    vec2 D = U * Enew * thrumSwing(n, form, uv, p, rho, theta);
    if (tS < 0.15) {
        float Eold = max(exp(-(P + tS) / tau), hum) * (1.0 - xf);
        D += U * Eold * thrumSwing(prev, form, uv, p, rho, theta);
    }
    float nSw = 4.0;
    for (int i = 0; i < 2; ++i) if (nSw > 1.0 && nSw / bar > 2.0 - 1.2 * buzz) nSw *= 0.5;
    float sw = uKnob.w * sin(kTurn * fract(nSw * uBarPhase));
    // (7) What the eye keeps: the skin spends most of each swing near its two ends, so the picture
    // at both ends, laid half and half. Every lobe shows as two crisp ghosts; the still lines,
    // where both ends meet, stay single and sharp.
    if (1.5 * length(D) < 0.0002) return base;
    vec3 sum = 0.5 * mirrored(toUV(p + D * (1.0 + sw))) + 0.5 * mirrored(toUV(p + D * (sw - 1.0)));
    return fadeIn(base, sum, a);
}

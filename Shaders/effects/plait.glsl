// Plait: the picture cut into three to eight upright ribbons that swing toward each other in
// S-bends and lie over and under where they meet, with soft shadows under the top strand. Pushed
// further they truly cross and swap places like plaited hair, so strips of the picture turn up in
// new places, and the braid can be drawn slowly down the screen (or on the bar, a crossing landing
// on each downbeat) while the picture itself stays still and slides through it.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A strands: uKnob.x, three wide ribbons to eight narrow ones. Between two counts a new
// strand grows from nothing at the edge while the others narrow to make room, so the count slides
// (15 Nov 2026, Athron's test notes; it used to cross-fade two counts). In a true plait the
// strands' places depend on their count, so there the first third of the way still cross-fades
// into the braid with the new strand, which then grows.
// Knob B length: uKnob.y, a crossing every tenth of the screen to one gentle crossing per screen.
// Knob C pull: uKnob.z, runs the clock uPhase: how fast the braid is drawn down (on the bar, a
// crossing every 4, 2 or 1 bars).
// Knob D lean: uKnob.w, slight sway, deep overlapping S-bends, a true plait above two thirds.
// The fifth control, Shadow: uDetail, no shade to near-black gaps and cast shadows.
// Knob 6 gap: uKnob2.x, ribbons edge to edge to thin cords over the plain picture.
// Knob 7 way: uChoice2.y, upright or level (braided in rows).
// Knob 8 sync: uChoice2.z, free on pull's clock, or on the bar (the start): a crossing lands on a
// downbeat.
// Every row is covered by the same share at every moment, so moving gaps never pump the light.
// Usually 2 to 3 reads a pixel, at most 9.
// Thauma's own maths.

float gPlLam, gPlAs, gPlM, gPlSd, gPlU, gPlEw, gPlWpx, gPlTN, gPlLh;
float gPlGrow = 1.0;  // the last strand's width, 0 (not there yet) to 1 (as wide as the others)
float gPlX, gPlYd;
vec2 gPlUV;
vec3 gPlBase;

// Across the braid of N strands (slot units, 0..N) and back, with the last slot gPlGrow wide.
float plaitSlotAt(float x, int N) {
    float last = float(N - 1), xs = x * (last + gPlGrow);
    return xs < last ? xs : last + (xs - last) / max(gPlGrow, 1e-4);
}
float plaitXAt(float u, int N) {
    float last = float(N - 1);
    return (u < last ? u : last + (u - last) * gPlGrow) / (last + gPlGrow);
}

vec3 plaitRead(float x) {
    x = clamp(x, 0.0, 1.0);
    return uChoice2.y == 1 ? texture(uPicture, vec2(gPlUV.x, 1.0 - x)).rgb : texture(uPicture, vec2(x, gPlUV.y)).rgb;
}

float plaitHome(int s, int g, int N) {
    int q = ((s - g) & 1) == 0 ? s : 2 * N - 1 - s;
    int p0 = ((q - g) % (2 * N) + 2 * N) % (2 * N);
    return float(p0 < N ? p0 : 2 * N - 1 - p0);
}

// One braid of N strands, sway (cross false) or a true plait (cross true).
vec3 plaitBraid(int N, bool cross) {
    float u = plaitSlotAt(gPlX, N);
    int k = clamp(int(floor(u)), 0, N - 1);
    float z = gPlYd / gPlLh - mod(gPlTN, float(2 * N));
    float gf = floor(z);
    float f = z - gf;
    int g = int(gf);
    int j = -1;
    if (((k - g) & 1) == 0 && k <= N - 2) j = k;
    else if (((k - g) & 1) == 1 && k >= 1) j = k - 1;
    float cT, hwT, vT, hT, cB = 0.0, hwB = 0.0, vB = 0.0, hB = 0.0;
    bool pair = j >= 0;
    if (!pair) {
        cT = float(k) + 0.5; vT = 0.0; hwT = gPlU / 4.0;
        hT = cross ? plaitHome(k, g, N) : float(k);
    } else {
        float cL, cR, vL, hL, hR;
        // A pair with the growing strand sways only as far as it has grown, so with none grown the
        // strand beside it hangs straight, as the last strand of the braid without it does.
        float grown = j + 1 == N - 1 ? gPlGrow : 1.0;
        if (!cross) {
            float As = gPlAs * grown;
            float B = 0.5 - 0.5 * cos(kTurn * f);
            cL = float(j) + 0.5 + As * B; cR = float(j) + 1.5 - As * B;
            vL = As * kHalfTurn * sin(kTurn * f);
            hL = float(j); hR = float(j + 1);
        } else {
            float Sf = f * f * (3.0 - 2.0 * f);
            cL = float(j) + 0.5 + Sf; cR = float(j) + 1.5 - Sf;
            vL = 6.0 * f * (1.0 - f);
            hL = plaitHome(j, g, N); hR = plaitHome(j + 1, g, N);
        }
        float hw = max(gPlU / 4.0, (gPlU - abs(cR - cL)) / 2.0);
        if (!cross) hw = mix(gPlU / 4.0, hw, grown);
        bool leftTop = !cross || (g & 1) == 0;
        cT = leftTop ? cL : cR; vT = leftTop ? vL : -vL; hT = leftTop ? hL : hR;
        cB = leftTop ? cR : cL; vB = leftTop ? -vL : vL; hB = leftTop ? hR : hL;
        hwT = hw; hwB = hw;
    }
    float slotPx = gPlWpx / (float(N - 1) + gPlGrow) * (k == N - 1 ? gPlGrow : 1.0);
    float rT = clamp((u - cT) / hwT, -1.0, 1.0);
    float covT = clamp((hwT - abs(u - cT)) * slotPx / gPlEw + 0.5, 0.0, 1.0);
    float twT = 1.0 + 0.3 * gPlLam * clamp(vT / 1.5, -1.0, 1.0) * rT;
    vec3 col = vec3(0.0);
    if (covT > 0.0) col += covT * plaitRead(plaitXAt(hT + 0.5 + 0.5 * rT, N)) * twT;
    if (covT < 1.0) {
        vec3 gapC = gPlBase * (1.0 - 0.9 * gPlSd);
        vec3 under = gapC;
        if (pair) {
            float covB = clamp((hwB - abs(u - cB)) * slotPx / gPlEw + 0.5, 0.0, 1.0);
            float dOut = abs(u - cT) - hwT;
            float sh = 1.0 - 0.55 * gPlSd * (1.0 - smoothstep(0.0, 0.15, dOut));
            if (covB > 0.0) {
                float rB = clamp((u - cB) / hwB, -1.0, 1.0);
                float twB = 1.0 + 0.3 * gPlLam * clamp(vB / 1.5, -1.0, 1.0) * rB;
                under = covB * plaitRead(plaitXAt(hB + 0.5 + 0.5 * rB, N)) * twB * sh + (1.0 - covB) * gapC;
            }
        }
        col += (1.0 - covT) * under;
    }
    return col;
}

vec3 plaitAt(int N) {
    vec3 sway = gPlM < 1.0 ? plaitBraid(N, false) : vec3(0.0);
    vec3 cross = gPlM > 0.0 ? plaitBraid(N, true) : vec3(0.0);
    return mix(sway, cross, gPlM);
}

// N full strands and a new one grown `grow` of the way (0..1) at the far edge. The sway reads the
// same as N strands with none grown; the true plait cross-fades into the grown braid over the first
// third, since its strands sit in other places with one more.
vec3 plaitGrowing(int N, float grow) {
    if (grow <= 0.0) return plaitAt(N);
    vec3 sway = vec3(0.0), cross = vec3(0.0);
    gPlGrow = grow;
    if (gPlM < 1.0) sway = plaitBraid(N + 1, false);
    if (gPlM > 0.0) cross = plaitBraid(N + 1, true);
    gPlGrow = 1.0;
    float into = smoothstep(0.0, 0.35, grow);
    if (gPlM > 0.0 && into < 1.0) cross = mix(plaitBraid(N, true), cross, into);
    return mix(sway, cross, gPlM);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base;
    // Amount is a straight mix of the full effect, so it fades in evenly (the self-check's fades-in).
    float fa = a;
    a = 1.0;
    gPlUV = uv; gPlBase = base;
    ivec2 sz = textureSize(uPicture, 0);
    // (0) Way.
    bool level = uChoice2.y == 1;
    gPlX = level ? 1.0 - uv.y : uv.x;
    gPlYd = level ? uv.x * uAspect : 1.0 - uv.y;
    gPlWpx = float(level ? sz.y : sz.x);
    // (1) Strengths.
    float e = uKnob.w * fadeShare(a, 0.35);
    gPlLam = min(e / 0.62, 1.0);
    gPlAs = 0.5 * gPlLam;
    gPlM = smoothstep(0.62, 0.74, e);
    gPlSd = a * uDetail;
    float gam = 0.015 + 0.105 * gPlLam;
    gPlU = (2.0 - 2.0 * gam) * mix(1.0, 0.3, uKnob2.x);
    gPlEw = max(1.0, mix(5.0, 1.5, gPlLam) * uPixelScale);
    // (3) Layers: free on the clock, or a crossing landing on each downbeat.
    gPlLh = 0.1 * pow(10.0, uKnob.y);
    if (uChoice2.z == 1) {
        float Nb = uKnob.z < 0.34 ? 4.0 : (uKnob.z < 0.67 ? 2.0 : 1.0);
        while (Nb * uBarSeconds < 1.5 && Nb < 16.0) Nb *= 2.0;
        float x = (uBarCount + uBarPhase) / Nb;
        gPlTN = floor(x) + smoothstep(0.15, 0.85, fract(x));
    } else {
        gPlTN = 1680.0 * uPhase;
    }
    // (2) Count: the next strand grows in at the edge.
    float Nf = 3.0 + 5.0 * uKnob.x;
    int N0 = int(floor(Nf));
    vec3 col = plaitGrowing(N0, N0 >= 8 ? 0.0 : fract(Nf));
    return fadeIn(base, col, fa);
}

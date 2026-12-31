// Hinge: the brighter parts of the picture are cut out as one to three layers of card, on level
// rows of hinges. Row after row the cards fold up toward you and fall back, squashed by
// perspective as they tip, with a dark grey hole in the page where each card lay and a shadow
// cast down and to the right. The nods walk up the frame on the beats, and as the cards stand the
// page tilts back like a pop-up book.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A cuts: uChoice.x, 1, 2 or 3 layers, or 2 layers cut from the dark tones.
// Knob B lift: uKnob.y, a hair (1.5 degrees) to 170 degrees, the page tilting back up to 8 degrees.
//   Past 90 degrees the cards fold right over toward you and show their plain backs (Athron's test
//   notes, 15 Nov 2026; the old 70 degrees is at 0.55 of the knob, look format 19 moves old looks).
// Knob C nods: uChoice.z, each row nods every 8, 4, 2 or 1 bars (at least 1.5 s a cycle).
// Knob D shadow: uKnob.w, none to long, deep drop shadows (since 15 Nov 2026 longer and deeper at the
//   top: the old top is at 0.625 of the knob).
// The fifth control, Stand: uDetail, only the brightest highlights stand, to nearly everything.
// Knob 6 wave: uChoice2.x, rows nod together, climb the frame a beat apart, or scatter.
// 4 to 10 reads a pixel. Follows the bar.
// Thauma's own maths.

const float kHgF = 2.0;
int gHgN;
bool gHgDark;
float gHgLo, gHgU, gHgTU, gHgHu, gHgLift;
bool gHgOver;  // can a card fold past standing (lift past 90 degrees)?
const float kHgMostLift = 168.5;  // degrees past the hair at the knob's top (68.5 before 15 Nov 2026)
const float kHgOldLift = 0.5487743;  // the knob's place for the old top: (68.5 / 168.5) ^ (2 / 3)
const vec3 kHgBack = vec3(0.82, 0.8, 0.76);  // a card's plain back

float hgKey(vec3 c) { float k = pow(max(lum(c), 0.0), 1.0 / 3.0); return gHgDark ? 1.0 - k : k; }
float hgS(float x, float t) { return smoothstep(t - 0.04, t + 0.04, x); }
float hgLevel(int k) { return k >= gHgN ? 2.0 : gHgLo + (0.95 - gHgLo) * float(k) / float(gHgN); }
float hgCover(vec3 c, int k) { float x = hgKey(c); return hgS(x, hgLevel(k)) * (1.0 - hgS(x, hgLevel(k + 1))); }
float hgCyc(float x) { return 0.5 - 0.5 * cos(kHalfTurn * clamp(x, 0.0, 1.0)); }

// The cam for a band: 0 lying flat, 1 standing (with the clack and the rebound).
float hgCam(int j, int k) {
    float o = 0.0;
    if (uChoice2.x == 1) o = mod(float(j + 2 * k), gHgU);
    else if (uChoice2.x == 2) o = floor(cellRandom(ivec2(j, k), 0x4801u) * gHgU);
    float tau = mod(gHgTU - o, gHgU);
    if (tau < 0.8) return hgCyc(tau / 0.8);
    if (tau < gHgHu) return 1.0 + 0.06 * sin(kHalfTurn * min((tau - 0.8) / 0.1, 1.0));
    if (tau < gHgHu + 0.8) return 1.0 - hgCyc((tau - gHgHu) / 0.8);
    return 0.04 * sin(kHalfTurn * min((tau - gHgHu - 0.8) / 0.1, 1.0));
}
float hgPhi(float cam) { return radians(1.5 + kHgMostLift * pow(gHgLift, 1.5)) * cam; }

vec2 hgOff(int k) { float h = 1.0 / float(k == 0 ? 4 : k == 1 ? 3 : 5); return vec2(h, (k == 0 ? 0.0 : k == 1 ? 0.37 : 0.71) * h); }

// Does the lifted card of layer k hinged on row jf cover the page point q (plane units)? Returns its
// cover; z is how far the point on the card stands off the page. A card standing short of 90 degrees
// lies over the page above its hinge, one folded past it over the page below.
float hgCardRow(vec2 q, int k, float jf, out vec3 c, out float phi, out float z) {
    vec2 ho = hgOff(k);
    float yy = q.y + 0.5;
    float yh = ho.y + jf * ho.x;
    phi = hgPhi(hgCam(int(jf), k));
    float Ds = yy - yh;
    float Dc = Ds / (cos(phi) + Ds * sin(phi) / kHgF);
    c = vec3(0.0);
    z = 0.0;
    if (Dc < 0.0 || Dc >= ho.x || Ds * cos(phi) < 0.0) return 0.0;
    z = Dc * sin(phi);
    float X = q.x * (1.0 - z / kHgF);
    c = mirrored(toUV(vec2(X, yh + Dc - 0.5)));
    return hgCover(c, k);
}
float hgCardAt(vec2 q, int k, out vec3 c, out float phi) {
    vec2 ho = hgOff(k);
    float jf = floor((q.y + 0.5 - ho.y) / ho.x);
    float z;
    float cv = hgCardRow(q, k, jf, c, phi, z);
    if (gHgOver) {
        // The row above may have folded right over onto this point: the card nearer to you shows.
        vec3 c2; float phi2, z2;
        float cv2 = hgCardRow(q, k, jf + 1.0, c2, phi2, z2);
        if (cv2 > 0.0 && (cv <= 0.0 || z2 > z)) {
            c = c2;
            phi = phi2;
            cv = cv2;
        }
    }
    return cv;
}

vec3 runEffect(vec2 uv) {
    vec3 base0 = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return base0;
    vec2 p = toPlane(uv);
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    int cuts = clamp(uChoice.x, 0, 3);
    gHgN = cuts == 3 ? 2 : cuts + 1;
    gHgDark = cuts == 3;
    gHgLo = mix(0.88, 0.06, uDetail);
    gHgLift = uKnob.y;
    gHgOver = 1.06 * (1.5 + kHgMostLift * pow(gHgLift, 1.5)) > 90.0;  // the clack overshoots by 6%
    // (4) The nod clock, in beat units.
    float beatSec = 0.25 * uBarSeconds;
    float P = exp2(float(3 - clamp(uChoice.z, 0, 3)));
    while (4.0 * P * beatSec < 1.5 && P < 16.0) P *= 2.0;
    float ub = 1.0;
    while (ub * beatSec < 0.5 && ub < 4.0) ub *= 2.0;
    gHgU = 4.0 * P / ub;
    gHgTU = (uBarCount + uBarPhase) * 4.0 / ub;
    gHgHu = max(1.0, floor(gHgU / 2.0 + 0.5));
    // Lift to A: the page tilts back as the cards stand, easing with the nods.
    float tilt = radians(8.0) * pow(min(gHgLift / kHgOldLift, 1.0), 1.5) * clamp(hgCam(0, 0), 0.0, 1.0);  // full at the old top
    float ys = p.y + 0.5;
    float yp = ys / (cos(tilt) - ys * sin(tilt) / kHgF);
    vec2 q = vec2(p.x * (1.0 + yp * sin(tilt) / kHgF), yp - 0.5);
    vec3 base = tilt > 0.0 ? mirrored(toUV(q)) : base0;
    // (6) Holes, cards and shadows, layer by layer, brightest on top.
    vec3 page = base;
    float sh = uKnob.w * 1.6;  // the old top at 0.625 of the knob
    float shMost = 0.85 + 0.1 * clamp((sh - 1.0) / 0.6, 0.0, 1.0);  // the darkest, deeper past the old top
    for (int k = 0; k < 3; ++k) {
        if (k >= gHgN) break;
        vec2 ho = hgOff(k);
        float jf = floor((q.y + 0.5 - ho.y) / ho.x);
        float phiHere = hgPhi(hgCam(int(jf), k));
        float mk = hgCover(base, k);
        if (mk > 0.0 && phiHere > radians(2.0)) page = mix(page, vec3(0.35 * lum(base)), mk * smoothstep(radians(2.0), radians(4.0), phiHere));
        // (7) Shadow: two taps for a penumbra, from the card standing above and to the left.
        if (sh > 0.0) {
            float dark = 0.0;
            for (int t = 0; t < 2; ++t) {
                float spread = t == 0 ? 0.8 : 1.2;
                vec3 cs; float ps;
                vec2 off0 = vec2(1.0, -1.0) * 2.0 * sh * (0.006 + 0.024 * sin(phiHere)) * spread;
                float cv = hgCardAt(q - off0, k, cs, ps);
                dark += 0.5 * cv * min(shMost, 2.0 * sh * (0.15 + 0.5 * abs(sin(ps))));
            }
            page *= 1.0 - dark;
        }
        vec3 cc; float phi;
        float cv = hgCardAt(q, k, cc, phi);
        // Past standing the card shows its plain back (edge-on at 90 degrees, so the change is hidden).
        if (cv > 0.0) page = mix(page, (cos(phi) < 0.0 ? kHgBack * lum(cc) * 0.4 + kHgBack * 0.5 : cc) * (0.8 + 0.2 * abs(cos(phi))), cv);
    }
    return fadeIn(base0, page, a);
}

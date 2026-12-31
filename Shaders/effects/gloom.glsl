// Gloom: light falls off in hard steps away from a near point, and with each darker step the
// colours run out of shades, so the far parts sink into a few flat muddy tones. Nothing moves by
// itself: it is a mood closed and opened by hand (or, with near on follow, a lamp drifting toward
// whatever is lit).
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A falloff: uKnob.x, one band darker at the far edge, to only the near quarter in full colour.
// Knob B steps: uChoice.y, 3, 4, 5, 6, 8, 12 or 16 bands.
// Knob C near: uChoice.z, the light at the bottom middle, the centre, the top, or following the light.
// Knob D crush: uKnob.w, no shades lost, to the darkest bands holding 2 or 3 flat colours.
// The fifth control, Floor: uDetail, the farthest band black, to a picture at 55%.
// Knob 6 rings: uKnob2.x, the bands' shape, a morph through nine (15 Nov 2026, Athron's test
// notes; it picked one of three): round, square (rooms), flat floors, diamond, hexagon, triangle,
// wide oval, spiral, wavy rings, each pure at its own ninth of the knob (an old look's choice opens
// there, look format 19), the distances blended between neighbours so one shape melts into the next.
// The lamp lifts the darks a step less in each band, and every step has a lit lip and a dark
// groove, so the rings read as hard terraces even on a black picture.
// 1 read a pixel, 19 when following the light.
// Thauma's own maths.

vec2 gGlN;
int gGlRings;
float gGlMorph;   // how far toward the next shape, 0..1
float gGlPitch;   // the spiral's step a turn, in screen heights (one band)

float glShape(vec2 d, int shape) {
    if (shape == 1) return max(abs(d.x) / uAspect, abs(d.y));
    if (shape == 2) return abs(d.y);
    if (shape == 3) return abs(d.x) / uAspect + abs(d.y);                                   // diamond
    if (shape == 4) return max(0.8660254 * abs(d.x) + 0.5 * abs(d.y), abs(d.y));             // hexagon
    if (shape == 5) return max(-d.y, max(0.8660254 * d.x + 0.5 * d.y, -0.8660254 * d.x + 0.5 * d.y)) * 1.5;  // triangle
    if (shape == 6) return length(d / vec2(1.8, 1.0));                                        // wide oval
    if (shape == 7) return length(d) + gGlPitch * (atan(d.y, d.x + 1e-12) / kTurn + 0.5);     // spiral
    if (shape == 8) return length(d) * (1.0 + 0.08 * sin(8.0 * atan(d.y, d.x + 1e-12)));      // wavy rings
    return length(d);
}

float glDist(vec2 p) {
    vec2 d = p - gGlN;
    float a = glShape(d, gGlRings);
    return gGlMorph > 0.0 ? mix(a, glShape(d, min(gGlRings + 1, 8)), gGlMorph) : a;
}

// The band's light and shades, in OkLab.
vec3 glBand(vec3 lab, float k, float n, float crush) {
    float s = mix(0.55 * uDetail, 1.0, pow(1.0 - k / max(n - 1.0, 1.0), 2.0));
    float L = s * lab.x;
    float C = s * length(lab.yz);
    float h = atan(lab.z, lab.y);
    float want = min(crush * 10.0, 1.0);
    if (want > 0.0) {
        float e = pow(s, 4.0 * crush);
        float nk = clamp(floor(2.0 + 30.0 * e + 0.5), 2.0, 32.0);
        float hk = clamp(floor(4.0 + 12.0 * e + 0.5), 4.0, 16.0);
        float nc = max(2.0, floor(nk / 4.0));
        float Ls = floor(L * nk + 0.5) / nk;
        float Cs = floor(C / 0.4 * nc + 0.5) / nc * 0.4;
        float hs = floor(h / kTurn * hk + 0.5) / hk * kTurn;
        L = mix(L, Ls, want); C = mix(C, Cs, want); h = mix(h, hs, want);
    }
    return vec3(L, C * cos(h), C * sin(h));
}

// Steps (2) to (6): the bands at distance d (0..1 of the farthest corner's dmax), with their light,
// shades, lamp, lit lips and dark grooves.
vec3 glTerracesAt(vec3 c, float d, float dmax, float px) {
    // (2) Bands, with a one-pixel soft edge.
    int nList[7] = int[7](3, 4, 5, 6, 8, 12, 16);
    float n = float(nList[clamp(uChoice.y, 0, 6)]);
    float fo = uKnob.x;
    float dn = mix(0.75, 0.25, fo);
    float bw = (1.0 - dn) / mix(1.2, n, fo);
    float x = max(d - dn, 0.0) / bw;
    float k = min(floor(x), n - 1.0);
    float edgeW = px / max(bw * dmax, 1e-4);
    float e = k < n - 1.0 ? smoothstep(1.0 - edgeW, 1.0, x - k) : 0.0;
    // (3, 4) Light and shades tied to how dark the band is.
    vec3 lab = linearToLab(max(c, vec3(0.0)));
    vec3 o = glBand(lab, k, n, uKnob.w);
    if (e > 0.0) o = mix(o, glBand(lab, k + 1.0, n, uKnob.w), e);
    vec3 outC = max(labToLinear(o), vec3(0.0));
    // (5) The lamp's own light: each band lifts the dark parts by a fixed step less than the band
    // inside it, so the steps show as terraces even on a black stage; light parts are not lifted.
    float lampAt = pow(max(1.0 - (k + e) / max(n - 1.0, 1.0), 0.0), 1.5);
    vec3 lamp = vec3(1.0, 0.82, 0.62) * 0.035 * lampAt;
    outC += lamp * (1.0 - smoothstep(0.0, 0.25, lum(outC)));
    // (6) Each step is a hard edge: a lit lip on the inner side, a dark groove on the outer side,
    // three pixels each.
    float bandPx = bw * dmax / px;
    float dIn = k < n - 1.0 ? (1.0 - (x - k)) * bandPx : 1e4;
    float dOut = k >= 1.0 ? (x - k) * bandPx : 1e4;
    outC += vec3(1.0, 0.85, 0.7) * 0.05 * (0.4 + 0.6 * lampAt) * (1.0 - smoothstep(0.0, 3.0, dIn));
    outC *= 1.0 - 0.5 * (1.0 - smoothstep(0.0, 3.0, dOut));
    return outC;
}

// The terraces of one pure shape (its own farthest corner).
vec3 glTerraces(vec3 c, vec2 p, int shape, float px) {
    vec2 k0 = vec2(-0.5 * uAspect, -0.5) - gGlN, k1 = vec2(0.5 * uAspect, -0.5) - gGlN;
    vec2 k2 = vec2(-0.5 * uAspect, 0.5) - gGlN, k3 = vec2(0.5 * uAspect, 0.5) - gGlN;
    float dmax = max(max(glShape(k0, shape), glShape(k1, shape)), max(glShape(k2, shape), glShape(k3, shape)));
    return glTerracesAt(c, glShape(p - gGlN, shape) / max(dmax, 1e-4), dmax, px);
}

vec3 runEffect(vec2 uv) {
    vec3 c = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return c;
    vec2 p = toPlane(uv);
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    float shape = clamp(uKnob2.x * 9.0 - 0.5, 0.0, 8.0);
    gGlRings = int(floor(shape));
    gGlMorph = smoothstep(0.0, 1.0, shape - float(gGlRings));
    gGlPitch = 0.0;
    // (1) Distance from near.
    int near = clamp(uChoice.z, 0, 3);
    gGlN = near == 0 ? vec2(0.0, -0.5) : near == 1 ? vec2(0.0) : vec2(0.0, 0.5);
    if (near == 3 && uSlowFilled > 0) {
        // Lift to A: the light's place, a soft centroid of the lit parts now and a second ago.
        vec2 sum = vec2(0.0);
        float wsum = 1e-4;
        int ago = min(8, uSlowFilled - 1);
        for (int j = 0; j < 3; ++j) for (int i = 0; i < 3; ++i) {
            vec2 q = vec2((float(i) + 0.5) / 3.0, (float(j) + 0.5) / 3.0);
            float w = lum(historySlice(uSlow, uSlowSlices, uSlowHead, q, 0)) + lum(historySlice(uSlow, uSlowSlices, uSlowHead, q, ago));
            w = w * w;
            sum += w * toPlane(q);
            wsum += w;
        }
        gGlN = 0.8 * sum / wsum;
    }
    // The spiral steps out exactly one band a turn, so its bands meet at the join. Distances are
    // divided by the farthest corner's, which holds the step itself (corner i: L + step * f), so
    // the step solves step = bw * max(L + step * f): the largest bw * L / (1 - bw * f).
    if (gGlRings == 6 || gGlRings == 7) {
        float fo0 = uKnob.x;
        int nL[7] = int[7](3, 4, 5, 6, 8, 12, 16);
        float nb = float(nL[clamp(uChoice.y, 0, 6)]);
        float bw0 = (1.0 - mix(0.75, 0.25, fo0)) / mix(1.2, nb, fo0);
        float pStep = 0.0;
        for (int i = 0; i < 4; ++i) {
            vec2 dc = vec2((i & 1) == 0 ? -0.5 * uAspect : 0.5 * uAspect, i < 2 ? -0.5 : 0.5) - gGlN;
            float f = atan(dc.y, dc.x) / kTurn + 0.5;
            pStep = max(pStep, bw0 * length(dc) / max(1.0 - bw0 * f, 1e-3));
        }
        gGlPitch = pStep;
    }
    // Toward and away from the spiral (oval to spiral, spiral to wavy rings) its one-band step at the
    // join cannot be blended as a distance without cracking the bands along that ray: there the two
    // shapes' terraces are each drawn whole and their colours blended (19 Nov 2026, reader's find).
    vec3 outC;
    if ((gGlRings == 6 || gGlRings == 7) && gGlMorph > 0.0) {
        outC = mix(glTerraces(c, p, gGlRings, px), glTerraces(c, p, gGlRings + 1, px), gGlMorph);
    } else {
        float dmax = max(max(glDist(vec2(-0.5 * uAspect, -0.5)), glDist(vec2(0.5 * uAspect, -0.5))),
                         max(glDist(vec2(-0.5 * uAspect, 0.5)), glDist(vec2(0.5 * uAspect, 0.5))));
        outC = glTerracesAt(c, glDist(p) / max(dmax, 1e-4), dmax, px);
    }
    return fadeIn(c, outC, a);
}

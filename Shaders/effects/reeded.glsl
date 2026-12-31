// Reeded (ribbed glass): the picture seen through glass pressed into narrow ribs, each rib a small
// rounded lens, so the picture repeats in slivers with a soft smear across them. Knob A form:
// ribs (straight upright strips), waves (the ribs snake down the screen) or rings (the ringed
// plastic of a projector's flat lens, each ring a slice of a magnifier, the colours splitting at
// each seam). Knob B rib width (0.5% to 8% of the screen height, the square of the knob), knob C
// bend (how strongly each rib bends what is behind it; at nothing the glass is flat and only the
// frost and the shine act), knob D frost (a soft smear across the ribs, strongest at each rib's
// edge). Every rib catches a thin line of light at its crest, only where the picture is lit. The
// fifth knob slides the glass across by up to one rib (at rest in the middle; the two ends meet),
// so a mover carries the ribs across the picture, or pours the rings outward. The amount fades it
// in. Thauma's own maths (refraction through a rounded strip), built from a study
// note; no outside code.
const float kReedShine = 0.06;   // the crest's line of light at full bend, a share of the light there
#define kReedSlide (uDetail - 0.5)   // the glass slid across by this many ribs: at rest in the middle, the ends meet
const float kReedSplit = 0.15;   // the rings' colour split at each seam, a share of a ring at full bend

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int form = uChoice.x;
    float w = mix(0.005, 0.08, uKnob.y * uKnob.y);
    float bend = 3.0 * uKnob.z;
    vec2 p = toPlane(uv);
    // `across` is the way across the ribs (the way the glass bends the picture), `f` how far across
    // this rib (0..1).
    vec2 across;
    float f;
    if (form == 2) {
        float r = length(p);
        across = r > 1e-5 ? p / r : vec2(1.0, 0.0);
        f = fract(r / w + kReedSlide);
    } else {
        // Slant (knob 6, effect upgrades train E, 13 Nov 2026): the ribs lean, up to a quarter turn
        // either way from upright; the glass bends across the leaning ribs. Upright at the middle.
        float slant = (uKnob2.x - 0.5) * kHalfTurn;
        vec2 pr = abs(uKnob2.x - 0.5) > 1e-4 ? turn(p, slant) : p;
        float x = pr.x;
        if (form == 1) x += 0.35 * w * sin(kTurn * pr.y / (6.0 * w));
        across = abs(uKnob2.x - 0.5) > 1e-4 ? turn(vec2(1.0, 0.0), -slant) : vec2(1.0, 0.0);
        f = fract(x / w + kReedSlide);
    }
    // A rounded rib bends most at its edges; a ring of the flat lens is a straight slice of one.
    float shift = (form == 2 ? 2.0 * (f - 0.5) : sin(kHalfTurn * (f - 0.5))) * w * bend;
    vec2 at = p + across * shift;
    vec3 full = mirrored(toUV(at));
    if (form == 2 && f > 0.9 && bend > 0.0) {
        float seam = smoothstep(0.9, 1.0, f) * kReedSplit * w * bend;
        full.r = mirrored(toUV(at + across * seam)).r;
        full.b = mirrored(toUV(at - across * seam)).b;
    }
    // Frost: a smear across the rib, more towards its edges.
    float frost = uKnob.w * mix(0.5, 1.0, abs(f - 0.5) * 2.0);
    if (frost > 0.0) {
        vec3 sum = full;
        float weight = 1.0;
        for (int i = 0; i < 2; ++i) {
            float off = (i == 0 ? 0.5 : 1.0) * w;
            float wt = (i == 0 ? 1.0 : 0.6) * frost;
            sum += wt * (mirrored(toUV(at + across * off)) + mirrored(toUV(at - across * off)));
            weight += 2.0 * wt;
        }
        full = sum / weight;
    }
    // The crest catches the light: a thin bright line, only where there is light to catch.
    float t = (f - 0.3) / 0.03;  // squared by multiplying: pow of a negative is undefined
    float crest = kReedShine * bend * exp(-t * t);
    full = addLight(full, vec3(lum(full)) * crest);
    return fadeIn(base, full, uAmount);
}

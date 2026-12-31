// Beacon (lighthouse): a beam turns slowly about a point and the picture shows only where it
// falls, fading after it passes; but the beam bends as it crosses bright parts of the picture, as
// light does through glass, so its edges kink and sway over the picture's shapes. Behind the beam
// a warm trail shows the picture as the beam lit it, a moment ago. The frame is never quite black:
// a little of the picture always shows. For each pixel the ray from the beam's centre is followed
// in 8 steps, turning by the brightness's slope across it told against the brightness there (light
// bends towards the denser side: here the brighter, and a faint edge bends it as much as a strong
// one); the bending knob also curls the whole beam a little, so it bends on an empty picture too.
// The angle the ray arrives at is what the beam sees there. The trail reads the
// picture history at the moment the beam passed. Pool is a soft still pool or follow-spot; Beacon
// is a turning, bending wedge with a trail. Knob A sweep (a turn in 30 seconds, to a turn in 3),
// knob B width (a thin beam, to a broad one), knob C bending (straight, to strongly bent), knob D
// sharpness (see the rework below; it was the centre's place). The amount fades it in.
// Thauma's own maths (a turning fan beam; refraction through a brightness field by Snell's law,
// marched in steps).
// Flagship lift (12 Nov 2026), knobs 6 to 9, each resting where the picture is as it always was.
// Beams: one (as before) to four, spaced evenly round, each with its trail. Aim across and aim up:
// the beam's centre moved from the place knob D picked, up to half the screen either way, so the
// player aims the rig. Beam colour: at 0 the warm white as before; turned up the beam takes a colour
// from round the wheel (red first, through the hues to red again at the top), fading in over the
// knob's first tenth, and the trail takes a warmer, darker shade of it.
// Beacon rework (set B, note 82, 16 Nov 2026). Knob D, which picked one of nine places, is now
// Sharpness (saved under its old name, "centre"): at 0 the beam's soft edge as before, turned up the
// light runs flat and full to a hard edge, a bolder beam. The place went
// into Aim: each aim moves the centre as before through 0.4 of the screen either way, then its last
// tenth of travel races on to 0.85 (every old place with every old aim fits), and an old look's
// place is moved into its aims when it opens (knob_ranges).
// Sweep turns either way from its middle (still there, as before to the right, backward to the left,
// its trail always behind the beam). Bending's old travel is its bottom half; its top half bends up
// to three times as far. Beam colour's old travel is its bottom half; its top half lets the colour
// drift round the wheel as the beam turns, once a turn and up to four. Beams go up to twelve (Athron's typed
// word); with more than seven the engine holds the sweep back so no point is lit more than 2.5 times a second.
const float kBeaconAimKnee = 0.4;    // the aims move the centre as before this far from the middle
const float kBeaconAimFar = 4.5;     // and this many times as fast past it, to 0.85 of the screen at the ends
const float kBeaconFloor = 0.06;   // how much of the picture always shows
// The trail (the fifth knob, Beam Trail): how fast it fades behind the beam, in radians, and how
// far round it is drawn at all. At the middle it fades as it always did; to the left it is
// shorter, to the right it reaches further round, and it always ends softly (beacon-1: the upper
// half did nothing, the lower half cut the trail off with a hard line).
#define kBeaconTrailScale (exp2((uDetail - 0.5) * 3.0))
#define kBeaconTrailFade (0.2 * kBeaconTrailScale)
#define kBeaconTrail (5.0 * kBeaconTrailFade)
const int kBeaconSteps = 8;       // steps along each ray
const float kBeaconSoft = 32.0;    // the softness of the picture the beam bends through, in pixels of a 1080-line picture

// The halved picture whose softness is nearest `sigma` pixels of this picture (by ratio), found
// once; the march then runs with that picture handed in whole.
// The top picture counts at the softness the engine blurred it to (uBlurWide), not its halving
// alone: it is blurred on to 48 pixels or more (effects review repair 9, sundog-1, lowsun-1, 12 Nov 2026).
int beaconLevelFor(float sigma) {
    int n = 0;
    for (int k = 1; k <= 4; ++k)
        if (k <= uBlurTop && (k == uBlurTop ? uBlurWide : uBlurSigma[k]) * uBlurSigma[k - 1] <= sigma * sigma) n = k;
    return n;
}

// The bend along the ray from c: the brightness's slope across it at each step, told against the
// brightness there, averaged.
float beaconBend(sampler2D level, vec2 c, vec2 ray, vec2 side, float h) {
    float bend = 0.0;
    for (int i = 0; i < kBeaconSteps; ++i) {
        vec2 q = c + ray * ((float(i) + 0.5) / float(kBeaconSteps));
        float l1 = lum(texture(level, toUV(q + side * h)).rgb);
        float l2 = lum(texture(level, toUV(q - side * h)).rgb);
        bend += clamp((l1 - l2) / (l1 + l2 + 0.05), -1.0, 1.0);
    }
    return bend / float(kBeaconSteps);
}

vec3 beaconWheel(float hue) { return 0.5 + 0.5 * cos(kTurn * (hue + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0))); }

float beaconWrap(float a) { return a - kTurn * floor(a / kTurn + 0.5); }  // -pi..pi

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 aim = uKnob2.yz - 0.5;
    aim += sign(aim) * max(abs(aim) - kBeaconAimKnee, 0.0) * (kBeaconAimFar - 1.0);
    vec2 c = toPlane(vec2(0.5) + aim);  // aimed: at the knobs' middles, the middle
    vec2 p = toPlane(uv);
    vec2 ray = p - c;
    float far = length(ray);
    float t0 = atan(ray.y, ray.x);
    // The bend: the brightness's slope across the ray, summed along it.
    vec2 side = far > 1e-5 ? vec2(-ray.y, ray.x) / far : vec2(0.0);
    int lv = beaconLevelFor(kBeaconSoft * uPixelScale);
    float h = 0.02;
    float bend;
    if (lv == 0) bend = beaconBend(uBlur0, c, ray, side, h);
    else if (lv == 1) bend = beaconBend(uBlur1, c, ray, side, h);
    else if (lv == 2) bend = beaconBend(uBlur2, c, ray, side, h);
    else if (lv == 3) bend = beaconBend(uBlur3, c, ray, side, h);
    else bend = beaconBend(uBlur4, c, ray, side, h);
    // The picture's bend grows along the ray; the curl is the knob's own, the same everywhere.
    // The knob's bottom half is its old travel (0.5 here was its old top); the top half bends up to
    // three times as far and lets the bend run further before it is held.
    float bendBy = uKnob.z <= 0.5 ? 2.0 * uKnob.z : 1.0 + 4.0 * (uKnob.z - 0.5);
    float bendMost = 1.2 * (1.0 + 1.5 * max(2.0 * uKnob.z - 1.0, 0.0));
    bend = bendBy * far * (2.0 * bend + 1.0);
    float t1 = t0 + clamp(bend, -bendMost, bendMost);
    float a = uPhase * kTurn;
    float width = mix(0.05, 0.6, uKnob.y);
    // Sharpness: the soft edge's inner end moves out to its outer one, so the beam's light runs flat and
    // full right to a hard edge.
    float sharp = min(uKnob.w, 0.97);
    // Beams: with n beams spaced a turn / n apart, the nearest beam is the one a turn / n
    // round; with one beam this is the whole turn, as before.
    float spacing = kTurn / float(uChoice2.x + 1);
    float off = t1 - a;
    off -= spacing * floor(off / spacing + 0.5);  // -spacing/2 .. spacing/2
    float lit = 1.0 - smoothstep(width * sharp, width, abs(off));
    // The trail: how long ago the nearest beam passed here, at its own pace (Yin-Yang's leaves it out),
    // behind the beam whichever way it turns.
    bool back = uKnob.x < 0.5;
    float behind = back ? mod(t1 - a, spacing) : mod(a - t1, spacing);
    float turnsASecond = max(abs(2.0 * uKnob.x - 1.0), 0.01) / 3.0;  // a turn in 3 seconds at either end
    vec3 trail = vec3(0.0);
    // Near still the trail fades out, so a sweep turned across its middle never flips it from side to side
    // (an old look's slowest, 0.1 of the size, keeps all of it).
    float trailIn = smoothstep(0.0, 0.1, abs(2.0 * uKnob.x - 1.0));
    if (behind < kBeaconTrail && trailIn > 0.0) {
        float ago = behind / (kTurn * turnsASecond);
        float end = 1.0 - smoothstep(0.6 * kBeaconTrail, kBeaconTrail, behind);
        trail = pastFast(uv, ago) * 0.6 * exp(-behind / kBeaconTrailFade) * end * (1.0 - lit) * trailIn;
    }
    // The beam's colour and the trail's: the warm white and the warm trail as before at 0.
    vec3 beamColour = vec3(1.0, 0.95, 0.85), trailColour = vec3(1.0, 0.8, 0.55);
    if (uKnob2.w > 0.0) {
        // The bottom half: a colour from round the wheel, red again at the middle. The top half: the
        // colour drifts round the wheel as the beam turns, a whole number of times a turn so it
        // meets itself when the beam comes round (once just past the middle, four times at the top),
        // each count easing into the next and the drift easing in from the red, so turning the knob
        // never flips the colour.
        float hue = clamp((uKnob2.w - 0.1) / 0.4, 0.0, 1.0);
        vec3 wheel = beaconWheel(hue);
        if (uKnob2.w > 0.5) {
            float m = clamp(1.0 + 8.0 * (uKnob2.w - 0.5), 1.0, 4.0);
            float n = floor(m);
            vec3 drift = mix(beaconWheel(fract(uPhase * n)), beaconWheel(fract(uPhase * min(n + 1.0, 4.0))), smoothstep(0.7, 1.0, m - n));
            wheel = mix(wheel, drift, smoothstep(0.5, 0.53, uKnob2.w));
        }
        float in_ = min(uKnob2.w * 10.0, 1.0);
        beamColour = mix(beamColour, wheel, in_);
        trailColour = mix(trailColour, wheel * vec3(0.8, 0.65, 0.5), in_);
    }
    vec3 full = base * kBeaconFloor + (1.0 - kBeaconFloor) * base * lit * beamColour + trail * trailColour;
    return fadeIn(base, full, uAmount);
}

// Aisle (a floor and a ceiling to the horizon): the picture laid on a flat floor and a flat
// ceiling that run away to one horizon line and stream towards the viewer, fading far away into
// a soft haze of the picture's own average colour. The whole view can bank like a plane turning.
// True perspective: about the vanishing point, a screen point a height y from the horizon sees
// the plane at depth z = camera height / |y| (the floor below, the ceiling above), and a point x
// across sees x z across on it. The picture is mirrored and repeated across and into depth, so no
// seam shows, and the clock slides it a whole number of repeats towards the viewer each turn.
// Straight ahead the floor and the ceiling each read a column a third of the way from a fold
// (different columns, and a picture length apart in depth), so no fold runs up the middle and
// the ceiling is a surface of its own, not the floor's reflection.
// Rows pack tighter and tighter towards the horizon. Where one screen pixel spans more than about
// one picture texel in depth, eight staggered reads share the pixel (fixed to the screen, so
// nothing crawls), which keeps thin lines whole. Further off, over a wide stretch, the rows ease into
// the plain haze (the whole picture's average colour), well before a pixel spans enough of the
// picture to sparkle; nothing still is laid over the moving rows. Both limits follow the real
// pixel size, so a bigger screen shows more rows.
// The haze is the average of every part of the picture, so it holds steady while things move
// about in it (effects review, finding aisle-1, 10 Nov 2026: it was the average of nine single
// points, and the whole far band jumped whenever something bright crossed one). The engine makes
// it before the effect is drawn: the picture halved five times into a small soft copy (uBlur4,
// as Lowsun's and Pool's), then this file's gather step (uAisleStep) drawn into one texel, which
// the effect reads as uExtra.
// Fog thickens with distance past the nearest rows, measured on the screen, so the nearest floor
// and ceiling stay readable at any fog and any camera height.
// Knob A horizon (up and down within the middle half of the screen), knob B speed (its clock),
// knob C bank (level at the middle, up to 35 degrees either way), knob D fog. The fifth control
// is the camera height (three times higher from end to end): low gives a big, wide floor close
// by, high a finer, deeper one.
// The amount fades it in. Thauma's own maths.
const float kAisleBank = 3.14159265; // half a turn, the most bank either way (35 degrees before 15 Nov 2026)
const float kAisleRepeats = 1.0;    // mirrored repeats (two picture lengths each) streamed a turn
const float kAisleScale = 2.0;      // picture lengths a unit of depth
const float kAisleAcross = 0.7;     // across it repeats this share as often, so its folds sit further out
const float kAisleFloorAt = 0.32;   // the column the floor reads straight ahead (a fold sits at 0 and 1)
const float kAisleCeilAt = 0.68;    // ... and the ceiling's
const float kAisleFade = 0.03;      // picture lengths a pixel spans where the rows start to ease into haze
const float kAisleGone = 0.5;       // ... and where no row is read any more
const float kAisleTaps = 1.0;       // picture texels a pixel spans where the eight reads begin (all eight by 1.5x)

uniform int uAisleStep;  // 1 in the engine's gather step, 0 when the effect itself is drawn

// The gather step: the average of the small soft copy, read at every second texel each way (a
// smooth read between texels, so every texel counts). At most 128 by 72 reads, in one texel only.
vec3 aisleGather() {
    ivec2 n = clamp((textureSize(uBlur4, 0) + 1) / 2, ivec2(1), ivec2(128, 72));
    vec3 sum = vec3(0.0);
    for (int j = 0; j < n.y; ++j)
        for (int i = 0; i < n.x; ++i) sum += textureLod(uBlur4, (vec2(i, j) + 0.5) / vec2(n), 0.0).rgb;
    return sum / float(n.x * n.y);
}

// The whole picture's average colour, as the gather step left it.
vec3 aisleHaze() { return texelFetch(uExtra, ivec2(0), 0).rgb; }

// One point of the view: the plane seen through screen point q (the plane, turned about the
// vanishing point).
vec3 aisleRead(vec2 q, float cam, float scroll, float zMax) {
    float z = min(cam / max(abs(q.y), 1e-5), zMax);  // the horizon line itself is held at the far limit
    bool ceiling = q.y > 0.0;
    float across = q.x * z * kAisleScale * kAisleAcross / uAspect + (ceiling ? kAisleCeilAt : kAisleFloorAt);
    float along = z * kAisleScale + scroll + (ceiling ? 1.0 : 0.0);
    return mirrored(vec2(across, along));
}

vec3 runEffect(vec2 uv) {
    if (uAisleStep == 1) return aisleGather();
    vec3 base = texture(uPicture, uv).rgb;
    // Since Athron's test notes (15 Nov 2026; look format 19 moves old looks): the horizon twice as far
    // either way, the bank a full turn, and the camera from 0.07 to 1.8 (0.2 to 0.6 before, now the
    // middle half of the fifth control, so its middle stays where it was).
    float h = (uKnob.x - 0.5);
    float bank = (uKnob.z - 0.5) * 2.0 * kAisleBank;
    float camOld = clamp((uDetail - 0.25) / 0.5, 0.0, 1.0);
    float cam = uDetail < 0.25 ? 0.07 * pow(0.2 / 0.07, uDetail / 0.25)
                               : (uDetail > 0.75 ? 0.6 * pow(3.0, (uDetail - 0.75) / 0.25) : 0.2 * exp2(camOld * 1.585));
    // Zoom (knob 7, 15 Nov 2026): the view twice as near at the right, half at the left; as it was in the middle.
    float zoom = exp2((uKnob2.y - 0.5) * 2.0);
    // The picture slides towards the viewer by whole mirrored repeats a turn, so the wrap never jumps.
    float scroll = fract(uPhase) * 2.0 * kAisleRepeats;
    vec3 haze = aisleHaze();

    vec2 p = turn(toPlane(uv) / zoom - vec2(0.0, h), -bank);
    float px = 1.0 / (1080.0 * max(uPixelScale, 1e-3) * zoom);  // one screen pixel, in the zoomed view's screen heights
    float y = max(abs(p.y), 1e-5);
    float z = cam / y;
    // How many picture lengths one pixel spans here: depth changes by z^2 / cam a screen height,
    // and the across reading drifts with it in proportion to x.
    float lean = kAisleScale * cam * px / (y * y);
    float spread = lean * (1.0 + abs(p.x) * kAisleAcross / uAspect);
    // Rows to haze over a wide stretch (the pixel's span grows seventeen-fold across it, about
    // four times the distance), eased so no edge shows where it starts or ends.
    float band = smoothstep(0.0, 1.0, log2(spread / kAisleFade) / log2(kAisleGone / kAisleFade));
    // The depth where the rows are gone straight ahead: nothing past it is ever read.
    float zMax = sqrt(kAisleGone * cam / (kAisleScale * px));
    float yGone = cam / zMax;
    haze *= 1.0 + 0.1 * exp(-2.0 * (y / yGone) * (y / yGone));  // a faint brightening along the line

    vec3 floorColour = haze;
    if (band < 1.0) {
        // Where a pixel spans a picture texel or more in depth, eight reads share it, fixed to
        // the screen: evenly up a little more than the pixel's height (the way the rows squeeze),
        // staggered across it, so a thin line gets a read every eighth of the span and stays whole.
        // Near rows, where depth changes slowly, keep the one read.
        float texels = spread * float(textureSize(uPicture, 0).y);
        float share = smoothstep(kAisleTaps, 1.5 * kAisleTaps, texels);
        vec3 near = share < 1.0 ? aisleRead(p, cam, scroll, zMax) : vec3(0.0);
        if (share > 0.0) {
            vec3 sum = vec3(0.0);
            for (int i = 0; i < 8; ++i) {
                vec2 o = vec2(float((i * 5) % 8) + 0.5, float(i) + 0.5) / 8.0 - 0.5;
                sum += aisleRead(p + turn(o * vec2(1.0, 1.25) * px, -bank), cam, scroll, zMax);
            }
            near = mix(near, sum * 0.125, share);
        }
        floorColour = mix(near, haze, band);
    }

    // Fog by distance past the nearest rows, in screen terms (1 / y past the screen's edge), so it
    // never reaches the nearest floor or ceiling and a high camera is not fogged any harder.
    float density = mix(0.01, 0.4, uKnob.w * uKnob.w);
    float fog = 1.0 - exp(-density * max(1.0 / y - 2.0, 0.0));
    vec3 view = mix(floorColour, haze, fog);
    // Knob 6 End Wall (effect upgrades train F, 13 Nov 2026): what the hall ends in, where the rows
    // have gone to haze. To the right a far wall of the picture itself, a third its size about the
    // vanishing point and banked with the view; to the left the dark; the haze in the middle.
    if (uKnob2.x > 0.5 + 1e-4) view = mix(view, mirrored(toUV(p * 3.0)), (uKnob2.x - 0.5) * 2.0 * band);
    else if (uKnob2.x < 0.5 - 1e-4) view *= 1.0 - (0.5 - uKnob2.x) * 2.0 * 0.9 * band;
    return fadeIn(base, view, uAmount);
}

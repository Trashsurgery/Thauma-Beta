// Ferro (ferrofluid): where the picture is bright, a black magnetic liquid rises into a honeycomb
// of glossy pointed spikes, as ferrofluid does over a magnet: taller where the picture is brighter,
// each spike a little different in height and leaning a little off its place, so the lattice reads
// as liquid, not as a grid. The liquid is black and shows the picture only in its reflections: each
// pixel's slope sends the eye to a place in a soft copy of the picture, faint on the flat liquid
// and strong on the steep sides (Fresnel's rule), with a white highlight from a light above and to
// the left on the spikes' shoulders. Where the picture is dark it shows through, dimmed, and the
// liquid's edge swells a little as it rises. The field is the picture softened by the blur's
// quarter-size picture. Knob A field (how much of the picture rises, from only the very brightest
// parts to all of it), knob B spike size (0.015 to 0.45 screen heights apart, the old 0.025 to
// 0.09 from 0.1 to 0.5 of the knob), knob C gloss (the
// highlight; past 0.8 hotter and wider, a wet sheen), knob D reflection (the liquid black but at
// its sides, to a chrome mirror at 0.8 and nearly a true mirror at the top). The amount fades it
// in. Old looks' places on these knobs and on Height are moved by look format 19
// (src/knob_ranges.cpp, Ferro's generation 2) so they play as before.
// The rework (15 Nov 2026, docs/design/effects-t2-light.md): knob 7 blobs (up to six round drops
// of the liquid that wander and bounce off the frame's edges, merging where they meet, each with
// its own spikes standing from its middle), knob 8 magnet (a magnet that moves under the screen:
// the liquid heaps up over it, the spikes lean toward it, the blobs are drawn to it, stretch toward
// it and gather into one mound), knob 9 music (how much the magnet is the music: the spikes stand
// on the bass and the kicks and melt into smooth liquid in silence, and the kicks throw the blobs
// about; the engine's clock runs faster on the kicks, and uFerroSound brings the magnet's
// strength). Knobs 7 to 9 rest at 0, where Ferro draws exactly as before.
// Thauma's own maths (the hexagonal spikes of a ferrofluid's normal-field instability; Fresnel's
// reflection by Schlick's rule; a Blinn highlight; metaballs on a compact kernel, after Wyvill).
uniform vec2 uFerroSound;  // the magnet's strength from the music (0 silent, about 1.3 loud; 1 with no sound master), the kick
#define kFerroLean (0.16 * uDetail)  // how far a spike's tip may sit off its place, in spacings
const vec3 kFerroLight = vec3(-0.6, 0.75, 0.3);  // low, so the flat liquid never catches it
const int kFerroBlobs = 6;
const float kFerroEdge = 0.25;        // the blobs' field where their edge is
const float kFerroBlobSize = 0.2;     // a blob's radius, screen heights, before its own share
const float kFerroBlobSpikes = 1.5;   // a blob's spikes this much further apart than the picture's
const float kFerroBlobTall = 2.2;     // and this much taller: a hedgehog of needles
const float kFerroPullLean = 0.08;    // how far the magnet leans a spike's tip, in spacings
const float kTau = 6.2831853;

// The spikes of one honeycomb: the slope (rise over run, both in spacings) at `p` (in spacings
// from the honeycomb's origin, where a spike stands), with the liquid at `f`, the spikes `tallBy`
// as tall as plain, each tip leaned by `pull` (spacings) besides its own lean.
vec2 ferroSpikes(vec2 p, float f, float tallBy, vec2 pull, uint salt) {
    // The nearest spike: the nearer centre of two offset rectangular grids (the honeycomb's rows).
    const vec2 kRow = vec2(1.0, 1.7320508);
    vec2 a = mod(p, kRow) - 0.5 * kRow;
    vec2 b = mod(p - 0.5 * kRow, kRow) - 0.5 * kRow;
    vec2 g = dot(a, a) < dot(b, b) ? a : b;  // from the spike's place to the pixel, in spacings
    // Each spike its own height and lean, from one number of its place; the cone stays inside its
    // cell, so neighbours never meet in a crease.
    vec2 place = p - g;
    float r0 = cellRandom(ivec2(floor(place * 2.0 + 0.5)), salt);
    float r1 = fract(r0 * 61.37), r2 = fract(r0 * 17.13);
    vec2 lean = (vec2(r1, r2) - 0.5) * 2.0 * kFerroLean + pull;
    float reach = 0.5 - kFerroLean * 1.42 - length(pull);
    vec2 d = g - lean;
    float r = length(d);
    float cone = max(1.0 - r / reach, 0.0);
    float tall = f * 0.7 * (0.6 + 0.4 * f) * mix(0.75, 1.0, r0) * tallBy;
    // The cone's slope, round its tip.
    return r > 1e-4 ? -tall * 1.5 * sqrt(cone) / reach * d / r : vec2(0.0);
}

float ferroTri(float t) { return 1.0 - abs(2.0 * fract(t) - 1.0); }  // 0 to 1 and back: a bounce between two walls

// The magnet under the screen, from the clock (screen heights from the middle). Its rates are
// whole numbers of turns in the clock's wrap (256), so it never jumps there.
vec2 ferroMagnetAt(float clock) {
    return vec2(0.3 * uAspect * sin(kTau * clock * 0.25), 0.28 * sin(kTau * clock * 0.375 + 1.3));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 q = toPlane(uv);
    float clock = uPhase;
    vec2 magnetAt = ferroMagnetAt(clock);
    float pull = uKnob2.z;
    // The field's and the reflection's softness: the halved pictures 2 and 1 as they are on a
    // 1080-line picture, the same share of the screen at every size (ferro-1, 12 Nov 2026).
    float shown = pow(lum(halvedAt(halvedLevelOf(uBlurSigma[2] * uPixelScale), uv, true)), 1.0 / 2.2);
    // Field: 0.6 to 0.05 before the rework; now 0.9 (only the very brightest) to -0.4 (all of
    // it), on one straight line, so look format 19 moves an old place onto it exactly (0.231 +
    // 0.423 x). The magnet heaps the liquid up over itself.
    float near = pull * exp(-dot(q - magnetAt, q - magnetAt) / 0.06);
    float t0 = 0.9 - 1.3 * uKnob.x - 0.45 * near;
    float f = smoothstep(t0, t0 + 0.35, shown);
    // Spike size: 0.025 to 0.09 before the rework, now that same straight line from 0.1 to 0.5 of
    // the knob (look format 19 moves an old place to 0.1 + 0.4 x), down to 0.015 below it and
    // growing fivefold above it, to 0.45 screen heights apart.
    float sized = uKnob.y;
    float spacing = sized < 0.1 ? mix(0.015, 0.025, sized / 0.1)
                  : sized <= 0.5 ? mix(0.025, 0.09, (sized - 0.1) / 0.4)
                                 : 0.09 * exp(3.2188758 * (sized - 0.5));
    // How strong the magnet is: as before with music at 0; with music up the spikes stand on the
    // music and melt in silence.
    float strength = mix(1.0, uFerroSound.x, uKnob2.w);
    // Height (knob 6, effect upgrades train D, 13 Nov 2026): a quarter as tall at the left (a
    // shallow dimpled skin) to four times at the right (long needles); as before at the middle.
    float tallBy = exp2((uKnob2.x - 0.5) * 4.0) * strength * (1.0 + 0.8 * near);
    // The magnet leans each tip toward itself, standing straight right over it.
    vec2 toMagnet = magnetAt - q;
    vec2 pullLean = pull * kFerroPullLean * toMagnet / (length(toMagnet) + 0.05);
    vec2 slope = ferroSpikes(q / spacing, f, tallBy, pullLean, 0x51f3u);
    // The liquid swelling where the field rises.
    float height = 1080.0 * uPixelScale;
    slope += 0.015 * vec2(dFdx(f), dFdy(f)) * height;

    // Blobs (knob 7): drops of the liquid, each a compact bump (1 - r²/L²)³ summed, so two that meet
    // flow into one. Each bounces between the frame's edges on its own two rates (whole numbers of
    // turns in the clock's wrap), or with the magnet up circles the magnet, stretched toward it.
    float blobs = uKnob2.y * float(kFerroBlobs);
    float liquid = f;
    if (blobs > 0.0) {
        float field = 0.0;
        vec2 grad = vec2(0.0);
        float first = 0.0, second = 0.0, third = 0.0;   // the three blobs that hold this pixel most, and by how much
        vec2 firstAt = vec2(0.0), secondAt = vec2(0.0);
        float firstTurn = 0.0, secondTurn = 0.0;
        uint firstSalt = 0u, secondSalt = 0u;
        float music = uKnob2.w;
        float swell = 1.0 + music * (0.18 * uFerroSound.y + 0.08 * max(uFerroSound.x - 0.5, 0.0));
        for (int i = 0; i < kFerroBlobs; ++i) {
            float share = clamp(blobs - float(i), 0.0, 1.0);
            if (share <= 0.0) break;
            float h0 = cellRandom(ivec2(i, 3), 0x7a11u), h1 = fract(h0 * 41.7), h2 = fract(h0 * 13.3);
            float radius = kFerroBlobSize * mix(0.75, 1.25, h0) * sqrt(share) * swell;
            float reachOf = radius / 0.608;  // where the bump is kFerroEdge
            float margin = 0.8 * radius;
            vec2 free = vec2(mix(-0.5 * uAspect + margin, 0.5 * uAspect - margin, ferroTri(clock * float(36 + 5 * i) / 64.0 + h1)),
                             mix(-0.5 + margin, 0.5 - margin, ferroTri(clock * float(29 + 7 * i) / 64.0 + h2)));
            float orbit = kTau * (h0 + clock * float(3 + i) / 64.0 * (i % 2 == 0 ? 1.0 : -1.0));
            vec2 circling = magnetAt + kFerroBlobSize * (0.35 + 0.5 * h1) * vec2(cos(orbit), sin(orbit));
            vec2 at = mix(free, circling, pull);
            // Stretched toward the magnet: the side facing it reaches further.
            vec2 d = q - at;
            vec2 way = magnetAt - at;
            way = way / max(length(way), 1e-4);
            float along = dot(d, way);
            float give = 1.0 - 1.0 / (1.0 + 0.9 * pull * smoothstep(-radius, radius, along));
            vec2 dd = d - way * along * give;
            float x = dot(dd, dd) / (reachOf * reachOf);
            if (x < 1.0) {
                float m = 1.0 - x;
                float bump = m * m * m;
                field += bump;
                grad += -6.0 * m * m / (reachOf * reachOf) * (dd - way * dot(way, dd) * give);
                if (bump > first) {
                    third = second;
                    second = first; secondAt = firstAt; secondTurn = firstTurn; secondSalt = firstSalt;
                    first = bump; firstAt = at; firstTurn = kTau * (h2 + clock / 64.0); firstSalt = 0x3c00u + uint(i);
                } else if (bump > second) {
                    third = second;
                    second = bump; secondAt = at; secondTurn = kTau * (h2 + clock / 64.0); secondSalt = 0x3c00u + uint(i);
                } else {
                    third = max(third, bump);
                }
            }
        }
        // The drop's edge, smooth over a pixel or so; its dome rises steeply at the edge and
        // rounds over the top, as a drop does.
        float soft = max(fwidth(field), 0.002);
        float drop = smoothstep(kFerroEdge - soft, kFerroEdge + soft, field);
        float inner = clamp((field - kFerroEdge) / (1.0 - kFerroEdge), 0.0, 1.0);
        float core = clamp((field - kFerroEdge) / 0.6, 0.0, 1.0);  // where its spikes stand, tallest in its middle
        vec2 dome = 0.55 * kFerroBlobSize * 0.5 / sqrt(max(inner, 0.02)) / (1.0 - kFerroEdge) * grad * smoothstep(kFerroEdge - soft, kFerroEdge + soft, field);
        // Its spikes stand on its own honeycomb, a spike in its middle, turning slowly; where two
        // drops meet each one's spikes fade into the other's, weighed by how far each holds the pixel
        // over a third drop, so a third one taking second place swaps at no weight.
        vec2 spikes = vec2(0.0);
        float blobSpacing = spacing * kFerroBlobSpikes, blobTall = tallBy * kFerroBlobTall;
        if (first > 0.0) {
            vec2 own = turn(ferroSpikes(turn(q - firstAt, -firstTurn) / blobSpacing, core, blobTall, turn(pullLean, -firstTurn), firstSalt), firstTurn);
            spikes = own;
            if (second > 0.0) {
                vec2 other = turn(ferroSpikes(turn(q - secondAt, -secondTurn) / blobSpacing, core, blobTall, turn(pullLean, -secondTurn), secondSalt), secondTurn);
                spikes = (own * (first - third) + other * (second - third)) / max(first + second - 2.0 * third, 1e-5);
            }
        }
        // Over a drop its own spikes take over from the picture's.
        float over = drop * clamp((drop - f) * 2.0 + 0.5, 0.0, 1.0);
        slope = mix(slope, spikes, over) + dome * drop;
        liquid = max(f, drop);
    }

    vec3 n = normalize(vec3(-slope, 1.0));
    // The picture reflected in the liquid, faint face-on and strong at a glance.
    vec2 bounce = 2.0 * n.z * n.xy;
    vec2 seen = clamp(uv + 0.25 * bounce / vec2(uAspect, 1.0), 0.0, 1.0);
    vec3 env = halvedAt(halvedLevelOf(uBlurSigma[1] * uPixelScale), seen, true);
    float fresnel = 0.04 + 0.96 * pow(1.0 - n.z, 5.0);
    // Gloss and reflection: their old travel is now 0 to 0.8 (look format 19 moves old looks'
    // places there); past 0.8 the highlight grows hotter and wider and the mirror nearly true.
    float gloss = min(uKnob.z / 0.8, 1.0), mirror = min(uKnob.w / 0.8, 1.0);
    float glossPast = max(uKnob.z - 0.8, 0.0) / 0.2, mirrorPast = max(uKnob.w - 0.8, 0.0) / 0.2;
    float shine = pow(max(dot(n, normalize(normalize(kFerroLight) + vec3(0.0, 0.0, 1.0))), 0.0), mix(40.0, 12.0, glossPast));
    vec3 ink = vec3(0.004) + env * (0.015 + 0.35 * mirror * mirror + 0.55 * mirrorPast * mirrorPast + 0.6 * fresnel) +
               vec3(2.0 * gloss * (1.0 + 2.0 * glossPast) * shine);
    vec3 c = mix(base * 0.35, ink, smoothstep(0.02, 0.2, liquid));
    return fadeIn(base, c, uAmount);
}

// The passes of the loop stages that work on the Fourier part (26 Oct 2026,
// docs/design/feedback-modes.md), joined after common.glsl and fourier/common.glsl. Drawn by
// engine_trails.cpp at the transform's size (n x n), one step each draw (uStep):
//
// Cavity, light bouncing between two mirrors (the Fox and Li iteration): the stage keeps a light
// wave of its own, a complex number for each colour (uFieldRG: red .xy, green .zw; uFieldB: blue
// .xy, the transform's own layout). Each pass:
//   0 seed:   the kept wave into the transform's spectrum pictures (not yet started: none).
//   (the transform's forward, from its own pictures)
//   1 travel: the wave's spectrum turned by the spreading of light over the gap between the
//             mirrors (Fresnel: a phase of -pi lambda z (kx^2 + ky^2)), each colour its own lambda.
//   (the transform's inverse, kept complex)
//   2 mirror: the wave clipped by the mirror's shape (at its size, uSize), kept at uKeep, and the
//             memory's light added as the source (its square root, the wave's height; a fresh wave
//             starts as the whole of it, so the cavity starts full, not dark). Draws the kept
//             wave (0 and 1) and its light, |wave|^2, with the mirror's shape in alpha (2),
//             which the stage pass shows.
// Graft, structure from one picture and texture from another (Oppenheim and Lim): the memory's
// spectrum and the new picture's, each bin's size (the texture) from one and its angle (the
// structure) from the other:
//   3 stash:  the spectrum now (the memory's) into the stash pictures (uFieldRG, uFieldB).
//   4 graft:  stash and spectrum (the new picture's) grafted, into the transform's next spectrum.
// Overtone (an effect, engine_effects.cpp runOvertone), the picture from its lowest waves:
//   6 keep:   each bin kept by how far it lies inside the waves asked for (uWaves cycles across
//             and up), with a soft or a hard cut (uSoftCut); the constant part always kept. Each
//             kept bin slides sideways by uScatter times its fineness, so fine waves drift off.
// Chord, the harmony combing the trails: each of twelve directions round the half turn has a share
// (uSlots, the notes heard, from engine_trails.cpp runChord) and a colour (uSlotColour):
//   5 comb:   each bin around the weave size (uGrain cycles a screen height, about two octaves
//             wide) lifted by the shares of the directions it lies along (uFocus radians wide) and
//             lowered a little by the shares of all, uComb at the most each pass; the constant part
//             (the mean colour) is left alone.
layout(location = 0) out vec4 outRG;
layout(location = 1) out vec4 outB;
layout(location = 2) out vec4 outLight;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform int uStep;
uniform int uN;
uniform sampler2D uFieldRG;   // Cavity's kept wave, or Graft's stash (texelFetch)
uniform sampler2D uFieldB;
uniform sampler2D uSpecRG;    // the transform's spectrum pictures now (texelFetch)
uniform sampler2D uSpecB;
uniform sampler2D uSource;    // Cavity: the memory, read smoothly
uniform sampler2D uShape;     // Cavity's Shape mirror: shape A's picture, read smoothly
uniform int uStarted;         // Cavity: 0 while the kept wave is not yet made
uniform vec3 uLambdaZ;        // Cavity: lambda times the gap for red, green and blue, screen heights squared
uniform float uSize;          // Cavity: the mirror's size, 1 plain
uniform float uKeep;          // Cavity: the share of the wave each bounce keeps
uniform int uMirror;          // Cavity: 0 round, 1 square, 2 star, 3 shape A
uniform float uWalk;          // Cavity: knob D, how far each bounce moves the light sideways, screen heights (0 at rest)
uniform vec3 uSkin;           // Graft: each colour's texture, 0 the memory's .. 1 the new picture's
uniform vec3 uBones;          // Graft: each colour's structure, 0 the memory's .. 1 the new picture's
uniform float uCut;           // Graft: swapped below this many cycles a screen height, the memory's own above
uniform float uComb;          // Chord: a pass's lift at most
uniform float uFocus;         // Chord: each direction's width, radians
uniform float uGrain;         // Chord: the weave size, cycles a screen height
uniform float uSlots[12];     // Chord: each direction's share (0..2)
uniform vec3 uSlotColour[12]; // Chord: each direction's colour (1 white)
uniform vec2 uWaves;          // Overtone: the waves kept, across and up the picture (cycles)
uniform float uSoftCut;       // Overtone: the cut's softness, 0 hard .. about 1 soft
uniform vec2 uScatter;        // Overtone: the finest kept wave's slide, picture widths and heights

const float kPi = 3.14159265358979;

// The mirror's shape at q (screen heights from the middle), 1 inside, with a soft rim.
float mirror(vec2 q, vec2 uv) {
    float r = length(q);
    if (uMirror == 1) return 1.0 - smoothstep(0.295, 0.30, max(abs(q.x), abs(q.y)));
    if (uMirror == 2) {
        float a = atan(q.y, q.x);
        float edge = 0.42 * (0.62 + 0.38 * cos(5.0 * a));
        return 1.0 - smoothstep(edge - 0.006, edge, r);
    }
    if (uMirror == 3) return smoothstep(0.08, 0.35, lum(texture(uShape, uv).rgb));
    return 1.0 - smoothstep(0.415, 0.42, r);
}

// A bin grafted: the size from a mix of the two sizes, the angle from a mix of the two angles
// (as unit numbers, so half way is half way round); a bin with nothing in it keeps the other's angle.
vec2 graftBin(vec2 a, vec2 b, float skin, float bones) {
    float size = mix(length(a), length(b), skin);
    vec2 ua = length(a) > 1e-12 ? normalize(a) : vec2(0.0);
    vec2 ub = length(b) > 1e-12 ? normalize(b) : ua;
    if (length(a) <= 1e-12) ua = ub;
    vec2 u = mix(ua, ub, bones);
    return length(u) > 1e-6 ? size * normalize(u) : size * ua;
}

void main() {
    ivec2 here = ivec2(gl_FragCoord.xy);
    vec4 rg = texelFetch(uSpecRG, here, 0);
    vec2 b = texelFetch(uSpecB, here, 0).xy;
    outLight = vec4(0.0, 0.0, 0.0, 1.0);
    if (uStep == 0) {
        outRG = uStarted != 0 ? texelFetch(uFieldRG, here, 0) : vec4(0.0);
        outB = uStarted != 0 ? vec4(texelFetch(uFieldB, here, 0).xy, 0.0, 0.0) : vec4(0.0);
    } else if (uStep == 1) {
        // Each frequency turned by how far its light spreads over the gap (cycles a screen height:
        // across, the transform's n texels cover the picture's width, uAspect screen heights).
        vec2 f = vec2(fourierFrequency(here, uN));
        vec2 k = vec2(f.x / uAspect, f.y);
        vec3 phase = -kPi * uLambdaZ * dot(k, k);
        if (uKnobDE.x != 0.0) {
            // Knob D, mirror tilt (15 Nov 2026, docs/design/stage-rework/cavity.md): the far mirror
            // leans, so each bounce lands the light uWalk screen heights to the side (left down,
            // right up): a turn of each frequency by how far it moves. The light walks across the
            // mirror and piles up at its far rim, and the rim's fringes stream after it.
            phase -= 2.0 * kPi * k.x * uWalk;
        }
        outRG = vec4(complexTimes(rg.xy, vec2(cos(phase.r), sin(phase.r))), complexTimes(rg.zw, vec2(cos(phase.g), sin(phase.g))));
        outB = vec4(complexTimes(b, vec2(cos(phase.b), sin(phase.b))), 0.0, 0.0);
    } else if (uStep == 2) {
        vec2 uv = (vec2(here) + 0.5) / float(uN);
        vec2 q = vec2((uv.x - 0.5) * uAspect, uv.y - 0.5);
        float shape = mirror(q / uSize, 0.5 + (uv - 0.5) / uSize);
        vec2 tilt = vec2(shape * uKeep, 0.0);  // what the mirror keeps
        // Started: the memory tops the wave up by what a bounce loses. Fresh: the wave is the memory's
        // light itself (the stage pass shows the light in place of the memory, so a cavity that
        // started empty would show its first faint bounce and then keep feeding on that).
        vec3 source = (uStarted != 0 ? 1.0 - uKeep : 1.0) * sqrt(max(texture(uSource, uv).rgb, vec3(0.0)));
        vec2 r = complexTimes(rg.xy, tilt) + vec2(source.r, 0.0);
        vec2 g = complexTimes(rg.zw, tilt) + vec2(source.g, 0.0);
        vec2 bl = complexTimes(b, tilt) + vec2(source.b, 0.0);
        outRG = finiteOr(vec4(r, g), vec4(0.0));
        outB = finiteOr(vec4(bl, 0.0, 0.0), vec4(0.0));
        outLight = vec4(min(vec3(dot(outRG.xy, outRG.xy), dot(outRG.zw, outRG.zw), dot(outB.xy, outB.xy)), vec3(4.0)), shape);
    } else if (uStep == 3) {
        outRG = rg;
        outB = vec4(b, 0.0, 0.0);
    } else if (uStep == 5) {
        vec2 f = vec2(fourierFrequency(here, uN));
        vec2 k = vec2(f.x / uAspect, f.y);
        float reach = length(k);
        vec3 gain = vec3(1.0);
        if (reach > 0.0) {
            // The bin's direction on the half turn (a bin and its mirror are the same stripes).
            float angle = mod(atan(k.y, k.x), kPi);
            float octaves = log2(reach / uGrain);
            float band = exp(-octaves * octaves);
            vec3 lift = vec3(0.0);
            float all = 0.0;
            for (int j = 0; j < 12; ++j) {
                float d = abs(angle - float(j) * kPi / 12.0);
                d = min(d, kPi - d);
                lift += uSlots[j] * exp(-(d / uFocus) * (d / uFocus)) * uSlotColour[j];
                all += uSlots[j];
            }
            gain = clamp(1.0 + uComb * band * (min(lift, vec3(1.5)) - 0.08 * all), vec3(0.85), vec3(1.0 + uComb));
        }
        outRG = vec4(rg.xy * gain.r, rg.zw * gain.g);
        outB = vec4(b * gain.b, 0.0, 0.0);
    } else if (uStep == 6) {
        vec2 f = vec2(fourierFrequency(here, uN));
        vec2 q = f / max(uWaves, vec2(0.05));
        float rho = length(q);
        float w = uSoftCut;
        float keep = here == ivec2(0) ? 1.0 : 1.0 - smoothstep(1.0 - w, 1.0 + w, rho);
        float fine = min(rho, 1.5);
        float ph = 2.0 * kPi * fine * dot(f, uScatter);
        vec2 turnBy = vec2(cos(ph), sin(ph)) * keep;
        outRG = vec4(complexTimes(rg.xy, turnBy), complexTimes(rg.zw, turnBy));
        outB = vec4(complexTimes(b, turnBy), 0.0, 0.0);
    } else {
        // The memory's own spectrum above the swap size and in the constant part (its mean colour,
        // so the picture's brightness stays its own); grafted below.
        vec4 arg = texelFetch(uFieldRG, here, 0);
        vec2 ab = texelFetch(uFieldB, here, 0).xy;
        vec2 f = vec2(fourierFrequency(here, uN));
        float reach = length(vec2(f.x / uAspect, f.y));
        float swap = here == ivec2(0) ? 0.0 : 1.0 - smoothstep(0.7 * uCut, uCut, reach);
        vec2 r = mix(arg.xy, graftBin(arg.xy, rg.xy, uSkin.r, uBones.r), swap);
        vec2 g = mix(arg.zw, graftBin(arg.zw, rg.zw, uSkin.g, uBones.g), swap);
        vec2 bl = mix(ab, graftBin(ab, b, uSkin.b, uBones.b), swap);
        outRG = vec4(r, g);
        outB = vec4(bl, 0.0, 0.0);
    }
}

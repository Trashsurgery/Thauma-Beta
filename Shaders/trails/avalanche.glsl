// Avalanche (26 Oct 2026, docs/design/feedback-modes.md): the trails' light piled up as sand on a
// grid of grains, toppling the way a sandpile does (Bak, Tang and Wiesenfeld 1987). Each grain
// whose brightness reaches the pile height sheds that much light, in its own colour, onto its
// neighbours; where they in turn reach it the slide runs on, so bright parts collapse into
// slopes with ragged, branching rims. The pile (uSide, at grain size) is pulled a little towards
// the memory (uMemory) on the first step of each pass, so the picture keeps feeding it; light
// that slides off the edge is lost. Joined after common.glsl; drawn by engine_trails.cpp
// avalancheSide one step a draw into the pile's other picture. Uniforms: uFlavour (0 Four-way:
// a grain sheds to its four neighbours; 1 Eight-way: to all eight, so the slopes go round; 2
// Dunes: mostly downwards and a little to either side, so the light slides down the screen in
// drifts; 3 Colour piles: red, green and blue each pile and topple alone), uHeight (the pile
// height, in brightness; each grain's own is up to 15% either side, fixed, so neighbours that
// fill alike do not all topple at once), uPyramid (the memory's pyramid: its top is the
// picture's mean colour), uFeed (the share of the way towards the memory, this step), uTexel
// (one grain), uStart (1: no pile yet: the memory as it is). The pile height follows how bright
// the picture is overall: 2.5 times its mean brightness of the knob's height, between 40% and
// all of it, so a dim look's light still reaches it and slides (a still picture whose brightest
// part was 0.38 never reached the plain 0.5 and nothing moved). uKnobDE.x is knob D, tilt (16 Nov
// 2026, docs/design/stage-rework/avalanche.md): off its middle the table tips and main() runs
// tilted() below, which sheds downhill; at rest the old code runs.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSide;
uniform sampler2D uMemory;
uniform sampler2D uPyramid;
uniform int uFlavour;
uniform float uHeight;
uniform float uFeed;
uniform vec2 uTexel;
uniform int uStart;

// The pile height for this picture: the knob's, down to 40% of it on a dim picture.
float pileHeight() { return uHeight * clamp(2.5 * lum(textureLod(uPyramid, vec2(0.5), 20.0).rgb), 0.4, 1.0); }

// A grain's pile height: the picture's, moved up to 15% by a fixed scatter.
float heightAt(vec2 uv) {
    vec2 cell = floor(uv / uTexel);
    return pileHeight() * (0.85 + 0.3 * fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453));
}

// A grain as this step starts: the pile, fed from the memory; none off the edge.
vec3 grainAt(vec2 uv) {
    if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) return vec3(0.0);
    vec3 c = texture(uSide, uv).rgb;
    return uFeed > 0.0 ? mix(c, texture(uMemory, uv).rgb, uFeed) : c;
}

// What a grain sheds when it topples (its brightness at its own height or past it): the pile
// height's worth of light in its own colour, or all of it if it has less (Colour piles: each
// colour alone), or nothing. Every grain sheds the same height, wherever its own topples it:
// shedding its own would let grains that topple low gain from neighbours that shed more, pass
// after pass, until they burn.
vec3 shed(vec2 uv) {
    vec3 c = grainAt(uv);
    float h = heightAt(uv);
    float top = pileHeight();
    if (uFlavour == 3) return step(vec3(h), c) * min(c, vec3(top));
    float l = lum(c);
    return l >= h ? c * min(1.0, top / l) : vec3(0.0);
}

// Knob D tilt (16 Nov 2026, docs/design/stage-rework/avalanche.md): the table tilts, so a grain
// that topples sheds more of its light downhill and none uphill; down the knob the table tips to
// the left, up to the right, and at either end of the knob it is tipped all the way (past the ends
// a mover holds it there). Each flavour keeps its own way of shedding and moves smoothly towards a
// tipped one; every grain still sheds all it sheds, so no light is made. Tipped all the way:
// Four-way 70% downhill, 15% up and down, none uphill; Eight-way 40% downhill, 20% to each
// downhill corner, 10% up and down; Dunes 30% straight down, 50% down and downhill, 20% straight
// downhill.
// A tipped grain also topples a fifth sooner (sand on a slope slides sooner), so the slides run on.
// At rest none of this runs. tiltShare: the share of a toppling grain's light that goes one grain
// on by (i, j), with i counted downhill.
float tiltShare(int i, int j, float a) {
    float rest, tipped;
    if (uFlavour == 1) {
        rest = 0.125;
        tipped = i > 0 ? (j == 0 ? 0.4 : 0.2) : (i == 0 ? 0.1 : 0.0);
    } else if (uFlavour == 2) {
        rest = j < 0 ? (i == 0 ? 0.6 : 0.2) : 0.0;
        tipped = j < 0 ? (i == 0 ? 0.3 : (i > 0 ? 0.5 : 0.0)) : (j == 0 && i > 0 ? 0.2 : 0.0);
    } else {
        bool side = (i == 0) != (j == 0);
        rest = side ? 0.25 : 0.0;
        tipped = side ? (i > 0 ? 0.7 : (i == 0 ? 0.15 : 0.0)) : 0.0;
    }
    return mix(rest, tipped, a);
}

// What a grain on the tipped table sheds: as shed(), at its own height up to a fifth lower (edit
// the two together).
vec3 tiltShed(vec2 uv, float a) {
    vec3 c = grainAt(uv);
    float h = heightAt(uv) * (1.0 - 0.2 * a);
    float top = pileHeight();
    if (uFlavour == 3) return step(vec3(h), c) * min(c, vec3(top));
    float l = lum(c);
    return l >= h ? c * min(1.0, top / l) : vec3(0.0);
}
// A grain after this step on the tipped table: what it keeps, and the light its eight neighbours
// topple onto it.
vec3 tilted(float t) {
    float a = min(1.0, abs(t));
    int downhill = t > 0.0 ? 1 : -1;
    vec3 c = grainAt(vUV) - tiltShed(vUV, a);
    for (int j = -1; j <= 1; ++j)
        for (int i = -1; i <= 1; ++i) {
            if (i == 0 && j == 0) continue;
            // The neighbour at (i, j) sheds towards this grain, one grain on by (-i, -j).
            float w = tiltShare(-i * downhill, -j, a);
            if (w > 0.0) c += w * tiltShed(vUV + vec2(i, j) * uTexel, a);
        }
    return c;
}

void main() {
    if (uStart != 0) {
        fragColor = vec4(texture(uMemory, vUV).rgb, 1.0);
        return;
    }
    if (uKnobDE.x != 0.0) {
        fragColor = vec4(max(tilted(uKnobDE.x), vec3(0.0)), 1.0);
        return;
    }
    vec3 c = grainAt(vUV) - shed(vUV);
    vec2 d = uTexel;
    if (uFlavour == 1) {
        // Eight-way: an eighth to each neighbour.
        for (int j = -1; j <= 1; ++j)
            for (int i = -1; i <= 1; ++i)
                if (i != 0 || j != 0) c += 0.125 * shed(vUV + vec2(i, j) * d);
    } else if (uFlavour == 2) {
        // Dunes: 60% straight down, 20% down to either side; so a grain takes from those above.
        c += 0.6 * shed(vUV + vec2(0.0, d.y)) + 0.2 * shed(vUV + vec2(d.x, d.y)) + 0.2 * shed(vUV + vec2(-d.x, d.y));
    } else {
        c += 0.25 * (shed(vUV + vec2(d.x, 0.0)) + shed(vUV - vec2(d.x, 0.0)) + shed(vUV + vec2(0.0, d.y)) + shed(vUV - vec2(0.0, d.y)));
    }
    fragColor = vec4(max(c, vec3(0.0)), 1.0);
}

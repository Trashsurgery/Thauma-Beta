// Ferment's chemistry: a kept picture of two chemicals, U in red and V in green, 270 texels high
// whatever the picture's size (so a pattern is the same share of the screen at any size), on
// Gray and Scott's reaction as Pearson mapped it (J. E. Pearson, "Complex Patterns in a Simple
// System", Science 261, 1993):
//
//     dU/dt = Du lap(U) - U V^2 + F (1 - U)
//     dV/dt = Dv lap(V) + U V^2 - (F + k) V
//
// One draw is one explicit step: the nine-point Laplacian (centre -1, sides 0.2, corners 0.05)
// in texel units, Du = 1, Dv = 0.5, a step of 1. The engine draws several steps a pass, reading
// one picture of the pair and writing the other (engine_trails.cpp runFerment). Uniforms:
// uFeed and uKill (Pearson's F and k, set by the flavour and knob A), uRate (how fast the reaction
// runs against the spreading: a slower reaction makes larger cells, knob B), uInject (how strongly
// the memory's bright parts seed the reaction this step; the amount scales it), uStart (1 on the
// first step after the picture was made or the loop cleared: write the start state).
//
// The start state is Pearson's: U = 1, V = 0 everywhere, and U = 1/2, V = 1/4 where something
// should grow. Here that is wherever the memory is bright, and on a fixed scatter of eight-texel
// squares, three in a hundred (a hash of the square, never a fresh random), so a pattern can start
// in the dark too; a smaller seed dies before it can grow on most of the map.
// While it runs, the memory's bright parts keep pulling the chemistry toward the seed state where
// nothing grows yet, so a shape keeps feeding the culture that grows out of it.
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uMemory;  // the carried memory (colour), full size
uniform sampler2D uSide;    // the chemistry's previous step
uniform vec2 uTexel;        // one texel of the chemistry, in picture coordinates
uniform float uFeed;
uniform float uKill;
uniform float uRate;
uniform float uInject;
uniform int uStart;

const vec2 kSeed = vec2(0.5, 0.25);
const float kStarve = 0.08;  // knob D down: the most extra loss of V a step on the lit parts

float brightHere() { return smoothstep(0.25, 0.6, lum(texture(uMemory, vUV).rgb)); }

// Knob D "grows in" (15 Nov 2026, docs/design/stage-rework/ferment.md), its down half: the culture
// lives in the dark parts. They feed it and the lit parts starve it, so lit shapes stay clean while
// the culture fills the shadows. The feeding falls on a fixed scatter of eight-texel squares, a
// quarter of them: a pattern only forms where the chemistry is uneven, and a dark field fed evenly
// all over would sit as one flat sheet. Lit means brighter than lum 0.3 to 0.4, above the culture's
// own dim pale colour on black (stage.glsl), so the culture never starves itself. The knob's
// distance from the middle sets how much, all the way at its end. Its up half only changes how the
// culture is drawn (stage.glsl ferment), so here it does nothing.
float litHere() { return smoothstep(0.3, 0.4, lum(texture(uMemory, vUV).rgb)); }
float seedFrom(float bright) {
    float d = clamp(-uKnobDE.x, 0.0, 1.0);
    float scatter = step(cellRandom(ivec2(gl_FragCoord.xy / 8.0), 307u), 0.25);
    return mix(bright, (1.0 - litHere()) * scatter, d);
}
// How hard this place starves the culture (0 none, 1 the most): knob D down, on the lit parts.
float starveHere() { return clamp(-uKnobDE.x, 0.0, 1.0) * litHere(); }

// What feeds the culture here: the bright parts, or (knob D off its middle) what knob D picks.
float feedHere() {
    float bright = brightHere();
    if (uKnobDE.x < 0.0) bright = seedFrom(bright);
    return bright;
}

vec2 chem(vec2 d) { return texture(uSide, vUV + d * uTexel).rg; }

void main() {
    if (uStart == 1) {
        float scatter = step(cellRandom(ivec2(gl_FragCoord.xy / 8.0), 211u), 0.03);
        float seed = max(feedHere(), scatter);
        fragColor = vec4(mix(vec2(1.0, 0.0), kSeed, seed), 0.0, 1.0);
        return;
    }
    vec2 c = chem(vec2(0.0));
    vec2 lap = -c + 0.2 * (chem(vec2(1.0, 0.0)) + chem(vec2(-1.0, 0.0)) + chem(vec2(0.0, 1.0)) + chem(vec2(0.0, -1.0))) +
               0.05 * (chem(vec2(1.0, 1.0)) + chem(vec2(-1.0, 1.0)) + chem(vec2(1.0, -1.0)) + chem(vec2(-1.0, -1.0)));
    float u = c.r, v = c.g;
    float uvv = u * v * v;
    u += 1.0 * lap.r + uRate * (-uvv + uFeed * (1.0 - u));
    v += 0.5 * lap.g + uRate * (uvv - (uFeed + uKill) * v);
    if (uKnobDE.x < 0.0) v -= uRate * kStarve * starveHere() * v;  // knob D down: on the lit parts it dies away
    // Feeding seeds only where nothing grows yet, so a bright place keeps its pattern instead of
    // being pulled back to a flat seed (the culture's own brightness feeds the memory too).
    float empty = 1.0 - smoothstep(0.05, 0.2, v);
    vec2 next = mix(vec2(u, v), kSeed, min(1.0, uInject * feedHere() * empty));
    fragColor = finiteOr(vec4(clamp(next, 0.0, 1.0), 0.0, 1.0), vec4(1.0, 0.0, 0.0, 1.0));
}

// Quanta (26 Oct 2026, docs/design/feedback-modes.md): the trails' light carried by a wave that
// moves as a quantum particle's does (Schroedinger 1926), so bright parts spread out in rippling
// fringes, run through gaps and bounce off walls, and come back together where the walls focus
// them. The wave (uSide, 180 cells high: red its real part, green its imaginary part, blue its
// light as the last step left it, for the stage pass to read smoothly between cells)
// is stepped on by Visscher's 1991 scheme, which keeps it from blowing up: the real part on from
// the imaginary part (uPart 1), then the imaginary part from the new real part (uPart 2), each
// through H = -1/2 laplacian + V, a grid cell the unit. On the last step of a pass the wave's
// light (its size squared) is pulled towards the memory's brightness, uFeed of the way, keeping
// its phase, so the picture keeps feeding it; first in each pass the wave is softened a little
// towards its neighbours (uPart 3, uSmooth of the way). Joined after common.glsl; drawn by
// engine_trails.cpp quantaSide one half step a draw. Uniforms: uFlavour (the potential V: 0
// Hills: the new picture's bright parts are soft hills the wave flows round and over (the
// trails' own light as the hills fed the wave's light back into itself, pass after pass, and it
// grew; a well, the other way, pulled it into points that burn); 1 Walls: the new
// picture's dark parts are walls, so the wave runs in its shapes; 2 Bowl: a round bowl about the
// middle, flat-bottomed and steep at the rim (r^4: a round bowl, r^2, focuses the whole screen
// into its middle every few seconds), so the light sloshes in and out; 3 Tunnel: thin round
// walls a seventh of the screen apart, which the wave tunnels through, part reflected), uWell
// (the potential's strength), uDt (the time of a step), uPart, uFeed, uTexel (one wave cell),
// uAspect, uStart (1: no wave yet: the memory's, with no phase).
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSide;
uniform sampler2D uMemory;
uniform sampler2D uNew;
uniform int uFlavour;
uniform float uWell;
uniform float uDt;
uniform int uPart;
uniform float uFeed;
uniform float uSmooth;
uniform vec2 uTexel;
uniform int uStart;

// The potential at uv (held between 0 and 2: higher, the wave turns too fast for the steps to
// carry its light truly, and the bowl and the tunnel gain light).
float potential(vec2 uv) {
    float v;
    if (uFlavour == 0) {
        v = 2.0 * uWell * lum(texture(uNew, uv).rgb);
    } else if (uFlavour == 1) {
        v = 3.0 * uWell * (1.0 - smoothstep(0.05, 0.25, lum(texture(uNew, uv).rgb)));
    } else {
        vec2 q = (uv - 0.5) * vec2(uAspect, 1.0);
        float r = length(q);
        v = uFlavour == 2 ? 8.0 * uWell * r * r * r * r : 3.0 * uWell * smoothstep(0.85, 1.0, cos(kTurn * r * 7.0));
    }
    return clamp(v, 0.0, 2.0);
}

vec2 waveAt(vec2 uv) { return texture(uSide, uv).rg; }

// The memory's brightness at uv, softened over a cell either way: the wave is fed no detail
// finer than it can carry, which would otherwise run off fastest and fill the screen with speckle.
float memoryAt(vec2 uv) {
    float sum = 0.4 * lum(texture(uMemory, uv).rgb);
    sum += 0.15 * lum(texture(uMemory, uv + vec2(uTexel.x, 0.0)).rgb) + 0.15 * lum(texture(uMemory, uv - vec2(uTexel.x, 0.0)).rgb);
    sum += 0.15 * lum(texture(uMemory, uv + vec2(0.0, uTexel.y)).rgb) + 0.15 * lum(texture(uMemory, uv - vec2(0.0, uTexel.y)).rgb);
    return max(sum, 0.0);
}

// H applied to one part of the wave (0 real, 1 imaginary) at vUV; off the edge the wave is zero.
float hamiltonian(int part) {
    float here = waveAt(vUV)[part];
    float sum = 0.0;
    vec2 n[4] = vec2[4](vec2(uTexel.x, 0.0), vec2(-uTexel.x, 0.0), vec2(0.0, uTexel.y), vec2(0.0, -uTexel.y));
    for (int i = 0; i < 4; ++i) {
        vec2 uv = vUV + n[i];
        if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) sum += waveAt(uv)[part];
    }
    return -0.5 * (sum - 4.0 * here) + potential(vUV) * here;
}

void main() {
    if (uStart != 0) {
        float l = memoryAt(vUV);
        fragColor = vec4(sqrt(l), 0.0, l, 1.0);
        return;
    }
    vec3 was = texture(uSide, vUV).rgb;
    vec2 w = was.rg;
    float light = was.b;
    if (uPart == 3) {
        // Once a pass the wave is softened a little towards its neighbours, so the finest
        // ripples (a cell or two across) fade instead of piling up as speckle.
        vec3 sum = vec3(0.0);
        float count = 0.0;
        vec2 n[4] = vec2[4](vec2(uTexel.x, 0.0), vec2(-uTexel.x, 0.0), vec2(0.0, uTexel.y), vec2(0.0, -uTexel.y));
        for (int i = 0; i < 4; ++i) {
            vec2 uv = vUV + n[i];
            if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
                sum += texture(uSide, uv).rgb;
                count += 1.0;
            }
        }
        vec3 soft = mix(was, sum / max(count, 1.0), uSmooth);
        w = soft.rg;
        light = soft.b;
    } else if (uPart == 1) {
        w.x += uDt * hamiltonian(1);
    } else {
        // The light is the real part squared plus the imaginary parts half a step either side
        // multiplied, which the scheme keeps exactly; the plain size squared mixes parts half a
        // step apart and creeps up as the wave breaks into finer fringes.
        float next = w.y - uDt * hamiltonian(0);
        light = w.x * w.x + w.y * next;
        w.y = next;
        if (uFeed > 0.0) {
            // The light pulled towards the memory's: pulling the size towards its square root
            // instead loses light wherever fringes move, pass after pass.
            float now = max(light, 0.0), want = mix(now, memoryAt(vUV), uFeed);
            w = now > 1e-8 ? w * sqrt(want / now) : vec2(sqrt(want), 0.0);
            light = want;
        }
    }
    fragColor = vec4(w, light, 1.0);
}

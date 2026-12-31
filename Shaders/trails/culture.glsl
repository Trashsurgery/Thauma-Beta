// Culture's life: a kept picture of one field f, 0..1 (red), 270 texels high whatever the picture's
// size, stepped by Stephan Rafler's continuous Life ("Generalization of Conway's 'Game of Life' to a
// continuous domain - SmoothLife", 2011). For every texel, m is the mean of f over a disc of radius
// ri and n the mean over the ring from ri to ra = 3 ri, each with a one-texel soft edge so the
// sums change smoothly as the radius does. The new state comes from
//
//     sigma1(x, a, alpha) = 1 / (1 + exp(-(x - a) * 4 / alpha))
//     sigma2(x, a, b)     = sigma1(x, a, alpha_n) * (1 - sigma1(x, b, alpha_n))
//     sigmam(x, y, m)     = x * (1 - sigma1(m, 0.5, alpha_m)) + y * sigma1(m, 0.5, alpha_m)
//     s(n, m)             = sigma2(n, sigmam(b1, d1, m), sigmam(b2, d2, m))
//
// with birth between b1 and b2 and survival between d1 and d2, by the paper's smooth step
// f <- f + dt (2 s(n, m) - 1), held to 0..1. Uniforms: uBirth (b1, b2), uDeath (d1, d2), uAlpha
// (alpha_n, alpha_m), uRadius (ra, texels), uDt, uMemory and uInject (the memory's bright parts
// bring life: f is lifted toward 1 by this share of their brightness each step), uStart (1: the
// start state: a fixed scatter of live squares, a hash of each square, and wherever the memory is
// bright).
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uMemory;
uniform sampler2D uSide;
uniform vec2 uTexel;
uniform vec2 uBirth;
uniform vec2 uDeath;
uniform vec2 uAlpha;
uniform float uRadius;
uniform float uDt;
uniform float uInject;
uniform int uStart;

float brightHere() { return smoothstep(0.25, 0.6, lum(texture(uMemory, vUV).rgb)); }

float sigma1(float x, float a, float alpha) { return 1.0 / (1.0 + exp(-(x - a) * 4.0 / alpha)); }
float sigma2(float x, float a, float b) { return sigma1(x, a, uAlpha.x) * (1.0 - sigma1(x, b, uAlpha.x)); }
float sigmam(float x, float y, float m) { float w = sigma1(m, 0.5, uAlpha.y); return x * (1.0 - w) + y * w; }

void main() {
    if (uStart == 1) {
        float square = step(cellRandom(ivec2(gl_FragCoord.xy / max(2.0, uRadius)), 503u), 0.25);
        fragColor = vec4(max(square, brightHere()), 0.0, 0.0, 1.0);
        return;
    }
    float ra = uRadius, ri = uRadius / 3.0;
    int reach = int(ceil(ra + 0.5));
    float inner = 0.0, innerArea = 0.0, ring = 0.0, ringArea = 0.0;
    for (int y = -reach; y <= reach; ++y)
        for (int x = -reach; x <= reach; ++x) {
            float d = length(vec2(x, y));
            float wIn = clamp(ri + 0.5 - d, 0.0, 1.0);
            float wOut = clamp(ra + 0.5 - d, 0.0, 1.0) - wIn;
            if (wIn + wOut <= 0.0) continue;
            float f = texture(uSide, vUV + vec2(x, y) * uTexel).r;
            inner += wIn * f;
            innerArea += wIn;
            ring += wOut * f;
            ringArea += wOut;
        }
    float m = inner / max(innerArea, 1e-6), n = ring / max(ringArea, 1e-6);
    float s = sigma2(n, sigmam(uBirth.x, uDeath.x, m), sigmam(uBirth.y, uDeath.y, m));
    float f = texture(uSide, vUV).r;
    f = uDt >= 1.0 ? s : clamp(f + uDt * (2.0 * s - 1.0), 0.0, 1.0);  // a step of 1 or more: the paper's discrete step, f = s
    f = mix(f, 1.0, min(1.0, uInject * brightHere()));
    if (uKnobDE.x != 0.0) {
        // Knob D "ghosts" (15 Nov 2026, docs/design/stage-rework/culture.md): green keeps the dead part,
        // where life was last step (the living part then, or its ghost) a little fainter, less what lives
        // now, halving in 2 steps just off the middle, about 7 halfway either way and 23 at the knob's
        // ends (about 0.4 s at the plain pace). Only the dead part, so the draw finds no ghost round a
        // living creature's soft edge. Life reads only red, so a ghost never feeds life. At rest green stays 0.
        float halve = 2.0 * exp2(1.75 * min(abs(uKnobDE.x), 2.0));
        vec2 was = texture(uSide, vUV).rg;
        float ghost = max(max(smoothstep(0.3, 0.7, was.r), was.g) * exp2(-1.0 / halve) - smoothstep(0.3, 0.7, f), 0.0);
        fragColor = finiteOr(vec4(f, ghost, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
        return;
    }
    fragColor = finiteOr(vec4(f, 0.0, 0.0, 1.0), vec4(0.0, 0.0, 0.0, 1.0));
}

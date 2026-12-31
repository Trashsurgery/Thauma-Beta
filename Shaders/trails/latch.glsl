// Latch (26 Oct 2026, docs/design/feedback-modes.md): each spot of the trails holds its colour
// the way a magnet holds its pole (a relay per pixel, after Preisach 1935). The kept state (uSide)
// sits on one of a ladder of brightness levels (uStep apart) and stays there while the memory
// (uMemory) moves within three quarters of a step of it; pushed further, it snaps towards the
// level nearest the memory and stays there. A slow relax pulls it towards the memory meanwhile.
// So the trails turn into hard-edged stains of a few brightnesses that keep their place until
// something brighter or darker passes. Joined after common.glsl; drawn each pass by
// engine_trails.cpp latchSide into the state's other picture. Uniforms: uFlavour (0 Light: the
// brightness latches, the colour follows; 1 Colour: red, green and blue latch each alone, so the
// stains go rainbow; 2 Up only: only ever snaps up, and starts on the level above; 3 Domains: a
// spot latches to its neighbourhood's level, and flips more easily where its neighbours are
// flipping, so stains grow as blobs), uSnap (the share of the way to the new level each pass),
// uStep (the ladder's step, in brightness), uRelax (the share of the way to the memory each
// pass), uFollow (Light: the share of the colour taken each pass), uTexel (one texel), uStart (1:
// no state yet: the memory snapped towards its level).
out vec4 fragColor;

uniform vec2 uKnobDE;  // the stage's knobs D and E, -2..2, 0 at rest (15 Nov 2026, docs/design/stage-rework.md)
uniform sampler2D uSide;
uniform sampler2D uMemory;
uniform int uFlavour;
uniform float uSnap;
uniform float uStep;
uniform float uRelax;
uniform float uFollow;
uniform vec2 uTexel;
uniform int uStart;

// The level a brightness snaps to: the nearest rung (Up only: the one above).
float rung(float l) { return (uFlavour == 2 ? ceil(l / uStep) : floor(l / uStep + 0.5)) * uStep; }

// Whether the memory at uv is pushing past its state's hold.
bool pushing(vec2 uv) { return abs(lum(texture(uMemory, uv).rgb) - lum(texture(uSide, uv).rgb)) > 0.75 * uStep; }

// What the memory at uv snaps to: its colour at the level's brightness (Colour: each channel on
// its own ladder; Domains: the neighbourhood's colour and level).
vec3 target(vec2 uv) {
    vec3 x = texture(uMemory, uv).rgb;
    if (uFlavour == 3) {
        vec3 sum = vec3(0.0);
        for (int j = -1; j <= 1; ++j)
            for (int i = -1; i <= 1; ++i) sum += texture(uMemory, uv + vec2(i, j) * 3.0 * uTexel).rgb;
        x = sum / 9.0;
    }
    if (uFlavour == 1) return floor(x / uStep + 0.5) * uStep;
    float l = lum(x);
    return l > 1e-4 ? x * (rung(l) / l) : vec3(0.0);
}

void main() {
    vec3 x = texture(uMemory, vUV).rgb;
    if (uStart != 0) {
        fragColor = vec4(max(mix(x, target(vUV), uSnap), vec3(0.0)), 1.0);
        return;
    }
    vec3 s = texture(uSide, vUV).rgb;
    float hold = 0.75 * uStep;
    if (uFlavour == 3) {
        // Domains: each neighbour pushing past its hold lowers this spot's, to a third.
        float n = 0.0;
        for (int j = -1; j <= 1; ++j)
            for (int i = -1; i <= 1; ++i)
                if ((i != 0 || j != 0) && pushing(vUV + vec2(i, j) * 2.0 * uTexel)) n += 1.0;
        hold *= 1.0 - 0.67 * n / 8.0;
    }
    vec3 held = s;
    if (uFlavour == 1) {
        // Each colour alone.
        vec3 flip = step(vec3(hold), abs(x - s));
        held = mix(s, target(vUV), flip * uSnap);
    } else {
        float lx = lum(x), ls = lum(s);
        bool up = lx > ls + hold, down = lx < ls - hold && uFlavour != 2;
        if (up || down) {
            held = mix(s, target(vUV), uSnap);
        } else if (uFlavour == 0 && lx > 1e-4) {
            // The colour follows at the held brightness.
            held = mix(s, x * min(ls / lx, 4.0), uFollow);
        }
    }
    held = mix(held, x, uRelax);
    fragColor = vec4(max(held, vec3(0.0)), 1.0);
}

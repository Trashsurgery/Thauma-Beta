#version 330 core
// Shape program, part 1: helpers every shape type shares.
// The engine joins: common.glsl, one file per type, then main.glsl.

const float kTurn = 6.28318530718;
const float kHalfTurn = 3.14159265359;
// Shape clocks wrap at kLoop. Motion uses whole cycles of it, so the wrap never shows.
const float kLoop = 1024.0;

uniform sampler2D uSound;  // 512 samples of the sound input, -1..1

// The own knobs C (x) to F (w) of the type being drawn, each 0..1, set by main.glsl before a type's
// function is called. A knob at its rest is there exactly (0.0, 0.5 or 1.0): `if (gMore.x > 0.0)` keeps the
// knob's work, and its cost, out of a picture that does not use it (docs/design/shape-knobs.md).
vec4 gMore = vec4(0.0);

// Integer mixing with the MurmurHash3 finaliser constants.
uint mixBits(uint x) {
    x ^= x >> 16;
    x *= 0x85ebca6bu;
    x ^= x >> 13;
    x *= 0xc2b2ae35u;
    x ^= x >> 16;
    return x;
}

// 0..1 for a whole-number cell. Cells repeat every 64, so travel can wrap at 64 unseen.
float cellHash(ivec2 c, int salt) {
    uvec2 u = uvec2(c & 63);
    return float(mixBits(u.x + mixBits(u.y + mixBits(uint(salt) + 0x9e3779b9u))) >> 8) / 16777216.0;
}

float cellHash3(ivec3 c, int salt) {
    uvec3 u = uvec3(c & 63);
    return float(mixBits(u.x + mixBits(u.y + mixBits(u.z + mixBits(uint(salt))))) >> 8) / 16777216.0;
}

vec2 easeCurve(vec2 f) { return f * f * f * (f * (f * 6.0 - 15.0) + 10.0); }

// Smooth value noise, 0..1, repeating every 64 units.
float smoothNoise(vec2 p) {
    vec2 i = floor(p);
    vec2 w = easeCurve(p - i);
    ivec2 c = ivec2(i);
    float a = cellHash(c, 3), b = cellHash(c + ivec2(1, 0), 3);
    float d = cellHash(c + ivec2(0, 1), 3), e = cellHash(c + ivec2(1, 1), 3);
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}

float smoothNoise3(vec3 p) {
    vec3 i = floor(p);
    vec3 f = p - i;
    vec3 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec3 c = ivec3(i);
    float n000 = cellHash3(c, 5), n100 = cellHash3(c + ivec3(1, 0, 0), 5);
    float n010 = cellHash3(c + ivec3(0, 1, 0), 5), n110 = cellHash3(c + ivec3(1, 1, 0), 5);
    float n001 = cellHash3(c + ivec3(0, 0, 1), 5), n101 = cellHash3(c + ivec3(1, 0, 1), 5);
    float n011 = cellHash3(c + ivec3(0, 1, 1), 5), n111 = cellHash3(c + ivec3(1, 1, 1), 5);
    float lower = mix(mix(n000, n100, w.x), mix(n010, n110, w.x), w.y);
    float upper = mix(mix(n001, n101, w.x), mix(n011, n111, w.x), w.y);
    return mix(lower, upper, w.z);
}

vec2 turn(vec2 p, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// A slow wave that makes a whole number of cycles per clock loop.
float loopWave(float clock, int cycles, float offset) {
    return sin(clock * float(cycles) * kTurn / kLoop + offset);
}

// Brightness of a line `width` thick at distance `d`, edge softened over about a pixel.
float lineOf(float d, float width, float aa) { return 1.0 - smoothstep(width, width + 1.5 * aa, d); }

// Distance from p to the segment a-b.
float segmentDistance(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a;
    float t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-9), 0.0, 1.0);
    return length(p - a - ab * t);
}

// A band of `width` (0..1 of a repeat) centred in each repeat, with a one-pixel edge.
float bandOf(float x, float width, float aa) {
    float d = width * 0.5 - abs(x - 0.5);
    return clamp(d / (1.5 * aa) + 0.5, 0.0, 1.0);
}

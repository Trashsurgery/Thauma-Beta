#version 330 core
// Helpers every trail and effect pass shares. The engine joins this file with a trail pass
// (carry, stage, join, block, paint) or with the effects' own parts.

const float kTurn = 6.28318530718;
const float kHalfTurn = 3.14159265359;
const vec3 kLuma = vec3(0.2126, 0.7152, 0.0722);

in vec2 vUV;
uniform float uAspect;  // width / height

// Picture coordinates (0..1) to the plane (screen heights from the centre) and back.
vec2 toPlane(vec2 uv) { return (uv - 0.5) * vec2(uAspect, 1.0); }
vec2 toUV(vec2 p) { return p / vec2(uAspect, 1.0) + 0.5; }

// Outside the picture the memory is black, so nothing smears in from the edges.
vec4 fetch(sampler2D t, vec2 uv) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
    return texture(t, uv);
}

// The windowed-sinc weight over three texels each side (the Lanczos kernel, a = 3).
float sincWeight(float x) {
    x = abs(x);
    if (x < 1e-4) return 1.0;
    if (x >= 3.0) return 0.0;
    float px = kHalfTurn * x;
    return 3.0 * sin(px) * sin(px / 3.0) / (px * px);
}

// A sharp read for loops that read their own picture again and again. Plain smooth reading
// softens a little every pass, so fine lines wash out after a second of copies; this reads
// six by six texels with a windowed-sinc weight, then keeps the result between the darkest and
// brightest of the four nearest texels, so it can never ring or build up on itself.
vec4 sharpFetch(sampler2D t, vec2 uv) {
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
    ivec2 size = textureSize(t, 0);
    vec2 f = uv * vec2(size) - 0.5;
    vec2 cell = floor(f);
    vec2 frac = f - cell;
    ivec2 base = ivec2(cell);
    float wx[6], wy[6];
    float sx = 0.0, sy = 0.0;
    for (int i = 0; i < 6; ++i) {
        wx[i] = sincWeight(frac.x - float(i - 2));
        wy[i] = sincWeight(frac.y - float(i - 2));
        sx += wx[i];
        sy += wy[i];
    }
    vec4 sum = vec4(0.0), lo = vec4(1e9), hi = vec4(-1e9);
    for (int j = 0; j < 6; ++j) {
        for (int i = 0; i < 6; ++i) {
            ivec2 c = base + ivec2(i - 2, j - 2);
            bool inside = c.x >= 0 && c.y >= 0 && c.x < size.x && c.y < size.y;
            vec4 v = inside ? texelFetch(t, c, 0) : vec4(0.0);  // outside the picture is black
            sum += wx[i] * wy[j] * v;
            if ((i == 2 || i == 3) && (j == 2 || j == 3)) {
                lo = min(lo, v);
                hi = max(hi, v);
            }
        }
    }
    return clamp(sum / (sx * sy), lo, hi);
}

// A loop picture holding something that is not a number (or is endless) would never recover,
// because every pass reads it again and spreads it; the loops write `instead` there.
vec4 finiteOr(vec4 c, vec4 instead) {
    return (any(isnan(c)) || any(isinf(c))) ? instead : c;
}

vec2 turn(vec2 p, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float lum(vec3 c) { return dot(max(c, vec3(0.0)), kLuma); }

// Integer mixing with the MurmurHash3 finaliser constants.
uint mixBits(uint x) {
    x ^= x >> 16;
    x *= 0x85ebca6bu;
    x ^= x >> 13;
    x *= 0xc2b2ae35u;
    x ^= x >> 16;
    return x;
}

// 0..1 for a whole-number cell.
float cellRandom(ivec2 c, uint salt) {
    return float(mixBits(uint(c.x) + mixBits(uint(c.y) + mixBits(salt + 0x6c8e9cf5u))) >> 8) / 16777216.0;
}

// Smooth value noise, 0..1.
float softNoise(vec2 p, uint salt) {
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 w = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    ivec2 c = ivec2(i);
    float a = cellRandom(c, salt), b = cellRandom(c + ivec2(1, 0), salt);
    float d = cellRandom(c + ivec2(0, 1), salt), e = cellRandom(c + ivec2(1, 1), salt);
    return mix(mix(a, b, w.x), mix(d, e, w.x), w.y);
}

// A swirling flow with no sources or sinks: the noise's slope turned a quarter turn.
vec2 swirl(vec2 p, float t, uint salt) {
    const float h = 0.05;
    vec2 q = p + vec2(t, -0.7 * t);
    float n0 = softNoise(q, salt);
    float nx = softNoise(q + vec2(h, 0.0), salt), ny = softNoise(q + vec2(0.0, h), salt);
    return vec2(ny - n0, n0 - nx) / h * 0.35;
}

// OkLab, from the published OkLab maths: lightness and two colour axes.
vec3 linearToLab(vec3 c) {
    c = max(c, vec3(0.0));
    vec3 cone = vec3(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b,
                     0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b,
                     0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b);
    cone = pow(cone, vec3(1.0 / 3.0));
    return vec3(0.2104542553 * cone.x + 0.7936177850 * cone.y - 0.0040720468 * cone.z,
                1.9779984951 * cone.x - 2.4285922050 * cone.y + 0.4505937099 * cone.z,
                0.0259040371 * cone.x + 0.7827717662 * cone.y - 0.8086757660 * cone.z);
}

vec3 labToLinear(vec3 lab) {
    vec3 cone = vec3(lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z,
                     lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z,
                     lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z);
    cone = cone * cone * cone;
    return max(vec3(4.0767416621 * cone.x - 3.3077115913 * cone.y + 0.2309699292 * cone.z,
                    -1.2684380046 * cone.x + 2.6097574011 * cone.y - 0.3413193965 * cone.z,
                    -0.0041960863 * cone.x - 0.7034186147 * cone.y + 1.7076147010 * cone.z),
               vec3(0.0));
}

// Turns a colour's hue, keeping how light it looks.
vec3 turnHue(vec3 c, float angle) {
    if (angle == 0.0 || max(c.r, max(c.g, c.b)) <= 0.0) return c;
    vec3 lab = linearToLab(c);
    lab.yz = turn(lab.yz, angle);
    return labToLinear(lab);
}

// Linear light to standard screen values and back (the sRGB curve).
vec3 toScreen(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), c));
}
vec3 fromScreen(vec3 s) {
    s = clamp(s, 0.0, 1.0);
    return mix(s / 12.92, pow((s + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), s));
}

// Squeezes the brightest channel smoothly towards the limit, keeping the colour's hue.
vec3 limitBrightness(vec3 c, float limit) {
    c = max(c, vec3(0.0));
    float peak = max(c.r, max(c.g, c.b));
    float knee = 0.6 * limit;
    if (peak <= knee) return c;
    float room = limit - knee;
    float squeezed = knee + room * (1.0 - exp(-(peak - knee) / room));
    return c * (squeezed / peak);
}

// The brush (after common.glsl and colour.glsl; docs/design/paint.md): how much paint one piece of a stroke lays at this point, blended over the
// paint picture as it stands.
//
// A line is laid as an airbrush lays it: the paint at a point is what the tip gives off while it passes over
// that point, added up as thicknesses (the logs of what still shows through). So a stroke is the same
// however many pieces the pen's points cut it into: no beads where two pieces meet, at any flow. A whole
// pass over a point adds up to exactly flow x the tip's edge, which is the old brush's own edge.
in vec2 at;
flat in vec4 vEnds;
flat in vec4 vWidths;
flat in vec4 vFeel;
flat in vec4 vTip;
flat in vec4 vPaint;
flat in vec3 vPicked;
out vec4 fragColor;

uniform float uBase;          // the brush's own radius, a full press
uniform int uTip;             // PaintTip (trails.h)
uniform int uFromPicture;
uniform float uSaturation;
uniform float uGrain;
uniform float uLines;         // the picture's height in pixels
uniform int uJob;             // 0 lays paint, 1 writes how long it holds
uniform float uHoldUntil;     // with uJob 1: seconds on the paint's own clock

const float kFull = 0.999;  // a pass never covers quite all: its log must stay a number

uint stirred(uint n) {  // by the golden ratio and its own upper bits (engine_paint.cpp, chance)
    n = (n ^ (n >> 15)) * 2654435769u + 1u;
    return (n ^ (n >> 15)) * 2654435769u + 1u;
}
float speck(vec2 p) {  // 0..1 for a whole-numbered place, the same every time
    uint n = stirred(stirred(uint(int(p.x))) + uint(int(p.y)));
    return float((n ^ (n >> 16)) & 0xffffffu) / 16777216.0;
}
float grain(vec2 p) {
    vec2 c = floor(p), f = p - c;
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(speck(c), speck(c + vec2(1.0, 0.0)), f.x), mix(speck(c + vec2(0.0, 1.0)), speck(c + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 turned(vec3 c, float by) {  // a colour's hue turned, round the greys
    float s = sin(by), k = cos(by), grey = (c.r + c.g + c.b) / 3.0;
    return max(c * k + (c.brg - c.gbr) * (s * 0.57735) + grey * (1.0 - k), vec3(0.0));
}

// How much paint a tip lays that is this full here (`edge`) for this share of a pass; `full`: for a whole pass, if any.
float lays(float edge, float share, vec2 brush, float flow, float paper, out float full) {
    full = 1.0;
    if (uGrain > 0.0) flow *= 1.0 - uGrain * (1.0 - smoothstep(0.42, 0.58, paper));
    if (uTip == 3) {  // spray: a grid of small dots, each there or not by chance; a denser pass has more of them
        float cell = 3.6 / 1080.0;
        vec2 g = at / cell + vFeel.w * 17.0, c = floor(g);
        float there = 1.0 - pow(1.0 - 0.6 * flow * edge, max(share, 0.0));
        float r = 0.22 + 0.26 * speck(c + 7.0);
        vec2 middle = vec2(0.5) + (0.5 - r) * (vec2(speck(c + 31.0), speck(c + 59.0)) * 2.0 - 1.0);
        float px = 1.0 / (uLines * cell);
        return speck(c) < there ? kFull * (1.0 - smoothstep(r - px, r + px, length(g - c - middle))) : 0.0;
    }
    float whole = flow * edge;
    if (uTip == 2) {  // bristles: hairs across the brush, each a little uneven along its way
        float hair = grain(vec2(brush.x * 11.0 + 40.0, 0.35 * (vTip.w + brush.y) + 90.0)) * 0.65 + 0.35 * grain(vec2(brush.x * 27.0 + 80.0, 3.0));
        whole = edge * smoothstep(0.0, 0.22, hair - mix(0.78, 0.30, flow));
    } else if (uTip == 4) {  // chalk: only the paper's high places take it
        whole = smoothstep(0.0, 0.16, paper - mix(0.85, 0.28, flow * edge));
    }
    full = whole;
    return 1.0 - pow(1.0 - min(whole, kFull), share);
}

void main() {
    bool line = vFeel.z < 0.0, square = uTip == 1;
    vec2 a = vEnds.xy, ab = vEnds.zw - a;
    float t = line ? clamp(dot(at - a, ab) / max(dot(ab, ab), 1e-12), 0.0, 1.0) : 1.0;
    float radius = mix(vWidths.x, vWidths.y, t), flow = mix(vWidths.z, vWidths.w, t);
    // In the tip's own frame, where it is a circle (or a square) of radius 1.
    vec2 squash = vec2(1.0, 1.0 / vTip.z) / radius;
    vec2 p = at - a, q = vec2(dot(p, vTip.xy), dot(p, vec2(-vTip.y, vTip.x))) * squash;
    vec2 l = vec2(dot(ab, vTip.xy), dot(ab, vec2(-vTip.y, vTip.x))) * squash;
    float soft = clamp(mix(vFeel.x, vFeel.y, t), 0.0, 1.0) + 1.5 / (uLines * radius * vTip.z);

    float edge, share, across, along;  // the tip's edge here, how much of a pass this is, and where in the brush (along: in uBase)
    if (line) {
        float len = max(length(l), 1e-6);
        vec2 u = l / len, side = vec2(-u.y, u.x);
        float s = dot(q, u), d = dot(q, side);
        float reach = square ? abs(side.x) + abs(side.y) : 1.0;
        across = d / reach;
        if (abs(across) >= 1.0) discard;
        // While the tip's middle is between these two places on the line, the tip lies over this point.
        float from, to;
        if (square) {
            vec2 w = max(abs(u), vec2(1e-6)), mid = q * sign(u + vec2(1e-12)) / w, half_ = 1.0 / w;
            from = max(mid.x - half_.x, mid.y - half_.y);
            to = min(mid.x + half_.x, mid.y + half_.y);
        } else {
            float h = sqrt(max(1.0 - d * d, 0.0));
            from = s - h;
            to = s + h;
        }
        if (to <= from) discard;
        share = max(min(to, len) - max(from, 0.0), 0.0) / (to - from);
        edge = 1.0 - smoothstep(1.0 - soft, 1.0, abs(across));
        along = s * length(ab) / (len * uBase);
    } else {
        float e = square ? max(abs(q.x), abs(q.y)) : length(q);
        if (e >= 1.0) discard;
        edge = 1.0 - smoothstep(1.0 - soft, 1.0, e);
        share = vFeel.z;
        across = q.x * radius / uBase;  // a dab's hairs stay where they are while it grows
        along = q.y * radius * vTip.z / uBase;
    }

    float paper = 0.0;  // rough paper, which stays where it is on the picture
    if (uGrain > 0.0 || uTip == 4) paper = 0.55 * grain(at * 1080.0 / 3.4) + 0.45 * grain(at * 1080.0 / 9.0 + 50.0);
    float full, cover = lays(edge, share, vec2(across, along), flow, paper, full);
    if (!line && vWidths.z > 0.0) {  // a touch that has grown: only what is missing to it
        float e = (square ? max(abs(q.x), abs(q.y)) : length(q)) * radius / vWidths.x, before = clamp(vFeel.x, 0.0, 1.0) + 1.5 / (uLines * vWidths.x * vTip.z), none;
        if (e < 1.0) cover = 1.0 - (1.0 - cover) / (1.0 - lays(1.0 - smoothstep(1.0 - before, 1.0, e), share, vec2(across, along), vWidths.z, paper, none));
    }
    if (cover <= 0.0) discard;
    if (uJob == 1) {
        if (full < 0.04) discard;  // by the whole pass: one slow or soft piece of it lays next to nothing
        fragColor = vec4(uHoldUntil);
        return;
    }
    vec3 colour = uFromPicture != 0 ? turned(vPicked, mix(vPaint.x, vPaint.y, t)) * mix(vPaint.z, vPaint.w, t) : shapeColour(1.0, mix(vPaint.x, vPaint.y, t), uSaturation, mix(vPaint.z, vPaint.w, t));
    fragColor = vec4(colour * cover, cover);
}

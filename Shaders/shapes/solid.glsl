// Solid: a turning pyramid, cube, diamond or twenty-sided ball, drawn in lines (docs/design/solid.md).
// Knob A picks the solid and grows one into the next, knob B tilts it, travel spins it. Its own knobs C and D
// are Globe's: weight, far side.
//
// No edge is drawn by itself. Each of the four is what flat cuts leave of a ball, and the cuts are the same few all
// the way: three pairs make the cube, four pairs the diamond, one side of each of those four the pyramid, and six pairs
// more, with the diamond's, the twenty sides. From one solid to the next only the cuts move, so whatever lies between is
// a solid too, and costs the same. A pixel's line of sight goes in through the last cut it meets and out through the
// first; the line nearest to it is where another cut crosses one of those two sides.
const float kSolidSize = 0.8;  // from the middle to a corner, as Globe's radius
const float kSolidEye = 2.6;   // how far away it is seen from: the near side a little bigger
const float kSolidRim = 0.876;  // the furthest out a corner can show: 0.8284 (half way to the diamond) / sqrt(1 - (0.8284 / eye)^2)

// The ten pairs of cuts at most: which way each faces, and one number each for `four`, `a` and `b`.
struct SolidPairs {
    vec4 four;
    vec3 a, b;
};
const vec3 kSolidFour0 = vec3(0.57735027), kSolidFour1 = vec3(0.57735027, -0.57735027, -0.57735027);
const vec3 kSolidFour2 = vec3(-0.57735027, 0.57735027, -0.57735027), kSolidFour3 = vec3(-0.57735027, -0.57735027, 0.57735027);
const float kSolidWide = 0.93417236, kSolidThin = 0.35682209;

// How far p lies along each of them.
SolidPairs solidAlong(vec3 p, bool ball) {
    vec4 four = 0.57735027 * vec4(p.x + p.y + p.z, p.x - p.y - p.z, p.y - p.x - p.z, p.z - p.x - p.y);
    if (!ball) return SolidPairs(four, p, vec3(0.0));
    return SolidPairs(four, kSolidWide * p.zxy + kSolidThin * p.yzx, kSolidWide * p.zxy - kSolidThin * p.yzx);
}

struct Solid {
    bool ball;               // the six more are in, the cube's three out
    float up, down, more;    // how far out the four's two sides stand, and the others
    vec3 right, top, eye;    // the picture's axes and the viewer, as the solid sees them
    SolidPairs from;         // the viewer, along each pair
};

// One side of the solid: which way it faces, how fast a line of sight climbs along that way, and how far in front of the
// viewer it stands (below 0 = the viewer is on its outer side, so it is a near side; above 0 = a far one).
struct SolidSide {
    vec3 way;
    float ray, room;
};
struct SolidSight {
    SolidSide near, far;
};

// Of the near sides the line of sight goes in through the one it meets last, of the far sides out through the one it meets
// first. A side is met after room / ray; the two are compared the other way up, so that a side it never meets sorts right.
// A side seen edge-on, to a hair (a thirtieth of a pixel at Frequency 4), is a far one for every pixel alike: its own room
// is no more than rounding noise.
void solidMeet(SolidSide side, inout SolidSight s) {
    if (side.room < -1e-4) {
        if (side.ray * s.near.room < s.near.ray * side.room) s.near = side;
        return;
    }
    side.room = max(side.room, 1e-4);
    if (side.ray * s.far.room > s.far.ray * side.room) s.far = side;
}

void solidCut(float from, float ray, float up, float down, vec3 way, inout SolidSight s) {
    solidMeet(SolidSide(way, ray, up - from), s);
    solidMeet(SolidSide(-way, -ray, down + from), s);
}

SolidSight solidSight(SolidPairs along, Solid g) {
    SolidSight s = SolidSight(SolidSide(vec3(0.0), -1.0, -1e-9), SolidSide(vec3(0.0), -1.0, 1e-9));
    solidCut(g.from.four.x, along.four.x, g.up, g.down, kSolidFour0, s);
    solidCut(g.from.four.y, along.four.y, g.up, g.down, kSolidFour1, s);
    solidCut(g.from.four.z, along.four.z, g.up, g.down, kSolidFour2, s);
    solidCut(g.from.four.w, along.four.w, g.up, g.down, kSolidFour3, s);
    if (g.ball) {
        solidCut(g.from.a.x, along.a.x, g.more, g.more, vec3(0.0, kSolidThin, kSolidWide), s);
        solidCut(g.from.a.y, along.a.y, g.more, g.more, vec3(kSolidWide, 0.0, kSolidThin), s);
        solidCut(g.from.a.z, along.a.z, g.more, g.more, vec3(kSolidThin, kSolidWide, 0.0), s);
        solidCut(g.from.b.x, along.b.x, g.more, g.more, vec3(0.0, -kSolidThin, kSolidWide), s);
        solidCut(g.from.b.y, along.b.y, g.more, g.more, vec3(kSolidWide, 0.0, -kSolidThin), s);
        solidCut(g.from.b.z, along.b.z, g.more, g.more, vec3(-kSolidThin, kSolidWide, 0.0), s);
    } else {
        solidCut(g.from.a.x, along.a.x, g.more, g.more, vec3(1.0, 0.0, 0.0), s);
        solidCut(g.from.a.y, along.a.y, g.more, g.more, vec3(0.0, 1.0, 0.0), s);
        solidCut(g.from.a.z, along.a.z, g.more, g.more, vec3(0.0, 0.0, 1.0), s);
    }
    return s;
}

// The squared distance, in the picture, from a pixel on one side of the solid to the nearer of the two lines where one more
// pair crosses it. `at` is how far along the line of sight the side is, `per` 1 / the ray along it, `eye` the viewer's way
// along it; `r` is where a line lies, and what is further away is smaller: `size` there says by how much.
float solidCross(float from, float ray, float way, float lean, float up, float down, float at, float per, float eye) {
    if (1.0 - lean * lean < 0.01) return 1e9;  // the side itself, and the one behind it
    float here = from + at * ray, gap = up - here, other = down + here;
    float a = 1.0 - eye * eye, b = at * (way * eye - lean), c = at * at * (1.0 - way * way);  // size = a r r + 2 b r + c
    float r = at * ray * per;
    if ((gap - other) * ((a * r + 2.0 * b) * r + c) > 2.0 * gap * other * per * (a * r + b)) gap = -other;
    r += gap * per;
    return gap * gap / max((a * r + 2.0 * b) * r + c, 1e-9);
}

float solidNearest(SolidSide side, SolidPairs along, SolidPairs way, Solid g) {
    float per = 1.0 / side.ray, at = side.room * per, eye = dot(side.way, g.eye);
    SolidPairs lean = solidAlong(side.way, g.ball);
    float d = 1e9;
    d = min(d, solidCross(g.from.four.x, along.four.x, way.four.x, lean.four.x, g.up, g.down, at, per, eye));
    d = min(d, solidCross(g.from.four.y, along.four.y, way.four.y, lean.four.y, g.up, g.down, at, per, eye));
    d = min(d, solidCross(g.from.four.z, along.four.z, way.four.z, lean.four.z, g.up, g.down, at, per, eye));
    d = min(d, solidCross(g.from.four.w, along.four.w, way.four.w, lean.four.w, g.up, g.down, at, per, eye));
    d = min(d, solidCross(g.from.a.x, along.a.x, way.a.x, lean.a.x, g.more, g.more, at, per, eye));
    d = min(d, solidCross(g.from.a.y, along.a.y, way.a.y, lean.a.y, g.more, g.more, at, per, eye));
    d = min(d, solidCross(g.from.a.z, along.a.z, way.a.z, lean.a.z, g.more, g.more, at, per, eye));
    if (g.ball) {
        d = min(d, solidCross(g.from.b.x, along.b.x, way.b.x, lean.b.x, g.more, g.more, at, per, eye));
        d = min(d, solidCross(g.from.b.y, along.b.y, way.b.y, lean.b.y, g.more, g.more, at, per, eye));
        d = min(d, solidCross(g.from.b.z, along.b.z, way.b.z, lean.b.z, g.more, g.more, at, per, eye));
    }
    return sqrt(d);
}

vec3 solidRay(vec2 q, Solid g) { return q.x * g.right + q.y * g.top - kSolidEye * g.eye; }

// Beside the solid: the line where the way in and the way out meet. xy is its slope in the picture, z how far over it the
// pixel is (below 0 = outside).
vec3 solidOutline(SolidSight s, Solid g) {
    vec3 across = s.near.room * s.far.way - s.far.room * s.near.way;
    return vec3(dot(across, g.right), dot(across, g.top), s.near.room * s.far.ray - s.far.room * s.near.ray);
}

// How far a pixel beside the solid is from it, where that is less than `reach`: to the line it is over, or, past the end of
// that line, to the next one or the corner between them.
float solidBeside(vec2 q, vec3 line, Solid g, float reach) {
    vec2 off = -line.xy * line.z / max(dot(line.xy, line.xy), 1e-12);
    if (dot(off, off) > reach * reach) return 1e9;
    vec3 before = line;
    for (int i = 0; i < 4; ++i) {
        vec3 next = solidOutline(solidSight(solidAlong(solidRay(q + off, g), g.ball), g), g);
        float steep = max(dot(next.xy, next.xy), 1e-12);
        if (next.z > -1e-6 * sqrt(steep)) break;
        next.z -= dot(next.xy, off);
        off = -next.xy * next.z / steep;
        float over = line.z + dot(line.xy, off), under = before.z + dot(before.xy, off);
        if (over <= under) before = line;
        float det = next.x * before.y - next.y * before.x;  // 0 where the two lines run the same way
        if (min(over, under) < 0.0 && det * det > 1e-6 * steep * dot(before.xy, before.xy))
            off = vec2(before.z * next.y - next.z * before.y, next.z * before.x - before.z * next.x) / det;
        line = next;
    }
    return length(off);
}

vec3 solidTurned(vec3 p, vec2 tilt, vec2 spin, vec2 stand) {
    p.yz = vec2(tilt.x * p.y - tilt.y * p.z, tilt.y * p.y + tilt.x * p.z);
    p.xz = vec2(spin.x * p.x - spin.y * p.z, spin.y * p.x + spin.x * p.z);
    p.xy = vec2(stand.x * p.x - stand.y * p.y, stand.y * p.x + stand.x * p.y);
    p.xz = 0.70710678 * vec2(p.x - p.z, p.x + p.z);
    return p;
}

float shapeSolid(vec2 q, vec2 k, float travel, float clock, float aa) {
    float width = 0.006;
    if (gMore.x > 0.0) width = mix(0.006, 0.035, gMore.x);
    float reach = width + 1.5 * aa;
    if (dot(q, q) > (kSolidRim + reach) * (kSolidRim + reach)) return 0.0;
    float farSide = 0.35;
    if (gMore.y != 0.5) farSide = gMore.y < 0.5 ? 0.7 * gMore.y : mix(0.35, 1.0, 2.0 * gMore.y - 1.0);

    float pick = 3.0 * clamp(k.x, 0.0, 1.0);
    float lower = min(floor(pick), 2.0);
    float grown = smoothstep(0.25, 0.75, pick - lower);
    Solid g;
    g.ball = lower > 1.5;
    float pyramid = 0.0;
    if (lower < 0.5) {
        pyramid = 1.0 - grown;
        g.up = kSolidSize;
        g.down = kSolidSize * mix(0.33333333, 1.0, grown);
        g.more = kSolidSize * 0.57735027;
    } else if (!g.ball) {
        g.up = g.down = kSolidSize * mix(1.0, 0.57735027, grown);
        g.more = kSolidSize * mix(0.57735027, 1.0, grown);
    } else {
        g.up = g.down = kSolidSize * mix(0.57735027, 0.79465447, grown);
        g.more = kSolidSize * mix(kSolidWide, 0.79465447, grown);
    }
    float tilt = radians(70.528779) * (k.y - 0.5), spin = kTurn * travel + 0.5;
    vec2 tilted = vec2(cos(tilt), sin(tilt)), spun = vec2(cos(spin), sin(spin));
    vec2 stand = normalize(mix(vec2(1.0, 0.0), vec2(0.57735027, -0.81649658), pyramid));  // the pyramid on its foot
    g.right = solidTurned(vec3(1.0, 0.0, 0.0), tilted, spun, stand);
    g.top = solidTurned(vec3(0.0, 1.0, 0.0), tilted, spun, stand);
    g.eye = solidTurned(vec3(0.0, 0.0, 1.0), tilted, spun, stand);
    SolidPairs way = solidAlong(g.eye, g.ball);
    g.from = SolidPairs(kSolidEye * way.four, kSolidEye * way.a, kSolidEye * way.b);

    SolidPairs along = solidAlong(solidRay(q, g), g.ball);
    SolidSight s = solidSight(along, g);
    vec3 outline = solidOutline(s, g);
    if (outline.z < 0.0) return lineOf(solidBeside(q, outline, g, reach), width, aa);
    float v = lineOf(solidNearest(s.near, along, way, g), width, aa);
    if (farSide > 0.0 && v < farSide) v = max(v, farSide * lineOf(solidNearest(s.far, along, way, g), width, aa));
    return v;
}

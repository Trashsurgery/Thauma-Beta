// Polygon: nested triangles, squares, pentagons and on up to twelve sides, then circles
// (docs/design/polygon.md). Knob A sets the sides, one more every tenth of the knob; knob B pushes the
// middle of each side in, so the corners stand out as the points of a star. Travel makes the rings grow
// outwards. Its own knobs C to E are Cube's: ring width, rings, turn per ring. How many rings and where
// the last one ends are halo.glsl's sums (ringCount, ringAlone, ringsEnd).
//
// A pixel's distance is the size of the outline that runs through it, measured to the middle of a flat
// side, so ring for ring every polygon stands round the same circle. One side is always at the bottom.

// One whole number of sides: that number, half a side's angle, how far the star leans the sides over, and
// how much faster than a plain length its distance grows (1 while flat, about 5 on the sharpest star).
struct Outline {
    float sides, wedge, lean, steep;
};

// What is drawn: between two whole numbers their distances are mixed, so there is always one clean
// outline, and at the top of the knob a circle is mixed in.
struct Polygon {
    Outline low, high;
    float between, circle;
    bool whole;  // `low` and nothing else
};

Outline outlineOf(float sides, float star) {
    float wedge = kHalfTurn / sides;
    float lean = star * 0.8 * (0.5 * kHalfTurn - wedge);  // at 1 the points are thin, and never closed
    return Outline(sides, wedge, lean, cos(wedge) / cos(wedge + lean));
}

// How fast the distance grows outwards (x) and round (y), `around` turns on from the middle of the bottom
// side. It runs straight from the middle of each side to its corners, and the corners stay where the flat
// polygon has them. The distance itself is x times the length from the middle.
vec2 outlineSlope(float around, Outline o) {
    float side = fract(around * o.sides + 0.5) - 0.5;
    float a = abs(side) * 2.0 * o.wedge + o.lean;
    return o.steep * vec2(cos(a), side < 0.0 ? -sin(a) : sin(a));
}

// The distance (x), and how steep it is there (y): an edge has to be softened over that much more of it.
vec2 polygonAt(float r, float around, Polygon g) {
    vec2 slope = outlineSlope(around, g.low);
    if (g.whole) return vec2(r * slope.x, g.low.steep);
    if (g.between > 0.0) slope = mix(slope, outlineSlope(around, g.high), g.between);
    slope = mix(slope, vec2(1.0, 0.0), g.circle);
    return vec2(r * slope.x, length(slope));
}

float polygonMix(float low, float high, Polygon g) { return mix(mix(low, high, g.between), 1.0, g.circle); }

// The rings once each is turned by its own distance from the middle, as Cube's are (nest.glsl says why
// from ring 64 out they all turn alike, and what `closed` is). A pixel's distance lies between `near` and
// `far` whatever the turn, so only the rings in between are looked at, and the nearest edge wins.
float polygonRing(float r, float around, Polygon g, float middle, float width, float spread, float closed, float count, float aa) {
    vec2 d = polygonAt(r, around - spread * min(mix(middle, 0.5, closed), 64.0), g);
    float own = min(aa * d.y, 0.5);
    return clamp((0.5 * width - abs(d.x - middle)) / (1.5 * own) + 0.5, 0.0, 1.0) * ringsEnd(d.x, count, own);
}

float polygonTurned(float r, float around, Polygon g, float travel, float width, float spread, float closed, float count, float aa, float soft) {
    travel = fract(travel);
    float reach = 0.5 * width + 0.75 * soft;
    float near = r * polygonMix(cos(g.low.wedge), cos(g.high.wedge), g);
    float far = r * polygonMix(cos(g.low.lean) * g.low.steep, cos(g.high.lean) * g.high.steep, g);
    float v = 0.0;
    if (near < 64.0 + reach) {
        // Ring -1 is the one being born in the middle.
        int first = max(int(ceil(near - travel - 0.5 - reach)), -1);
        int last = int(floor(min(min(far, count + soft) + reach, 64.0) - travel - 0.5));
        for (int i = first; i <= last && v < 1.0; ++i)
            v = max(v, polygonRing(r, around, g, float(i) + 0.5 + travel, width, spread, closed, count, aa));
    }
    if (far + reach > 64.0) {
        float d = polygonAt(r, around - spread * mix(64.0, 0.5, closed), g).x;
        float middle = max(floor(d - travel), floor(64.0 - travel - 0.5) + 1.0) + 0.5 + travel;
        v = max(v, polygonRing(r, around, g, middle, width, spread, closed, count, aa));
    }
    return v;
}

float shapePolygon(vec2 q, vec2 k, float travel, float clock, float aa) {
    float r = length(q);
    float around = r > 1e-6 ? atan(q.y, q.x) / kTurn + 0.25 : 0.0;
    // Ten even steps: a triangle at 0, a square at a tenth, twelve sides at nine tenths, a circle at 1.
    float sides = 3.0 + 10.0 * min(k.x, 0.9);
    float low = min(floor(sides), 12.0);
    float between = smoothstep(0.25, 0.75, sides - low);
    float circle = smoothstep(0.9, 1.0, k.x);
    float star = k.y * (1.0 - circle);
    Polygon g = Polygon(outlineOf(low, star), outlineOf(min(low + 1.0, 12.0), star), between, circle, between == 0.0 && circle == 0.0);
    vec2 at = polygonAt(r, around, g);
    float own = min(aa * at.y, 0.5);
    float soft = min(aa * polygonMix(g.low.steep, g.high.steep, g), 0.5);  // the most any edge is softened, whatever its turn
    float blur = smoothstep(0.35, 0.8, aa * at.y);  // where the rings are finer than the picture: their average
    if (gMore.x == 0.5 && gMore.y == 0.0 && gMore.z == 0.5) return mix(bandOf(fract(at.x - travel), 0.5, own), 0.5, blur);
    // Cube's own three (shapeNest): C ring width (centre = half and half), D rings (0 = endless), E turn
    // per ring (centre = none, up to an eighth of a turn either way).
    float count = gMore.y > 0.0 ? ringCount(gMore.y) : 1e9;
    float alone = ringAlone(count);
    float widest = mix(0.95, 1.0 + 1.5 * soft, alone);
    float width = gMore.x < 0.5 ? mix(0.04, 0.5, 2.0 * gMore.x) : mix(0.5, widest, 2.0 * gMore.x - 1.0);
    float end = ringsEnd(at.x, count, own);
    float v;
    if (gMore.z == 0.5) {
        v = bandOf(fract(at.x - travel), width, own) * end;
    } else {
        float closed = alone * clamp(2.0 * gMore.x - 1.0, 0.0, 1.0);
        v = polygonTurned(r, around, g, travel, width, (gMore.z - 0.5) * 0.25, closed, count, aa, soft);
        blur *= 1.0 - (1.0 - g.circle) * smoothstep(0.0, 0.1, abs(gMore.z - 0.5));  // turned rings cross and leave gaps: another average (circles do not)
    }
    return mix(v, min(width, 1.0) * end, blur);
}

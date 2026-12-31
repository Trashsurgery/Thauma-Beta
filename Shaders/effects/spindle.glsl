// Spindle (two eyes): the picture flowing on a double spiral from one point into another, like the
// lines on a globe running between its poles. Two eyes sit either side of the middle; copies of the
// picture stream out of one, curve round and shrink into the other, smaller toward both. The place
// between the eyes is measured by w = log((z - A) / (z - B)), which sends the eyes to either end of
// an endless strip; the strip is tiled with copies on a slanted grid (one step of P along it with a
// slant of twist, and four copies round each eye), so the copies wind in spirals, and the flow slides
// the copies one step along the slant (a loxodromic Mobius flow, the eyes its fixed points). Every
// copy meets its neighbours mirrored, so there is no seam, and the clock wraps after two steps, where
// the copies stand as at nothing. Knob A separation (the eyes 0.16 to 0.9 screen heights apart),
// knob B twist (from rings round the eyes to tight spirals), knob C flow (its own clock: from still to
// one copy in four seconds), knob D repeats (few, long copies to many short ones). The amount fades it
// in. Thauma's own maths from the textbook: loxodromic Mobius transformations.
const float kSpindleAround = 4.0;   // copies round each eye (even, so the mirrored pairs close up)
#define kSpindleShow (0.9 * exp2((uDetail - 0.5) * 2.0))     // the share of the picture's width and height one copy shows
const float kSpindleNear = 0.02;    // screen heights: inside this the copies are tiny, so two reads are averaged

vec2 spindleFold(vec2 x) { return 1.0 - abs(1.0 - mod(x, 2.0)); }

vec3 spindleRead(vec2 z, vec2 A, vec2 B, float P, float tw) {
    vec2 u = z - A, v = z - B;
    // q = (z - A) / (z - B), then w = log q.
    vec2 q = vec2(u.x * v.x + u.y * v.y, u.y * v.x - u.x * v.y) / max(dot(v, v), 1e-9);
    vec2 w = vec2(0.5 * log(max(dot(q, q), 1e-12)), atan(q.y, q.x));
    // The grid's two steps: P * (1, tw) along the strip and 2 pi / kSpindleAround across it.
    float a = w.x / P - uPhase;
    float b = (w.y - w.x * tw) * kSpindleAround / kTurn;
    vec2 at = 0.5 + (spindleFold(vec2(b, a)) - 0.5) * kSpindleShow;
    // A copy showing more than the whole picture (Copy Coverage above about 0.58) reads it folded
    // back at its edges, not the edge smeared (spindle-1); inside the picture nothing changes.
    return texture(uPicture, spindleFold(at)).rgb;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float s = mix(0.08, 0.45, uKnob.x);
    vec2 A = vec2(-s, 0.0), B = vec2(s, 0.0);
    float tw = 1.2 * uKnob.y;
    float P = mix(3.0, 0.8, uKnob.w);
    vec2 z = toPlane(uv);
    vec3 full = spindleRead(z, A, B, P, tw);
    // Beside an eye the copies are tinier than a pixel: a second read half a pixel away calms them.
    if (min(length(z - A), length(z - B)) < kSpindleNear) {
        float px = 0.5 / (1080.0 * uPixelScale);
        full = 0.5 * (full + spindleRead(z + vec2(px, px), A, B, P, tw));
    }
    return fadeIn(base, full, uAmount);
}

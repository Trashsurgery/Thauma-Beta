// Fault (broken screens, reworked 15 Nov 2026 on Athron's "abandon it, make it shattered screens"):
// the picture seen through a smashed screen. On top, the cover glass: one to four impacts, each a
// spider web of straight cracks running out from it, rings of shorter cracks joining them, and a
// crushed white star where it was hit; every shard between the cracks sits a little askew, so the
// picture slips across each crack and splits into its colours there. Under the glass, the panel
// itself is broken in the way its kind breaks (knob 6, screen):
//   LCD:  black liquid crystal leaking out of each impact and down the cracks, a rainbow fringe at
//         its edge, rings of pressure colour round it, and stuck columns and rows (a colour stuck
//         on or off, white, black, or a band of rainbow lines).
//   OLED: dead black patches with a hot green or magenta edge, colours gone wrong round them, and
//         bursts of thin flickering coloured rows right across the screen.
//   CRT:  thick glass over a tube: scan lines, the beam pulled toward the impact with its three
//         colours no longer meeting, purity stains, dim dead patches, collapsed bright scan lines
//         and torn bands that slide sideways.
//   LED wall: no glass; tiles near the hit die, lose a colour, show the wrong part of the picture
//         or hang crooked, the seams and each LED's dot show, and whole rows of tiles repeat the
//         one that failed.
//   Mixed: every impact a different kind, as if several screens were smashed together.
// Knob A damage (more impacts and bigger webs, each new impact growing in from nothing), knob B
// lines (up to 24 stuck lines and bands, at any damage), knob C seep (its own clock: still at the
// left; turned up, the leaks swell and creep, rows shimmer, torn bands slide), knob D seed (eight
// breaks), the fifth Crack Slip (how far the shards sit askew), knob 6 screen, knob 7 glass (how
// many cracks show), knob 8 bleed (how far the panel damage spreads), knob 9 hue (turns every
// colour the damage makes; none in the middle). The amount fades it in. Thauma's own maths; no
// outside code. One integer hash an impact, a crack, a ring piece and a line; every other number
// is a cheap step on from it.
const int kFaultImpacts = 4;
const float kFaultMostLines = 24.0;
const float kFaultTile = 1.0 / 16.0;  // an LED wall's tile, in screen heights
// Pixels of a 1080-line picture a shard slips (the fifth knob, Crack Slip): 3 at the middle, a
// sixteenth of that at the left and 48 at the right (fault-3).
#define kFaultCrackSlip (3.0 * pow(16.0, 2.0 * (uDetail - 0.5)))

// One mixed seed for item `i` of a lane of this break (lane 0 impacts, 1 lines, 2 cracks, 3 rings).
uint faultSeed(int i, uint lane) { return mixBits(uint(i + 64 * uChoice.w) * 0x9e3779b9u + lane * 0x632be5abu + 0x5eedu); }

// A quicker seed for the many small things (a crack, a ring piece, a shard): one multiply.
uint faultQuick(int i, uint lane) {
    uint x = uint(i) * 0x9e3779b9u + lane * 0x85ebca6bu + uint(uChoice.w) * 0xc2b2ae35u;
    x ^= x >> 15;
    x *= 0x2c1b3c6du;
    return x ^ (x >> 12);
}

// The next 0..1 from a seed: one multiply and add, its top 23 bits laid in a float's fraction
// (no int-to-float conversion, which a card does at a quarter of its usual pace).
float faultNext(inout uint s) {
    s = s * 747796405u + 2891336453u;
    return uintBitsToFloat((s >> 9) | 0x3f800000u) - 1.0;
}

// `k` bits of a hash (from bit `at` up) as 0..1 in steps of 1 / 2^k, laid in a float the same way.
float faultBits(uint h, int at, int k) { return uintBitsToFloat((((h >> at) & ((1u << k) - 1u)) << (23 - k)) | 0x3f800000u) - 1.0; }
float faultByte(uint h, int at) { return faultBits(h, at, 8); }

// How far impact `i` has grown in with damage: the first always there, the others each growing
// from nothing over a stretch of the knob, so turning damage never pops one in (fault-1).
float faultGrown(int i) {
    if (i == 0) return 1.0;
    float from = -0.1 + 0.25 * float(i);
    return smoothstep(from, from + 0.3, uKnob.x);
}

// Where impact `i` sits, with its seed stepped past those two numbers for the rest. Worked out
// from the knobs alone, so the card does it once for a whole group of pixels.
vec2 faultAnchor(int i, out uint s) {
    s = faultSeed(i, 0u);
    vec2 at = (vec2(faultNext(s), faultNext(s)) - 0.5) * vec2(uAspect * 0.85, 0.85);
    return i == 0 ? at * 0.55 : at;
}

// Which kind of screen impact `i` breaks: the knob's own, or one each when Mixed.
int faultKind(int i) {
    if (uChoice2.x < 4) return uChoice2.x;
    return (i + uChoice.w) & 3;  // both never negative
}

// Turns a colour about the grey line by the hue knob (none in the middle).
vec3 faultHue(vec3 c) {
    float a = kTurn * (uKnob2.w - 0.5);
    if (abs(a) < 1e-4) return c;
    vec3 k = vec3(0.57735);
    float co = cos(a), si = sin(a);
    return max(c * co + cross(k, c) * si + k * dot(k, c) * (1.0 - co), vec3(0.0));
}

// A thin film's colours, for rainbow fringes and pressure rings: x in bands.
vec3 faultFilm(float x) { return 0.5 + 0.5 * cos(kTurn * (x + vec3(0.0, 0.33, 0.67))); }

// The stuck colour as a screen draws it, red, green and blue stripes each a pixel of a 1080-line
// picture wide, averaged over the real pixel so it is the same at every size (fault-4).
vec3 faultStripesTo(float t) {
    float u = t - 3.0 * floor(t / 3.0);
    return vec3(floor(t / 3.0)) + vec3(clamp(u, 0.0, 1.0), clamp(u - 1.0, 0.0, 1.0), clamp(u - 2.0, 0.0, 1.0));
}
vec3 faultStripes(float x) {
    float a = x / uPixelScale, b = (x + 1.0) / uPixelScale;
    return (faultStripesTo(b) - faultStripesTo(a)) / (b - a);
}

// A scan line's light averaged over the real pixel (CRT): rows three 1080-line pixels apart.
float faultScan(float y) {
    float a = y / uPixelScale, b = (y + 1.0) / uPixelScale;
    // the integral of 0.5 + 0.5 cos(turn * t / 3)
    float ia = 0.5 * a + 0.75 / kHalfTurn * sin(kTurn * a / 3.0);
    float ib = 0.5 * b + 0.75 / kHalfTurn * sin(kTurn * b / 3.0);
    return (ib - ia) / (b - a);
}

// A zigzag of straight runs, -0.5 to 0.5: a crack's kinks.
float faultZig(float x) { return abs(fract(x) - 0.5) * 2.0 - 0.5; }

// A soft line of half-width w at distance d, drawn at least a real pixel wide and as much fainter.
float faultLine(float d, float w, float pixel) {
    float ww = max(w, pixel);
    return (w / ww) * (1.0 - smoothstep(0.5 * ww, 1.5 * ww, d));
}

// Ray number `j` taken round the impact's count. Every j asked for lies from 0 to under three
// counts (runEffect's f is from half a count to two and a half, and j is at most two either side),
// so two compares do what a remainder would, without a divide.
int faultWrap(int j, int rays) { return j >= 2 * rays ? j - 2 * rays : j >= rays ? j - rays : j; }

// Ray `j` of impact `i` (taken round its count): where it sits in shares of a turn, how far it
// reaches (0..1 of its range), a 0..1 that picks whether it leaks (and, from its lower bits,
// whether it shows), and its kinks' place: all from the bits of one hash (7, 7, 12 and 6 of
// them), as rays are looked up two or three times a pixel for each impact.
// (j comes as a float too, jf, which the caller already has: no conversion here.)
vec4 faultRay(int i, int j, float jf, int rays) {
    int jw = faultWrap(j, rays);
    uint s = faultQuick(i * 32 + jw, 2u);
    float q = jf + 0.33 * (2.0 * faultBits(s, 0, 7) - 1.0);
    float reach = faultBits(s, 7, 7);
    return vec4(q, reach * sqrt(reach), faultBits(s, 14, 12), faultBits(s, 26, 6));
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float pixel = 1.0 / (1080.0 * uPixelScale);  // a real pixel, in screen heights
    float dot_ = 1.0 / 1080.0;                    // a pixel of a 1080-line picture
    float glass = uKnob2.y, bleed = uKnob2.z;
    float clock = kTurn * uPhase;
    ivec2 px = ivec2(floor(uv * vec2(textureSize(uPicture, 0))));

    // ---- The glass and where the panel is hurt, impact by impact ----
    float crack = 0.0, glint = 0.0, haze = 0.0, crush = 0.0;
    float nearest = 1e9;      // distance to the nearest impact, in its own sizes
    float nearImpact = 0.1;   // and that impact's size
    int near = 0;
    vec2 slip = vec2(0.0);    // the dominant impact's shard: how far it sits askew
    float tilt = 0.0;         // and how its face catches the light
    float fate = 1.0;         // what became of the panel under it (low: hurt), and how near the hit it is
    float core = 0.0;
    vec2 sheen = vec2(0.0);   // the light sliding across its face
    float edge = 1e9;         // distance outside the panel damage (negative inside), screen heights
    float edgeSize = 0.1;     // the size of the damage that edge belongs to
    float bleedK = mix(0.6, 2.2, bleed);
    float hurt = 0.0;         // how near the damage, 1 at it and fading out: the most any impact gives
    float hurtEdge = 1e9;     // and that impact's own edge distance and blot size
    float hurtSize = 0.1;
    vec2 pull = vec2(0.0);    // toward the nearest impact, for the CRT's bent beam
    vec2 crackDir = vec2(1.0, 0.0);
    float crackNear = 1e9;
    int nearShard = -1;       // the nearest impact's shard: its ring band, its ray, and its ring step
    int nearRay = 0;
    float nearStep = 0.1;
    for (int i = 0; i < kFaultImpacts; ++i) {
        uint s;
        vec2 at = faultAnchor(i, s);
        float grown = faultGrown(i);
        if (grown <= 0.0) continue;  // not grown in yet: only its anchor, for the stuck lines
        float size = mix(0.14, 0.75, uKnob.x) * mix(0.75, 1.25, faultNext(s)) * grown;
        float raysF = 9.0 + floor(faultNext(s) * 7.0);
        int rays = int(raysF);
        float ringStep = mix(0.09, 0.16, faultNext(s));
        float spin = faultNext(s);
        float swell = 1.0 + 0.25 * (0.5 - 0.5 * cos(clock + kTurn * faultNext(s)));
        float blot = size * mix(0.06, 0.6, bleed) * swell;
        uint sw = s;  // the ragged edge's own three numbers come next, worked out only near it
        if (size <= 1e-4) continue;
        vec2 rel = p - at;
        float r = length(rel);
        float rn = r / size;
        if (rn < nearest) {
            nearest = rn;
            near = i;
            nearImpact = size;
            pull = -rel;
            nearShard = -1;  // its shard is worked out after the loop, once, if it has one
        }
        // The panel's damage: a ragged blot, creeping round on the clock (its tendrils below). Far
        // from it the ragged edge fades to a plain circle, so its waves are only worked out near.
        float blotEdge = r - blot;
        float near_ = 1.0 - smoothstep(blot * 2.0, blot * 3.0, r);
        if (r > size * 2.8) {
            if (blotEdge < edge) {
                edge = blotEdge;
                edgeSize = blot;
            }
            float hf = exp(-max(blotEdge, 0.0) / (max(blot, 1e-4) * bleedK));
            if (hf > hurt) {
                hurt = hf;
                hurtEdge = blotEdge;
                hurtSize = blot;
            }
            continue;
        }
        float a = atan(rel.y, rel.x);
        if (near_ > 0.0) {
            float wA = faultNext(sw), wB = faultNext(sw), wC = faultNext(sw);
            float ragged = 0.14 * sin(2.0 * a + kTurn * wA + 2.0 * clock) + 0.10 * sin(3.0 * a + kTurn * wB - clock)
                         + 0.06 * sin(5.0 * a + kTurn * wC + 3.0 * clock) + 0.03 * sin(11.0 * a + kTurn * wA - 2.0 * clock);
            blotEdge -= blot * ragged * near_;
        }
        // (a whole turn added, so every crack's number is positive)
        float f = (a / kTurn + spin + 1.0) * raysF;
        float fj0 = floor(f);
        int j0 = int(fj0);
        // Rays: the two either side of this angle, each up to a third of its share off even. The
        // pixel lies between them, so only they can be its nearest crack; a third ray is looked up
        // only when one of the two first tried is not on its side.
        vec4 rq0 = faultRay(i, j0, fj0, rays), rq1 = faultRay(i, j0 + 1, fj0 + 1.0, rays);
        int jl = j0, jr = j0 + 1;
        vec4 rl = rq0, rr = rq1;
        if (rq0.x > f) { jr = j0; rr = rq0; jl = j0 - 1; rl = faultRay(i, j0 - 1, fj0 - 1.0, rays); }
        else if (rq1.x <= f) { jl = j0 + 1; rl = rq1; jr = j0 + 2; rr = faultRay(i, j0 + 2, fj0 + 2.0, rays); }
        float tendril = 1e9;
        float ringReach = max(8.0 * dot_, 2.0 * pixel);  // how far off a ring piece's line it still counts
        bool ringsHere = r < size * 1.33 + ringReach;    // the ring pieces reach no farther (below)
        vec2 u = rel / max(r, 1e-6);  // toward the pixel; a ray's own direction is this turned back by its da
        vec2 turnL = vec2(1.0, 0.0), turnR = vec2(1.0, 0.0);
        // A leak down a ray runs out to tl. Off to its side it is never nearer than its distance
        // from the ray, at least sqrt(r^2 - tl^2) beyond tl, less its kinks and its own width; once
        // that is past the blot's own edge here, no leak can set this pixel's damage.
        float tl = blot * mix(1.2, 3.0, bleed);
        float leakFar = blotEdge + 0.013 * size + blot * 0.035 + 1.5 * dot_;
        bool leakHere = r <= tl || (leakFar > 0.0 && r * r - tl * tl <= leakFar * leakFar);
        for (int k = 0; k < 2; ++k) {
            vec4 ray = k == 0 ? rl : rr;
            float q = ray.x;
            float reach = size * mix(0.7, 2.8, ray.y);
            float da = (f - q) * kTurn / raysF;
            // Past this far from the impact a pixel is either beyond the ray's tip (its taper gone)
            // or farther to its side than the side test below lets through, so the ray does nothing
            // there; its turn is needed only for the ring pieces, inside 1.33 of the size. A ray the
            // panel leaks down (ray.z under 0.6) can still set how far the damage is off to its
            // sides where a leak can reach (leakHere), so there it goes on.
            float sideReach = 0.03 + 0.026 * size;  // the side test's reach (below)
            bool mayLeak = ray.z < 0.6 && leakHere;
            bool tip = !mayLeak && r * r > reach * reach + sideReach * sideReach;
            if (tip && !ringsHere) continue;
            float cd = cos(da), sd = sin(da);
            if (k == 0) turnL = vec2(cd, sd); else turnR = vec2(cd, sd);
            if (tip) continue;
            float along = r * cd;
            // Well off to one side of the ray (its kinks swing it 0.026 of the size at most) it draws
            // nothing and its haze is down to 6% of its own strength, under 0.7% of the picture at
            // full glass (about one code value); only a leak down it can still reach this far.
            bool leaks = mayLeak && along < tl;
            if (abs(r * sd) > sideReach && !leaks) continue;
            float h = fract(ray.z * 16.0), kink = ray.w * kTurn;
            // every crack shows near the hit when there is glass to break; farther out, more with glass
            float show = clamp((mix(0.3, 1.1, glass) + 0.6 * (1.0 - smoothstep(0.3, 1.0, along / size)) - h) * 6.0, 0.0, 1.0) * min(1.0, 4.0 * glass);
            float across = r * sd - size * (0.02 * faultZig(along / size * 2.0 + kink) + 0.006 * faultZig(along / size * 7.0 + 2.0 * kink));
            if (along > 0.0 && along < reach) {
                float taper = 1.0 - along / reach;
                float l = show * faultLine(abs(across), 1.6 * dot_ * (0.45 + taper), pixel) * (0.6 + 0.4 * taper);
                if (l > crack) {
                    crack = l;
                    crackDir = vec2(u.x * cd + u.y * sd, u.y * cd - u.x * sd);
                }
                crackNear = min(crackNear, abs(across) / max(show, 0.05));
                float hx = abs(across) / (8.0 * dot_);
                haze = max(haze, show * taper / (1.0 + hx * hx));
                // The panel leaks down some of the cracks near the impact.
                if (along < tl && ray.z < 0.6) tendril = min(tendril, abs(across) - (blot * 0.035 * (1.0 - along / tl) + 1.5 * dot_) * show);
            }
        }
        // Rings: short cracks from ray to ray, out to the web's edge; the shard is the piece between.
        int jlw = faultWrap(jl, rays);
        // past the last ring the shards are the long pieces between rays: one band, not more
        int inner = -1;  // until known: past the last ring (worked out below only where it is needed)
        // Outside the last ring (its pieces reach at most 1.15 x 1.15 of its radius) every piece is
        // inward of the pixel and too far to draw: past the last ring, and nothing to work out.
        if (ringsHere) {
            vec2 dl = vec2(u.x * turnL.x + u.y * turnL.y, u.y * turnL.x - u.x * turnL.y);
            vec2 dr = vec2(u.x * turnR.x + u.y * turnR.y, u.y * turnR.x - u.x * turnR.y);
            int jrw = faultWrap(jr, rays);
            int m0 = int(floor(pow(max(rn, 0.0) / ringStep, 1.0 / 1.4)));
            inner = min(max(m0 - 1, 0), int(floor(pow(1.15 / ringStep, 1.0 / 1.4))));
            for (int m = m0 - 1; m <= m0; ++m) {
                if (m < 0) continue;
                float rho = ringStep * pow(float(m) + 1.0, 1.4);
                if (rho > 1.15) break;
                uint sa = faultQuick(i * 1024 + jlw * 32 + m, 3u), sb = faultQuick(i * 1024 + jrw * 32 + m, 3u);
                // (each piece's numbers are bytes of its two hashes: its ends' places, then whether it shows)
                float ra = size * rho * mix(0.85, 1.15, faultByte(sa, 0)), rb = size * rho * mix(0.85, 1.15, faultByte(sb, 0));
                vec2 A = dl * ra, B = dr * rb, e = B - A;
                // which side of this ring piece the pixel lies: outside it counts one more band in
                float side = e.x * (rel.y - A.y) - e.y * (rel.x - A.x);
                if (side < 0.0) inner = m + 1;
                // Farther from its line than it draws (or than the colour split reads): nothing more.
                if (side * side > ringReach * ringReach * dot(e, e)) continue;
                float present = clamp((mix(0.25, 1.0, glass) + 0.5 * (1.0 - smoothstep(0.3, 0.8, rho)) - faultByte(sa, 8)) * 6.0, 0.0, 1.0)
                              * (1.0 - smoothstep(0.8, 1.15, rho)) * min(1.0, 4.0 * glass);
                float h = clamp(dot(rel - A, e) / max(dot(e, e), 1e-9), 0.0, 1.0);
                vec2 off = rel - A - e * h;
                float d = length(off);
                float l = present * faultLine(d, 1.3 * dot_, pixel);
                if (l > crack) {
                    crack = l;
                    crackDir = normalize(e + vec2(1e-6));
                }
                crackNear = min(crackNear, d / max(present, 0.05));
            }
        }
        // The crushed star where it was hit: fine bright splinters.
        float hit = size * 0.09;
        if (r < hit * 1.8) {
            // splinters: thin wedges round the hit, each its own length and light
            float wedge = (a / kTurn + spin + 1.0) * 70.0;
            float w0 = cellRandom(ivec2(int(floor(wedge)), i), 77u);
            float len = hit * mix(0.6, 1.8, w0);
            float sliver = 1.0 - abs(fract(wedge) - 0.5) * 2.0;
            float star = (1.0 - smoothstep(0.3 * len, len, r)) * mix(0.35, 1.0, sliver * w0);
            crush = max(crush, max(star, 1.0 - smoothstep(0.0, 0.35 * hit, r)) * mix(0.6, 1.0, glass));
        }
        if (i == near) {
            nearShard = inner >= 0 ? inner : int(floor(pow(1.15 / ringStep, 1.0 / 1.4)));
            nearRay = jlw;
            nearStep = ringStep;
        }
        float own = min(blotEdge, tendril);
        if (own < edge) {
            edge = own;
            edgeSize = blot;
        }
        float ho = exp(-max(own, 0.0) / (max(blot, 1e-4) * bleedK));
        if (ho > hurt) {
            hurt = ho;
            hurtEdge = own;
            hurtSize = blot;
        }
    }
    if (crush > 0.0) crack = max(crack, crush * 0.5);
    if (nearShard >= 0) {
        // The nearest impact's shard: how far it sits askew, how its face catches the light, what
        // became of the panel under it, and how near the hit it is.
        float rhoIn = nearStep * pow(float(nearShard), 1.4);
        uint ss = faultQuick(near * 4096 + nearRay * 64 + min(nearShard, 20), 4u);
        float ang = kTurn * faultNext(ss);
        // beyond the rings the long pieces slip less, and not at all where the cracks end
        float far = rhoIn > 1.0 ? 0.45 * (1.0 - smoothstep(1.2, 2.8, nearest)) : 1.0;
        slip = vec2(cos(ang), sin(ang)) * kFaultCrackSlip * dot_ * mix(0.4, 1.0, faultNext(ss)) * far * glass * 2.0;
        tilt = (faultNext(ss) - 0.5) * glass;
        fate = faultNext(ss);
        core = (1.0 - smoothstep(0.1, 0.65, rhoIn)) * smoothstep(0.0, 0.3, nearImpact);
        float sa_ = kTurn * faultNext(ss);
        sheen = vec2(cos(sa_), sin(sa_)) * (6.0 + 10.0 * faultNext(ss)) / max(nearImpact, 0.05);
    }

    // ---- Read the picture through the broken glass ----
    int kind = faultKind(near);
    float nearSize = max(edgeSize, 1e-3);
    vec2 read = p + slip;
    vec3 pic;
    if (kind == 2) {
        // CRT: the beam pulled toward the impact, its three colours no longer meeting there.
        float bend = hurt * mix(0.02, 0.08, bleed);
        read += pull * bend;
        vec2 apart = normalize(pull + vec2(1e-5)) * (2.0 + 10.0 * hurt * uKnob.x) * dot_;
        pic = vec3(texture(uPicture, toUV(read + apart)).r, texture(uPicture, toUV(read)).g, texture(uPicture, toUV(read - apart)).b);
    } else {
        pic = read == p ? base : texture(uPicture, toUV(read)).rgb;
        // The glass splits the light into its colours right at a crack, fading off it.
        float split = slip != vec2(0.0) ? 1.0 - smoothstep(2.0 * dot_, 6.0 * dot_, crackNear) : 0.0;
        if (split > 0.0) {
            vec2 n = vec2(-crackDir.y, crackDir.x) * 1.5 * dot_ * kFaultCrackSlip / 3.0;
            pic = mix(pic, vec3(texture(uPicture, toUV(read + n)).r, pic.g, texture(uPicture, toUV(read - n)).b), split);
        }
    }

    // ---- The panel, broken its own way ----
    float inside = kind == 3 ? 0.0 : 1.0 - smoothstep(-pixel, pixel, edge);
    if (kind == 0) {
        // LCD: pressure rings round the leak, the leak black with a slow marbled sheen, a rainbow
        // fringe at its edge, and its stuck stripes where it is thin.
        float rings = hurt * hurt * (1.0 - inside) * mix(0.15, 0.55, bleed);
        if (rings > 0.004) pic *= mix(vec3(1.0), 0.45 + 1.1 * faultHue(faultFilm(hurtEdge / (max(hurtSize, 1e-3) * 0.45) + uPhase)), rings);
        if (inside > 0.0) {
            float marble = softNoise(p * 30.0 + vec2(0.0, 0.3 * sin(clock)), 11u);
            vec3 ink = vec3(0.004, 0.004, 0.008) + faultHue(vec3(0.01, 0.0, 0.03)) * marble;
            pic = mix(pic, ink, inside);
            float thin = inside * (1.0 - smoothstep(0.0, 18.0 * dot_, -edge));
            pic = mix(pic, faultHue(vec3(0.1, 0.6, 1.0)) * faultStripes(float(px.x)) * 0.6, thin * 0.5);
        }
        float fringe = (1.0 - smoothstep(0.0, 4.0 * dot_, abs(edge + 2.0 * dot_)));
        if (fringe > 0.0) pic += faultHue(faultFilm(edge / (5.0 * dot_) + 0.2) * vec3(0.9, 0.8, 1.0)) * fringe * 0.7;
    } else if (kind == 1) {
        // OLED: the dead patch is truly black; its edge burns green or magenta; round it the
        // colours turn wrong and too strong.
        bool green = (near & 1) == 0;
        vec3 sick = mix(faultHue(green ? vec3(0.12, 0.0, 0.2) : vec3(0.0, 0.1, 0.05)),
                        faultHue(green ? vec3(0.35, 1.0, 0.45) : vec3(1.0, 0.3, 0.85)), sqrt(lum(pic)));
        float wrong = hurt * (1.0 - inside) * mix(0.3, 0.95, bleed);
        if (wrong > 0.004) pic = mix(pic, sick, wrong);
        vec3 burn = faultHue(green ? vec3(0.15, 1.0, 0.35) : vec3(1.0, 0.12, 0.8));
        float rim = exp(-max(edge, 0.0) / (5.0 * dot_)) * (1.0 - inside);
        pic = mix(pic, vec3(0.0), inside);
        pic += burn * rim * 1.4;
    } else if (kind == 2) {
        // CRT: purity stains round the impact, the dead patch a dim brown glow, scan lines over all.
        float stained = hurt * mix(0.3, 0.9, bleed);
        if (stained > 0.004) {
            float stainN = softNoise(p * 3.0 + vec2(float(near) * 7.0), 23u);
            vec3 stain = faultHue(mix(vec3(1.25, 0.55, 1.2), vec3(0.6, 1.25, 0.75), stainN));
            pic *= mix(vec3(1.0), stain, stained);
        }
        float dead = 1.0 - smoothstep(-nearSize * 0.3, nearSize * 0.05, edge);
        pic = mix(pic, pic * 0.06 + vec3(0.02, 0.014, 0.008), dead);
        float scan = faultScan(float(px.y));
        pic *= mix(1.0, 0.45 + 0.75 * scan, 0.35 + 0.4 * hurt);
    } else {
        // LED wall: no glass; the hit dents the wall's tiles. Near it tiles die, lose a colour,
        // show the wrong part of the picture or hang crooked; the seams between tiles show, and
        // each LED shows as its own dot.
        pic = texture(uPicture, uv).rgb;
        vec2 tc = floor(p / kFaultTile);
        vec2 local = p - tc * kFaultTile;
        float tr = cellRandom(ivec2(tc), 300u + uint(uChoice.w)), tr2 = cellRandom(ivec2(tc), 400u + uint(uChoice.w));
        float tileNear = length((tc + 0.5) * kFaultTile - (p + pull)) / max(nearImpact, 1e-3);
        float hitT = (1.0 - smoothstep(0.15, 1.25, tileNear)) * smoothstep(0.0, 0.25, nearImpact);
        float chance = hitT * mix(0.3, 0.95, bleed);
        if (tr < chance) {
            float w = tr / chance;
            vec3 one = vec3(equal(vec3(floor(tr2 * 3.0)), vec3(0.0, 1.0, 2.0)));  // which colour, as a mask
            if (w < 0.3) pic = vec3(0.0);
            else if (w < 0.55) pic = texture(uPicture, toUV(p + (vec2(tr2, fract(tr2 * 7.3)) - 0.5) * kFaultTile * 6.0)).rgb;
            else if (w < 0.75) pic *= 1.0 - one;
            else if (w < 0.9) pic = texture(uPicture, toUV(p + (vec2(tr2, fract(tr2 * 3.7)) - 0.5) * kFaultTile * 0.35 * (0.5 + glass))).rgb * 0.7;
            else pic = faultHue(vec3(0.0, 0.25, 0.9)) * (0.3 + lum(pic));
        }
        float seam = min(min(local.x, kFaultTile - local.x), min(local.y, kFaultTile - local.y));
        pic *= 1.0 - mix(0.25, 0.8, hitT) * faultLine(seam, 1.0 * dot_, pixel);
        // each LED a dot, six 1080-line pixels apart, its light kept the same on average
        vec2 led = fract(p / (6.0 * dot_)) - 0.5;
        float dotMask = 1.0 - smoothstep(0.25, 0.45, length(led));
        float showDots = hitT * smoothstep(0.6, 1.2, uPixelScale);
        pic *= mix(1.0, dotMask * 2.55, showDots);  // the dot covers about 0.39 of its cell
        // right at the hit the tiles are dead outright
        if (tileNear * nearImpact < edgeSize * 0.9) pic = vec3(0.0);
    }

    // ---- Shards whose piece of panel died with them (more near the hit, and with bleed) ----
    float doom = core * mix(0.15, 0.85, bleed) * min(1.0, 2.0 * glass);
    if (fate < doom && inside < 1.0 && kind != 3) {
        float which = fate / max(doom, 1e-4);
        vec3 dead;
        if (kind == 0) {
            // LCD: the polariser cracked (washed out white), the crystal turned (the negative), or dead.
            vec3 sc = toScreen(pic);
            dead = which < 0.35 ? mix(pic, vec3(0.85, 0.88, 0.9), 0.6) : which < 0.8 ? fromScreen(1.0 - sc) : pic * 0.05;
        } else if (kind == 1) {
            // OLED: dead black, or lit all one hot colour by the picture's light.
            dead = which < 0.55 ? vec3(0.0) : faultHue(vec3(0.2, 1.0, 0.45)) * (0.15 + 1.2 * lum(pic));
        } else {
            // CRT: thick glass gone milky.
            dead = mix(pic, vec3(0.55, 0.58, 0.6), 0.6);
        }
        pic = mix(pic, dead, 1.0 - inside);
    }

    // ---- Stuck lines and bands, each anchored at an impact, at any damage ----
    float count = kFaultMostLines * uKnob.y;
    // The four impacts' places, from the knobs alone, worked out once before the loop.
    uint unused;
    vec2 at0 = faultAnchor(0, unused), at1 = faultAnchor(1, unused), at2 = faultAnchor(2, unused), at3 = faultAnchor(3, unused);
    float nf = 0.0;  // n as a float, counted alongside it
    for (int n = 0; n < int(kFaultMostLines); ++n, nf += 1.0) {
        float show = clamp(count - nf, 0.0, 1.0);
        if (show <= 0.0) break;
        int anchor = n & (kFaultImpacts - 1);  // kFaultImpacts is 4
        vec2 at = anchor == 0 ? at0 : anchor == 1 ? at1 : anchor == 2 ? at2 : at3;
        // two quick hashes give a line its numbers, a byte or two each (the second only near it)
        uint h1 = faultQuick(n, 1u);
        float l0 = faultByte(h1, 0), wide = faultByte(h1, 24);
        float spreadN = uintBitsToFloat((((h1 >> 8) & 65535u) << 7) | 0x3f800000u) - 1.0;
        int lk = faultKind(anchor);
        bool across = lk == 2 || (lk == 1 ? l0 < 0.55 : lk == 3 ? l0 < 0.6 : l0 < 0.3);
        float spread = (spreadN - 0.5) * 0.7;
        float width = (wide < 0.6 ? 3.0 + 4.0 * wide / 0.6 : 12.0 + 40.0 * (wide - 0.6) / 0.4) * dot_;
        float pos = across ? at.y + spread * 0.6 : at.x + spread;
        float coord = across ? p.y : p.x;
        if (lk == 3) {
            // a row or column of tiles: snapped to the wall's grid, one or two tiles wide
            pos = (floor(pos / kFaultTile) + 0.5) * kFaultTile;
            width = kFaultTile * (wide < 0.7 ? 1.0 : 2.0);
        }
        // Far from this line (a CRT's line may wander 0.02 either way): nothing more to work out.
        if (abs(coord - pos) > 0.5 * width + 2.0 * pixel + (lk == 2 ? 0.02 : 0.0)) continue;
        uint h2 = faultQuick(n, 5u);
        float half_ = faultByte(h2, 0), mode = faultByte(h2, 8), flick = faultByte(h2, 16), beatN = faultByte(h2, 24);
        float beat = floor(1.0 + 3.0 * beatN);
        float run = across ? p.x - at.x : at.y - p.y;
        if (lk == 3 && mode < 0.5) half_ = 0.0;  // a tile repeated runs one way only, from where it failed
        if (half_ < 0.4 && run < 0.0) continue;  // a line from its impact to one edge only
        if (lk == 2) pos += 0.02 * sin(clock + kTurn * flick);
        float d = abs(coord - pos);
        if (d > 0.5 * width + 2.0 * pixel) continue;
        float cover = show * clamp((0.5 * width - d) / pixel + 0.5, 0.0, 1.0);
        float shimmer = 0.75 + 0.25 * sin(beat * clock + kTurn * flick);
        vec3 c = pic;
        if (lk == 0) {
            // LCD: a colour stuck on or off, white, black, or a band of rainbow lines.
            // which colour: (mode x 9, whole) round 3, as a mask (no remainder, no picked-out channel)
            float chF = floor(mode * 9.0);
            vec3 one = vec3(equal(vec3(chF - 3.0 * floor((chF + 0.5) / 3.0)), vec3(0.0, 1.0, 2.0)));
            if (mode < 0.3) c = mix(c, vec3(1.0), one);
            else if (mode < 0.5) c *= 1.0 - one;
            else if (mode < 0.65) c = vec3(0.95);
            else if (mode < 0.8) c = vec3(0.0);
            else {
                float sub = floor((coord - pos) / (4.0 * dot_));
                c = faultFilm(fract(sub * 0.37 + flick)) * 1.1;
            }
            if (mode < 0.65 || mode >= 0.8) c = mix(pic, faultHue(c), shimmer);
        } else if (lk == 1) {
            // OLED: a burst of thin rows (or columns), each its own hot colour, shimmering.
            float row = floor((coord - pos) / (2.0 * dot_));
            uint sr = mixBits(uint(int(row) + 4096) * 0x9e3779b9u + uint(n));
            float pick = faultNext(sr), glow = faultNext(sr);
            vec3 hot = pick < 0.35 ? vec3(0.1, 1.0, 0.3) : pick < 0.6 ? vec3(1.0, 0.15, 0.75) : pick < 0.8 ? vec3(0.9) : vec3(0.0);
            float on = 0.5 + 0.5 * sin(beat * clock + kTurn * glow);
            c = mix(pic * 0.3, faultHue(hot), (0.4 + 0.6 * on) * (wide < 0.6 ? 1.0 : 0.85));
        } else if (lk == 3) {
            // LED wall: every tile after a failed one repeating it, a dead strip, or colours swapped.
            if (mode < 0.5) {
                vec2 q = across ? vec2(at.x + mod(p.x - at.x, kFaultTile), p.y) : vec2(p.x, at.y - mod(at.y - p.y, kFaultTile));
                c = texture(uPicture, toUV(q)).rgb;
            } else if (mode < 0.75) {
                c = pic * 0.04;
            } else {
                c = faultHue(pic.gbr);
            }
        } else {
            // CRT: a collapsed scan line glowing white-blue, or a torn band sliding sideways.
            if (mode < 0.5) {
                float core = 1.0 - smoothstep(0.0, 0.5 * width, d);
                c = pic + faultHue(vec3(0.75, 0.85, 1.0)) * core * core * 1.5 * shimmer;
            } else {
                float shove = (0.04 + 0.12 * flick) * sin(beat * clock + kTurn * mode);
                vec2 q = read + vec2(shove + 0.05 * (flick - 0.5), 0.0);
                c = texture(uPicture, toUV(q)).rgb * vec3(1.05, 0.95, 1.1);
            }
        }
        pic = mix(pic, c, cover);
    }

    // ---- The glass on top: each shard catching the light its own way, cracks, glints, haze ----
    if (kind == 3) return fadeIn(base, max(pic, vec3(0.0)), uAmount);
    pic *= 1.0 + 0.25 * tilt;
    if (core > 0.0) {
        float glare = 0.5 + 0.5 * sin(dot(p, sheen) + kTurn * tilt);
        glare *= glare;
        glare *= glare;
        pic += vec3(0.9, 0.95, 1.0) * glare * glare * 0.1 * glass * core;
    }
    vec2 light = vec2(-0.6, 0.8);
    glint = abs(dot(vec2(-crackDir.y, crackDir.x), light));
    glint *= glint * glint;
    float thick = kind == 2 ? 1.0 : 0.45;  // a tube's thick glass frosts whiter at its cracks
    vec3 frost = vec3(0.85, 0.9, 0.95);
    pic = mix(pic, mix(pic * 0.15, frost * 0.7, thick * 0.6), crack * 0.85);
    pic += frost * crack * glint * mix(0.25, 0.6, thick);
    pic = mix(pic, frost * 0.6, haze * 0.12 * glass);
    pic = mix(pic, vec3(0.9), crush * 0.8);
    return fadeIn(base, max(pic, vec3(0.0)), uAmount);
}

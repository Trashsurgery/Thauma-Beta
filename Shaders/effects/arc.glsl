// Arc (lightning): bolts of lightning join the picture's brightest places, from one to the next,
// branching and crackling, lighting the picture round them. The Measures part finds the four
// brightest places; the processor keeps a peg on an eased spring for each (no overshoot), so a bolt
// follows a moving light without jumping, and lays out each bolt's path (Engine::effectUniforms,
// arcBolts): 32 segments pushed across the line by a broad wander and a fine crackle, both pinned
// at the ends, and up to three branches of six. The crackle drifts on the restrike clock; a new
// shape strikes at most once a second and comes in by a cross-fade over 0.3 of a strike, the old one
// going out as it comes, so the light never blinks. A bolt between places that are no brighter
// than the picture fades out. Each pixel finds its distance to every segment of the bolts whose box
// it lies in; a thin core (at least a pixel wide) and a wide glow in the bolt's colour come from it,
// and the picture brightens under the glow. Knob A bolts (1, 2, 3), knob B branching (the crackle
// grows; the branch comes in past the middle), knob C restrike (still to once a second), knob D
// colour (white blue through violet to green). Knobs 6 to 9 (the rework of 15 Nov 2026), each the
// picture before at its middle: Shape (soft noodles to razor zigzags), Zap (still to twitching),
// Forks (no branch to three, thinning to their tips) and Hue Drift (each bolt its own turning hue).
// The amount fades it in. Thauma's own maths (midpoint-displacement lightning between measured points).
uniform vec4 uArcPoint[162];  // the paths' joints in screen heights from the middle, two to an entry
uniform vec4 uArcBolt[6];     // each path's bolt's and three branches' brightness (old strike 3, new 3)
uniform vec4 uArcBox[42];     // each path's seven boxes (eight of the bolt's segments each, then each
                              // branch), widened by the glow's reach: left, bottom, right, top
uniform vec4 uArcTint[6];     // each path's colour
uniform vec4 uArcLook[6];     // each path's core width (times), core brightness (times), branch taper,
                              // and 1 where all 32 of the bolt's segments count (0: every other joint)

const int kArcJoints = 54;      // per path: 33 on the bolt, then three branches of 7 (each one's first where it leaves)
#define kArcGlow (0.03 * exp2((uDetail - 0.5) * 2.0))    // the glow's fall, screen heights
const float kArcReach = 0.18;   // where the glow ends (the boxes' widening)

vec2 arcPoint(int i) {
    vec4 p = uArcPoint[i >> 1];
    return (i & 1) == 0 ? p.xy : p.zw;
}

// The squared distance to a segment (the root is taken once, of the nearest).
float arcSegment(vec2 p, vec2 a, vec2 b) {
    vec2 ab = b - a, ap = p - a;
    vec2 d = ap - ab * clamp(dot(ap, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0);
    return dot(d, d);
}

bool arcOutside(vec2 p, vec4 box) {
    return p.x < box.x || p.y < box.y || p.x > box.z || p.y > box.w;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float height = float(textureSize(uPicture, 0).y);
    float coreWidth = max(0.0025, 1.0 / height);
    float floor_ = exp(-kArcReach / kArcGlow);
    float glow = 0.0;
    vec3 lit = vec3(0.0);
    for (int s = 0; s < 6; ++s) {
        vec4 w = uArcBolt[s];
        if (w.x + w.y + w.z + w.w <= 0.0) continue;
        vec4 look = uArcLook[s];
        int at = s * kArcJoints;
        float main_ = 1e6;
        int stride = look.w > 0.5 ? 1 : 2;  // the odd joints lie on the line between the even ones unless reworked
        for (int g = 0; g < 4; ++g) {
            if (arcOutside(p, uArcBox[s * 7 + g])) continue;
            for (int k = 8 * g; k < 8 * g + 8; k += stride) main_ = min(main_, arcSegment(p, arcPoint(at + k), arcPoint(at + k + stride)));
        }
        float cw = max(coreWidth * look.x, 1.0 / height);
        float core = 0.0, haze = 0.0;
        if (main_ < 1e6) {
            main_ = sqrt(main_);
            core += w.x * exp(-main_ / cw);
            haze += w.x * max(exp(-main_ / kArcGlow) - floor_, 0.0);
        }
        for (int n = 0; n < 3; ++n) {
            float wb = n == 0 ? w.y : (n == 1 ? w.z : w.w);
            if (wb <= 0.0 || arcOutside(p, uArcBox[s * 7 + 4 + n])) continue;
            int b0 = at + 33 + 7 * n;
            float best = 1e6;
            int seg = 0;
            for (int k = 0; k < 6; ++k) {
                float d = arcSegment(p, arcPoint(b0 + k), arcPoint(b0 + k + 1));
                if (d < best) {
                    best = d;
                    seg = k;
                }
            }
            float branch = sqrt(best);
            if (look.z > 0.0) {  // thinner toward the tip, by how far along the branch its nearest point is
                vec2 a = arcPoint(b0 + seg), ab = arcPoint(b0 + seg + 1) - a;
                float along = (float(seg) + clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-8), 0.0, 1.0)) / 6.0;
                wb *= 1.0 - look.z * along;
            }
            core += wb * exp(-branch / cw);
            haze += wb * max(exp(-branch / kArcGlow) - floor_, 0.0);
        }
        haze /= 1.0 - floor_;
        glow += haze;
        lit += uArcTint[s].rgb * (1.5 * look.y * core + haze);
    }
    vec3 light = base * 1.2 * glow + lit;
    return fadeIn(base, addLight(base, light), uAmount);
}

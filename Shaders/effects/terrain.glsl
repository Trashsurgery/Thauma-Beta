// Terrain (a landscape of the picture): the picture becomes land seen from above at a slant,
// bright parts rising as hills and dark parts sinking into valleys, coloured by the picture itself
// and lit from the upper left. The view is straight down at no tilt, where the land fills the
// screen exactly as the picture does, and leans to 70 degrees; land is never shrunk by the lean,
// so the whole picture stays on screen and only the hills rise up the screen. Each pixel's line of
// sight is followed down through the layer the hills can reach in 16 steps (each pixel's start a
// fixed fraction of a step on, set by a 4 by 4 pattern fixed to the screen, so peaks do not
// shimmer) until it meets the land, then halved in on four times. Knob A height (flat, to hills
// half the screen's height), knob B tilt (0 to 70 degrees), knob C rows (solid land, to the land
// cut into ridges of scan lines with dark gaps between, as on an old scan processor), knob D light
// (flat colour, to a strong light from the side). Where the line of sight leaves the land the
// far edge's colour shows, dimmed, as a sky. The amount fades it in. Thauma's own maths (height
// field marching) from the project's own written description; no other code read.
const int kTerrainSteps = 16;
const int kTerrainMostSteps = 48;
const int kTerrainHalvings = 4;
#define kTerrainRows (90.0 * exp2((uDetail - 0.5) * 3.0))  // ridges a screen height, at the rows knob's top

// Spin, knob 7 (effect upgrades, train 4, 12 Nov 2026): the land turned about the middle, up to half
// a turn either way; as it lies at the middle. The view's slant stays up the screen.
#define kTerrainSpin ((uKnob2.y - 0.5) * kTurn)
vec2 terrainLand(vec2 g) { return abs(uKnob2.y - 0.5) > 1e-4 ? turn(g, kTerrainSpin) : g; }

// Turned, the land folds back at the picture's edges like a mirror and runs on for ever (15 Nov
// 2026, Athron's test notes: Spin smeared the edge pixels into streaks past the land's corners).
// The fold comes in over the first 3% of the knob either side of its middle, so a small turn does
// not flip the sky into land all at once; at the middle the land is as it always was.
float gTerrainFold;
vec2 terrainFolded(vec2 uv) { return 1.0 - abs(1.0 - mod(uv, 2.0)); }
bool terrainOff(vec2 uv) { return any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))); }

float terrainHeight(vec2 g, float most) {
    vec2 uv = toUV(terrainLand(g));
    float h = 0.0;
    // The land runs on past the bottom edge as the edge's own row: a lit bottom edge would
    // otherwise end in a cliff, and the line of sight past it showed the far edge's colour.
    if (!(uv.x < 0.0 || uv.x > 1.0 || uv.y > 1.0)) h = most * sqrt(lum(texture(uPicture, vec2(uv.x, max(uv.y, 0.0))).rgb));
    if (gTerrainFold > 0.0 && terrainOff(uv))
        h = mix(h, most * sqrt(lum(texture(uPicture, terrainFolded(uv)).rgb)), gTerrainFold);
    return h;
}

// The land's colour at `at` (inside the picture), lit, cut into rows and flooded.
vec3 terrainLandColour(vec2 at, vec2 g, float most, float flood, float under) {
    vec3 land = texture(uPicture, at).rgb;
    // The land's slope a pixel and a half on, each way, against the light from the upper left,
    // 40 degrees up; measured against flat land, so flat land keeps its colour.
    float e = 1.5 / 1080.0;
    float h0 = terrainHeight(g, most);
    vec2 slope = vec2(terrainHeight(g + vec2(e, 0.0), most) - h0, terrainHeight(g + vec2(0.0, e), most) - h0) / e;
    vec3 normal = normalize(vec3(-slope, 1.0));
    const vec3 sun = vec3(-0.5417, 0.5417, 0.6428);
    float lit = 0.35 + 0.65 * max(dot(normal, sun), 0.0) / sun.z;
    vec3 full = land * mix(1.0, lit, uKnob.w);
    // Rows: each ridge keeps its colour over 1 - 0.85 x rows of its width, then a dark gap.
    float row = fract(g.y * kTerrainRows);
    float kept = 1.0 - 0.85 * uKnob.z;
    full *= 1.0 - smoothstep(kept, kept + 0.08, row);
    if (under > 0.0) {
        if (flood > 0.0) {
            vec3 sky = texture(uPicture, vec2(clamp(at.x, 0.0, 1.0), 1.0)).rgb;
            vec3 surface = mix(vec3(0.05, 0.08, 0.12), sky * vec3(0.5, 0.7, 1.0), 0.6) * (0.4 + 0.6 * uKnob.w);
            full = mix(full * 0.6, surface, smoothstep(0.0, 0.25, under));
        } else {
            full = mix(full, vec3(0.03), smoothstep(0.0, 1.0, under) * 0.9);
        }
    }
    return full;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    gTerrainFold = smoothstep(0.0, 0.03, abs(uKnob2.y - 0.5));
    float most = 0.5 * uKnob.x;  // the highest hill, in screen heights
    float lean = tan(radians(70.0 * uKnob.y));
    vec2 p = toPlane(uv);
    // A point of land at height z shows lean x z higher up the screen than its foot, so the line
    // of sight through this pixel meets height z above (p.x, p.y - lean z). Follow it down from
    // the top of the layer to the ground.
    // Tall, tilted hills take more steps, so one step never moves the foot more than about a
    // two-hundredth of the screen's height (up to kTerrainMostSteps): with 16 a thin bright thing was
    // hit by some pixels of the pattern and stepped over by others, a checker of two layers
    // (light-print-time-second-3, 12 Nov 2026). At the starting knobs 28 steps (it was 16).
    int steps = int(clamp(ceil(lean * most / 0.005), float(kTerrainSteps), float(kTerrainMostSteps)));
    float dz = most / float(steps);
    float z = most + dz * (1.0 - pattern4(gl_FragCoord.xy));
    float zAbove = z + dz;
    vec2 g = vec2(p.x, p.y - lean * z);
    bool hit = most <= 0.0;
    for (int i = 0; i < steps + 1; ++i) {
        if (hit) break;
        g = vec2(p.x, p.y - lean * z);
        if (z <= terrainHeight(g, most)) {
            hit = true;
            break;
        }
        zAbove = z;
        z = max(z - dz, 0.0);
    }
    if (most <= 0.0) g = p;
    // Halve in between the last height above the land and the first below it.
    if (most > 0.0) {
        float lo = z, hi = zAbove;
        for (int i = 0; i < kTerrainHalvings; ++i) {
            float mid = 0.5 * (lo + hi);
            vec2 gm = vec2(p.x, p.y - lean * mid);
            if (mid <= terrainHeight(gm, most)) lo = mid;
            else hi = mid;
        }
        z = 0.5 * (lo + hi);
        g = vec2(p.x, p.y - lean * z);
    }
    // Flood, knob 6 (effect upgrades, train 4, 12 Nov 2026): nothing at its middle. To the right
    // water fills the valleys up to a level (the whole range of heights at the top): where the land
    // lies under it the line of sight meets the water first, a still blue-grey mirror of the sky's
    // colour with the drowned land showing faintly through. To the left mist fills them instead:
    // the land below the level fades to a dark grey the deeper it lies.
    float flood = (uKnob2.x - 0.5) * 2.0;
    float water = most * abs(flood);
    float under = 0.0;  // how far under the level the hit land lies, 0..1
    if (abs(flood) > 1e-4 && most > 0.0 && z < water) {
        under = clamp((water - z) / max(water, 1e-4), 0.0, 1.0);
        if (flood > 0.0) {
            z = water;
            g = vec2(p.x, p.y - lean * z);
        }
    }
    vec2 at = toUV(terrainLand(g));
    vec2 atRaw = at;
    if (most > 0.0 && at.y < 0.0 && at.x >= 0.0 && at.x <= 1.0) at.y = 0.0;  // land past the bottom edge is the edge's own row
    vec3 full;
    if (at.y < 0.0 || at.y > 1.0 || at.x < 0.0 || at.x > 1.0) {
        // Off the land: the far edge's colour, dimmed, as a sky.
        full = 0.3 * texture(uPicture, vec2(clamp(at.x, 0.0, 1.0), 1.0)).rgb;
    } else {
        full = terrainLandColour(at, g, most, flood, under);
    }
    // Turned: past the picture's edges the folded land, coming in with the knob.
    if (gTerrainFold > 0.0 && terrainOff(atRaw))
        full = mix(full, terrainLandColour(terrainFolded(atRaw), g, most, flood, under), gTerrainFold);
    full = min(full, vec3(max(7.5, maxChannel(base))));
    return fadeIn(base, full, uAmount);
}

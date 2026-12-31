// Pockets, loop style 19 (src/styles/pockets.inc): the screen is cracked into uneven pockets (one
// round each point of a grid nudged at random, pocket size, knob A: a third to a twelfth of the
// screen's height), and the loop's own zoom, turn and drift happen inside each pocket about its
// own middle instead of the loop's centre (the zoom made stronger in smaller pockets), so each
// grows its own small tunnel or spiral of trails.
// Gears (knob B) turns up to half of the pockets the other way, zooming out where the rest zoom
// in. The cracks stand still, so they never flicker. Vortex, zoom by area and warp belong to the
// loop's centre and are left out inside the pockets; with no zoom, turn or drift the pockets show
// nothing of themselves. Two further knobs rest at 0, where Pockets is just that (13 Nov 2026,
// Athron: "ways to get intensely weird"):
// - swirl (C) gives every pocket its own spin, each its own way and speed (up to about a turn
//   every four seconds), so the screen becomes a field of whirlpools even with no loop turn;
// - wander (D) gives every pocket its own drift (up to four pixels of a 1080 line a pass), so the
//   trails in each slide off their own way and cross into their neighbours.
// Three more knobs rest at 0, where Pockets is just that (15 Nov 2026, Athron's picks):
// - shards (G) stretches the pockets into long splinters pointing out from the screen's middle,
//   like glass broken by one blow;
// - sway (H) moves the cracks: each pocket's middle wanders slowly and the pockets swell and
//   shrink, so pockets swallow their neighbours and give way again, and trails caught by a
//   passing crack are handed to the next pocket;
// - pour (I) runs the trails along the cracks and spills them out a little, so the cracks show
//   as lit seams.
// Written for Thauma.
vec2 pocketsHash(vec2 c) {
    vec3 p = fract(vec3(c.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p += dot(p, p.yzx + 33.33);
    return fract((p.xx + p.yz) * p.zy);
}

// Where pocket c's middle is now: its place on the nudged grid, and with sway (H) a slow
// wandering of its own (up to 0.4 of a pocket, one sway every 30 to 60 s). Every rate is a whole
// number of turns in the clock's 1024 s, so nothing jumps when the clock wraps.
vec2 pocketsSeed(vec2 c, float size) {
    vec2 seed = (c + 0.5 + 0.7 * (pocketsHash(c) - 0.5)) * size;
    if (uStyleKnobGHI.y > 0.0) {
        vec2 ph = kTurn * pocketsHash(c + 97.0);
        vec2 rate = kTurn * (17.0 + floor(17.0 * pocketsHash(c + 131.0))) / 1024.0;
        seed += uStyleKnobGHI.y * 0.4 * size * vec2(sin(rate.x * uTime + ph.x), sin(rate.y * uTime + ph.y));
    }
    return seed;
}

// How far p is from pocket c's middle, as the cracks see it. Shards (G) stretch every pocket
// into a long splinter (up to 4 times as long as wide, so the 5 by 5 search below still finds
// its owner); sway (H) also swells and shrinks each
// pocket slowly (one breath about every 40 s), so a big one swallows its neighbours and later
// gives way.
float pocketsReach(vec2 v, vec2 c, float size) {
    float d = dot(v, v);
    if (uStyleKnobGHI.x > 0.0) {
        // Splinters point out from the middle of the screen, as glass breaks round a blow,
        // each a little off true.
        vec2 spot = (c + 0.5) * size;
        float a = atan(spot.y, spot.x + 1e-4) + 0.5 * (pocketsHash(c + 53.0).x - 0.5);
        vec2 along = vec2(cos(a), sin(a));
        float s = 1.0 + 3.0 * uStyleKnobGHI.x;
        float u = dot(v, along), w = dot(v, vec2(-along.y, along.x));
        d = u * u / s + w * w * s;
    }
    if (uStyleKnobGHI.y > 0.0)
        d -= uStyleKnobGHI.y * 0.5 * size * size / (1.0 + 3.0 * uStyleKnobGHI.x) * sin(kTurn * uTime * (26.0 / 1024.0) + kTurn * pocketsHash(c + 211.0).x);
    return d;
}

vec2 stylePocketsPoint(vec2 q) {
    vec2 p = toPlane(vUV);
    float size = mix(1.0 / 3.0, 1.0 / 12.0, uStyleKnob.x);
    vec2 cell = floor(p / size);
    vec2 middle = vec2(0.0), owner = cell, other = vec2(0.0), otherOwner = cell;
    float nearest = 1e9, second = 1e9;
    // Stretched or moving pockets can own a point two cells away, so look further then.
    int reach = (uStyleKnobGHI.x > 0.0 || uStyleKnobGHI.y > 0.0) ? 2 : 1;
    for (int j = -reach; j <= reach; ++j)
        for (int i = -reach; i <= reach; ++i) {
            vec2 c = cell + vec2(i, j);
            vec2 seed = pocketsSeed(c, size);
            float d = pocketsReach(p - seed, c, size);
            if (d < nearest) {
                second = nearest; other = middle; otherOwner = owner;
                nearest = d; middle = seed; owner = c;
            } else if (d < second) {
                second = d; other = seed; otherOwner = c;
            }
        }
    float way = pocketsHash(owner + 17.0).x < 0.5 * uStyleKnob.y ? -1.0 : 1.0;
    // A pocket's zoom is the loop's, made stronger the smaller the pocket (about the screen's
    // pull at its edge, 0.4 of a screen height from the middle), so small pockets still grow a
    // tunnel you can see.
    float gain = max(1.0, 0.4 / size);
    vec2 own = pocketsHash(owner + 41.0);
    float spin = uStyleKnob.z * 0.025 * max(uFrames, 0.0) * (own.x < 0.5 ? -1.0 : 1.0) * (0.5 + own.y);
    vec2 from = middle + turn(p - uShift - middle, -(way * uAngle + spin)) / pow(max(uZoom, 1e-3), way * gain);
    float heading = kTurn * pocketsHash(owner + 73.0).x;
    from -= uStyleKnob.w * (4.0 / 1080.0) * max(uFrames, 0.0) * vec2(cos(heading), sin(heading));
    // Pour (I): near a crack (within 0.02 to 0.06 of a screen height) the trails run along it and
    // spill out of it a little on both sides (so the cracks show as lit seams; drawn inward they
    // only showed as dark lines), up to 10 pixels of a 1080 line a pass, each crack its own way, so the cracks
    // show as streams of the picture's own light. The distance to the crack is exact for plain
    // and swaying pockets (half the gap between the two nearest reaches, over their distance
    // apart) and only near enough for shards, where the seams come out uneven in width.
    if (uStyleKnobGHI.z > 0.0) {
        vec2 across = other - middle;
        float apart = max(length(across), 1e-4);
        across /= apart;
        float gap = 0.5 * (second - nearest) / apart;  // how far p is from the crack
        float band = 0.02 + 0.04 * uStyleKnobGHI.z;
        float close = 1.0 - smoothstep(0.0, band, gap);
        bool flip = owner.x > otherOwner.x || (owner.x == otherOwner.x && owner.y > otherOwner.y);
        vec2 along = vec2(-across.y, across.x) * (flip ? -1.0 : 1.0);
        along *= pocketsHash(owner + otherOwner + 7.0).x < 0.5 ? -1.0 : 1.0;
        float push = uStyleKnobGHI.z * (10.0 / 1080.0) * max(uFrames, 0.0) * close;
        from -= push * (along - 0.35 * across);  // along the crack, and out of it a little
    }
    return from - uCentre;
}

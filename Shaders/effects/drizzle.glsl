// Drizzle: rain on a window in front of the picture, as real water (rework of 15 Nov 2026,
// docs/design/effects-drizzle-rework.md). The glass keeps its water from frame to frame (the
// effect's kept picture, docs/design/effect-keep.md), so drops land, join when they touch, and a
// drop that grows heavy enough runs down, swallows the drops in its way and leaves a thin wet trail
// that dries away in beads. Every drop is a little lens: it shows the picture around it small and
// upside down, with a dark rim and a bright glint from the upper left. On the bar, a sheet of water
// pours down the glass from the top with an uneven, fingered front, takes every drop with it, drains
// into rivulets and leaves a scatter of beads, and the rain gathers again. Mist is fog on the glass:
// the picture goes soft behind it, and the water cuts clear tracks through it.
// Knob A rain (how fast drops land; turning it down also thins the glass at once), B size (fine
// speckles to drops a third of the screen across), C view (a near patch to the whole picture,
// upside down, in every drop), D wipe (the sheet: never, every 4 bars, every 2, every bar). The
// fifth control is the fog. Knob 6 gravity (drops cling, or run in streams), 7 wind (rain and
// streams lean left or right; the middle is straight down), 8 flow (how fast the sheet pours, a slow
// ooze to a quick gush).
//
// The kept picture, half the output's size, one texel a 540th of the screen's height at 1080p:
//   r  the water's height on the glass, in screen heights. A lone drop of radius R is a dome
//      kDrizzleFlat * R * sqrt(1 - rho^2) high (rho: distance from its middle over R); drops that
//      land on each other add up, so they join into one blob.
//   g  the fog, 0..1.
//   b  the sheet's water, drawn afresh every frame from the bar clock (never kept).
//   a  the lowest rank (0..1) of the drops whose water is here; the Rain knob shows only the water
//      ranked under its share, so turning it down hides drops at once and turning it back shows
//      them again. Dry glass is 0.
// The leak (effect-keep.md): water dries (a little every second, and a thick puddle a share of
// itself), and fog drifts to the fifth control's level.

const float kDrizzleFlat = 0.6;     // a drop's height at its middle over its radius
const float kDrizzleFilm = 0.002;  // a trail's wet film, screen heights
const float kDrizzleSeen = 0.0005;  // thinner water than this is dry glass
const float kDrizzleTop = 0.56;     // the sheet starts this high (just above the frame's top, 0.5)

// One integer mix for a grid cell; its four bytes give four numbers.
uint drizzleHash(ivec2 c, uint salt) {
    return mixBits(uint(c.x) * 0x9E3779B1u + uint(c.y) * 0x7FEB352Du + salt);
}
vec4 drizzleBytes(uint h) {
    return vec4(uvec4(h, h >> 8, h >> 16, h >> 24) & 255u) / 255.0;
}

// The j-th (0..3) of the four cells of a grid of cell size C nearest p, and how far up its column
// is lifted: each column of a grid sits a different share of a cell higher, so drops never line up
// in rows. A drop's middle lies 0.15 .. 0.85 across its cell (`drizzleMiddle`), so a drop no more
// than 0.65 of a cell across from its middle reaches p only from these four.
ivec2 drizzleCell(vec2 p, float C, int j, out float lift) {
    vec2 g = p / C;
    int x = int(floor(g.x)) + (j & 1) * (fract(g.x) < 0.5 ? -1 : 1);
    lift = fract(float(x) * 0.618034);
    float gy = g.y - lift;
    return ivec2(x, int(floor(gy)) + (j >> 1) * (fract(gy) < 0.5 ? -1 : 1));
}
vec2 drizzleMiddle(ivec2 k, float lift, vec2 at, float C) {
    return (vec2(k) + vec2(0.0, lift) + 0.15 + 0.7 * at) * C;
}

// The knobs, as both passes use them.
float drizzleSize() { return mix(0.016, 0.17, pow(uKnob.y, 1.6)); }  // the big drops' radius, screen heights
float drizzleRainShare() { return mix(0.06, 1.0, smoothstep(0.0, 0.75, uKnob.x)); }
float drizzleWind() { return uKnob2.y * 2.0 - 1.0; }

// The water the eye sees at a texel: the drops the Rain knob shows, and the sheet.
float drizzleSeenWater(vec4 k, float share) {
    return k.r * (1.0 - smoothstep(share - 0.06, share, k.a)) + k.b;
}

// One dome of water (centre c, radius r, leaning and drawn out along the wind) at p: its height.
float drizzleDome(vec2 p, vec2 c, float r, vec2 lean, float stretch) {
    vec2 d = p - c;
    float along = dot(d, lean);
    d += (1.0 / stretch - 1.0) * along * lean;  // squeeze the run of the wind back to round
    float rho2 = dot(d, d) / (r * r);
    return rho2 < 1.0 ? kDrizzleFlat * r * sqrt(1.0 - rho2) : 0.0;
}

// The sheet of water the wash pours down, at p, `since` seconds into wash number `cycle`, falling at
// `speed`: a thick lumpy rim at its uneven, fingered front, then a film draining away (over about
// `drain` seconds) into rivulets, with streaks flowing down it. Returns the sheet's water here;
// `over` says whether the sheet still lies here, and `overBefore` whether it did a frame ago (dt).
float drizzleSheetAt(vec2 p, float since, float speed, float cycle, float drain, float clock, float dt,
                     out bool over, out bool overBefore) {
    over = overBefore = false;
    if (since <= 0.0) return 0.0;
    float salt = cycle * 7.31;
    // The front: lower where its fingers reach ahead, and leaning with the wind.
    // fingers stays within -1 .. 1, so the front everywhere falls at 0.65 to 1.35 times `speed`;
    // with the wind it starts higher on one side, never lower than kDrizzleTop (drizzleWashSpeed).
    float fingers = 2.0 * softNoise(vec2(p.x * 2.3, salt), 0x5f1d3a77u) - 1.0;
    fingers = 0.67 * fingers + 0.33 * (2.0 * softNoise(vec2(p.x * 6.7, salt + 3.1), 0x2b7e1516u) - 1.0);
    float fall = speed * (1.0 + 0.35 * fingers);
    float wind = drizzleWind();
    float top = kDrizzleTop + 0.3 * wind * p.x + 0.27 * abs(wind);
    float q = p.y - (top - fall * since);  // how far behind the front (it has passed above 0)
    if (q < 0.0) return 0.0;
    // Seconds since the front passed, now and a frame ago; it lies here until it has drained, a
    // ragged while (rivulets drain last).
    float age = q / fall;
    float rivulet = softNoise(vec2(p.x * 22.0, p.y * 1.5 + salt), 0x5be0cd19u);
    float lasts = drain * (1.6 + 1.6 * rivulet);
    over = age < lasts;
    overBefore = age - dt > 0.0 && age - dt < lasts;
    if (!over) return 0.0;
    // The rim: the water it has gathered, a thick lumpy bead along its front.
    float rim = 0.045 * (0.75 + 0.5 * softNoise(vec2(p.x * 9.0, salt), 0x0b4611a6u));
    if (q < rim) {
        float u = (q - 0.5 * rim) / (0.5 * rim);
        return kDrizzleFlat * 0.5 * rim * sqrt(max(1.0 - u * u, 0.0));
    }
    float behind = (q - rim) / fall;
    float film = 0.0035 * exp(-behind / drain);
    film *= mix(1.0, 0.4 + 1.2 * rivulet * rivulet, smoothstep(0.15, 1.2, behind / drain));
    film *= 0.85 + 0.3 * softNoise(vec2(p.x * 18.0, (p.y + 0.9 * clock) * 4.0), 0x1f9e3779u);
    return film;
}

// The kept picture made fresh: glass already wet with standing drops, and fog at its level.
vec4 keepStart(vec2 uv) {
    vec2 p = toPlane(uv);
    float S = drizzleSize();
    float share = drizzleRainShare();
    float wind = drizzleWind();
    vec2 lean = normalize(vec2(wind, -0.7));
    float stretch = 1.0 + 0.5 * abs(wind);
    float h = 0.0, rank = 1.0;
    for (int layer = 0; layer < 2; ++layer) {
        float C = layer == 0 ? 2.5 * S : 1.1 * S;
        for (int j = 0; j < 4; ++j) {
            float lift;
            ivec2 k = drizzleCell(p, C, j, lift);
            vec4 v = drizzleBytes(drizzleHash(k, 0x3d4e8a1bu + uint(layer) * 0x9E3779B9u));
            if (v.w > 0.55 * share + 0.15 || v.z > share) continue;
            vec4 w = drizzleBytes(drizzleHash(k, 0x71c2f00du + uint(layer)));
            vec2 c = drizzleMiddle(k, lift, w.xy, C);
            float r = layer == 0 ? S * (0.45 + 0.4 * w.z) : S * (0.12 + 0.23 * w.z);
            float d = drizzleDome(p, c, r, lean, stretch);
            if (d > 0.0) {
                h += d;
                rank = min(rank, v.z);
            }
        }
    }
    return vec4(h, uDetail, 0.0, h > 0.0 ? rank : 0.0);
}

vec4 keepStep(vec2 uv) {
    vec2 p = toPlane(uv);
    ivec2 size = textureSize(uKeep, 0);
    ivec2 t = ivec2(uv * vec2(size));
    float dt = uKeepDt;
    float T = uKeepClock;
    float S = drizzleSize();
    float share = drizzleRainShare();
    float wind = drizzleWind();
    vec4 was = texelFetch(uKeep, t, 0);

    float water = was.r;
    float rank = was.a;
    // Surface tension, kept to what it does at a join: inside the water (all four neighbours wet)
    // a crease, where the surface dips below its neighbours, fills in, so drops that land on each
    // other settle into one rounded blob and a bitten edge heals. A dome is never lowered, so every
    // drop keeps its lens, and the edge stays where it is, so water never spreads over dry glass.
    vec4 l = texelFetch(uKeep, clamp(t - ivec2(1, 0), ivec2(0), size - 1), 0);
    vec4 r = texelFetch(uKeep, clamp(t + ivec2(1, 0), ivec2(0), size - 1), 0);
    vec4 d = texelFetch(uKeep, clamp(t - ivec2(0, 1), ivec2(0), size - 1), 0);
    vec4 u = texelFetch(uKeep, clamp(t + ivec2(0, 1), ivec2(0), size - 1), 0);
    if (water > kDrizzleSeen && min(min(l.r, r.r), min(d.r, u.r)) > kDrizzleSeen)
        water = max(water, mix(water, (l.r + r.r + d.r + u.r) * 0.25, 1.0 - exp(-dt * 40.0)));

    // ---- new rain: two grids of cells (big drops and small), each cell's drops landing at
    // hashed moments on the keep's clock; this texel takes the domes of those that land this frame
    // in the four cells nearest it ----
    vec2 lean = normalize(vec2(wind, -0.7));
    float stretch = 1.0 + 0.5 * abs(wind);
    float rate = uKnob.x;
    for (int layer = 0; layer < 2; ++layer) {
        float C = layer == 0 ? 2.5 * S : 1.1 * S;
        float often = layer == 0 ? mix(0.008, 0.14, rate) : mix(0.03, 0.45, rate);  // landings a second, per cell
        for (int j = 0; j < 4; ++j) {
            float lift;
            ivec2 k = drizzleCell(p, C, j, lift);
            uint hk = drizzleHash(k, 0x51ed270bu + uint(layer) * 0x632BE5ABu);
            float phase = drizzleBytes(hk).x;
            float slot = floor(T * often + phase);
            for (int back = 0; back < 2; ++back) {
                float s = slot - float(back);
                vec4 v = drizzleBytes(mixBits(hk ^ (uint(int(s)) * 0x9E3779B9u)));
                float when = (s + v.x - phase) / often;
                if (when <= T - dt || when > T || v.w > 0.85 || v.z > share) continue;
                vec4 w = drizzleBytes(mixBits(hk ^ (uint(int(s)) * 0x7FEB352Du) ^ 0xa511e9b3u));
                vec2 c = drizzleMiddle(k, lift, w.xy, C);
                float r = layer == 0 ? S * (0.45 + 0.4 * w.z) : S * (0.12 + 0.23 * w.z);
                float d = drizzleDome(p, c, r, lean, stretch);
                if (d > 0.0) {
                    rank = water > kDrizzleSeen ? min(rank, v.z) : v.z;
                    water += d;
                }
            }
        }
    }

    // ---- drying: a little every second, and a thick puddle a share of itself ----
    water = max(water - dt * (0.0003 + water / 25.0), 0.0);
    water = min(water, 3.0 * S);

    // ---- streams: now and then a drop grows heavy and runs down, stopping and starting, leaning
    // with the wind, taking up the drops in its way and leaving a thin wet trail that dries in
    // beads. Each column of the glass has its own run of them, one at a time; the runner itself is
    // drawn afresh every frame (with the sheet, in b), only what it does to the glass is kept ----
    float runners = 0.0;
    float gravity = uKnob2.x;
    if (gravity > 0.01) {
        float Cx = 2.2 * S;
        float lean = 0.9 * wind;  // across over down
        int home = int(floor((p.x + lean * p.y) / Cx));  // columns lean with the wind, so a runner stays in its own
        float every = mix(16.0, 2.2, gravity);  // seconds from one runner to the next in a column
        float speed = mix(0.05, 0.42, gravity);  // screen heights a second
        float beads = -1.0;  // the film's beading, read only where a runner passes
        for (int i = -2; i <= 2; ++i) {
            int col = home + i;
            uint hc = drizzleHash(ivec2(col, 0), 0x6c078965u);
            float phase = drizzleBytes(hc).x;
            float n = floor(T / every + phase);
            for (int back = 0; back < 2; ++back) {
                float m = n - float(back);
                uint hm = mixBits(hc ^ (uint(int(m)) * 0x9E3779B9u));
                vec4 v = drizzleBytes(hm);
                vec4 w = drizzleBytes(mixBits(hm ^ 0x3c6ef372u));
                if (v.w > mix(0.3, 0.95, gravity) || v.z > share) continue;
                float age = T - ((m - phase) * every + 0.5 * every * v.x);
                if (age <= 0.0) continue;
                float y0 = mix(0.45, -0.15, v.y);
                float pace = speed * (0.7 + 0.6 * w.z);
                float om = kTurn * (0.5 + 0.5 * w.w);
                float gone = pace * (age - 0.6 * sin(om * age) / om);  // never backwards: it stops and starts
                float r = S * (0.35 + 0.3 * w.y) * (1.0 + 0.35 * min(gone, 1.0));  // it grows as it gathers
                float yh = y0 - gone;
                if (yh < -0.5 - 2.0 * r) continue;
                float x0 = (float(col) + 0.3 + 0.4 * w.x) * Cx;  // where its column meets the screen's middle line
                float xh = x0 - lean * yh + 0.3 * S * sin(4.0 * gone + kTurn * v.x) + 0.1 * S * sin(11.0 * gone + kTurn * w.x);
                vec2 d = p - vec2(xh, yh);
                if (d.y > 0.0) d.y /= 1.5;  // drawn out above, like a falling drop
                float rho = length(d) / r;
                if (rho >= 1.6) continue;
                if (beads < 0.0) beads = 0.35 + 0.95 * softNoise(p * 28.0, 0x1f83d9abu);
                // It takes up the drops in its way, but never the film it has just left.
                water = max(water * smoothstep(0.9, 1.6, rho), min(water, kDrizzleFilm * beads));
                float film = kDrizzleFilm * beads * (1.0 - smoothstep(0.12, 0.28, rho));
                if (film > water) {
                    water = film;
                    rank = v.z;
                }
                if (rho < 1.0) runners += kDrizzleFlat * r * sqrt(1.0 - rho * rho);
            }
        }
    }

    // ---- the wash: a sheet poured down from the top on the bar ----
    float sheet = 0.0;
    int wipe = clamp(uChoice.w, 0, 3);
    if (wipe > 0) {
        float every = wipe == 1 ? 4.0 : (wipe == 2 ? 2.0 : 1.0);
        float barSecs = max(uBarSeconds, 0.05);
        float bars = mod(uBarCount, 16.0) + uBarPhase;
        float cycle = floor(bars / every);
        float since = (bars - cycle * every) * barSecs;
        // Each wash is off the glass before the next: the film drains for at most 3.2 drains
        // (a tenth of the wash's time each, so a third of it), and the slowest finger of the front
        // (0.65 of `speed`) crosses from its highest start (kDrizzleTop + 0.54) past the bottom
        // with its rim (0.56 more) in at most 0.55 of it.
        float span = every * barSecs;
        float drain = min(0.7, 0.1 * span);
        float speed = max(mix(0.3, 3.5, uKnob2.z * uKnob2.z), (kDrizzleTop + 0.54 + 0.56) / (0.65 * 0.55 * span));
        bool over, overBefore;
        sheet = drizzleSheetAt(p, since, speed, cycle, drain, T, dt, over, overBefore);
        if (over) {
            water = 0.0;  // the sheet takes up every drop under it
            rank = 0.0;
        } else if (overBefore) {
            // The sheet has just drained off here: it leaves a scatter of beads.
            float C = 0.045;
            for (int j = 0; j < 4; ++j) {
                float lift;
            ivec2 k = drizzleCell(p, C, j, lift);
                vec4 v = drizzleBytes(drizzleHash(k, 0x2e1f5c33u + uint(cycle) * 0x632BE5ABu));
                if (v.w > 0.45 || v.z > share) continue;
                float d = drizzleDome(p, drizzleMiddle(k, lift, v.xy, C), C * (0.12 + 0.2 * v.z), lean, 1.0);
                if (d > 0.0) {
                    rank = water > kDrizzleSeen ? min(rank, v.z) : v.z;
                    water += d;
                }
            }
        }
    }
    // Dry glass takes the rank of the water beside it, so where the effect's pass reads between a
    // hidden drop's edge and the glass the rank stays the drop's and no outline shows.
    if (water <= kDrizzleSeen * 0.5) {
        rank = 0.0;
        if (l.r > kDrizzleSeen) rank = max(rank, l.a);
        if (r.r > kDrizzleSeen) rank = max(rank, r.a);
        if (d.r > kDrizzleSeen) rank = max(rank, d.a);
        if (u.r > kDrizzleSeen) rank = max(rank, u.a);
    }

    // ---- fog: drifts to the fifth control's level; water wipes it away at once ----
    float fog = was.g + (uDetail - was.g) * (1.0 - exp(-dt / 3.0));
    bool seen = water > kDrizzleSeen && rank < share;  // drops the Rain knob hides leave the fog be
    if (seen || sheet + runners > kDrizzleSeen) fog *= exp(-dt / 0.08);
    return vec4(water, clamp(fog, 0.0, 1.0), sheet + runners, rank);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec2 p = toPlane(uv);
    float px = 1.0 / (1080.0 * max(uPixelScale, 0.05));  // one picture pixel, in screen heights
    float share = drizzleRainShare();
    vec2 tx = uKeepTexel;
    vec4 k = texture(uKeep, uv);
    float h = drizzleSeenWater(k, share);
    float steep = 0.0;
    vec2 slope = vec2(0.0);
    // Dry here (none of the four kept texels around holds water): no edge can be near.
    if (h > 0.0) {
    float hl = drizzleSeenWater(texture(uKeep, uv - vec2(tx.x, 0.0)), share);
    float hr = drizzleSeenWater(texture(uKeep, uv + vec2(tx.x, 0.0)), share);
    float hd = drizzleSeenWater(texture(uKeep, uv - vec2(0.0, tx.y)), share);
    float hu = drizzleSeenWater(texture(uKeep, uv + vec2(0.0, tx.y)), share);
    slope = vec2(hr - hl, hu - hd) / (2.0 * tx.y);  // height over distance, both in screen heights
    steep = length(slope);
    }

    // ---- the glass: clear, or fogged (the picture softened and paled behind it) ----
    vec3 glass = base;
    float fog = clamp(k.g, 0.0, 1.0);
    if (fog > 0.002) {
        vec3 soft = texture(uBlur2, uv).rgb;
        glass = mix(base, soft, smoothstep(0.0, 0.7, fog));
        float grain = cellRandom(ivec2(floor(p / (2.0 * px))), 0x7f4a7c15u) - 0.5;  // the fog's tiny droplets
        glass = mix(glass, vec3(lum(glass)), 0.15 * fog) * (1.0 + 0.08 * fog * grain);
        glass = addLight(glass, vec3(fog * (0.025 + 0.05 * lum(min(soft, vec3(1.0))))));
    }

    // ---- the water: each drop a lens, the picture around it upside down, a dark rim, a glint ----
    float cover = clamp((h - kDrizzleSeen) / max(steep, 1e-4) / (1.5 * px) + 0.5, 0.0, 1.0);
    vec3 result = glass;
    if (cover > 0.0) {
        vec3 n = normalize(vec3(-slope, 1.0));
        // The picture around the drop, upside down: the further from its middle, the further off
        // the drop looks; `span` sets how much of the picture a drop holds.
        float span = drizzleSize() * mix(1.3, 10.0, pow(uKnob.z, 1.5));
        vec3 inner = mirrored(toUV(p - n.xy * span));
        float edge = 1.0 - n.z;
        inner *= mix(0.96, 0.3, smoothstep(0.55, 0.95, edge));                               // the dark rim
        float gather = smoothstep(0.15, 0.6, dot(n.xy, vec2(0.6, -0.8))) * (1.0 - smoothstep(0.5, 0.9, edge));
        vec3 hv = normalize(vec3(-0.42, 0.55, 0.72) + vec3(0.0, 0.0, 1.0));
        float lit = max(dot(n, hv), 0.0);
        float glint = pow(lit, 220.0) * 1.3;
        vec3 drop = addLight(inner, vec3(glint) + 0.3 * gather * inner);
        result = mix(glass, drop, cover);
    }
    return fadeIn(base, result, uAmount);
}

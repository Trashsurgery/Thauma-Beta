// Fission: a round cell holding the middle of the picture pinches into two daughters on a
// stretching neck that drift apart; each divides again, up to sixteen, on the bar. Every
// generation is turned a little further round the colour wheel and shows the picture a beat
// later. Then the whole family slides back together into one, with no cut.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A spread: uKnob.x, daughters drift a tenth of the frame, to a family over the whole frame.
// Knob B mutate: uKnob.y, 15 to 165 degrees of colour turn a generation; its top half (past the
// old 90) also turns sister cells different ways. Look format 19 halves an old look's place.
// Knob C cells: uChoice.z, 2, 4, 8 or 16 cells in one family, or 32 or 64 in two or four families
// split around the frame, each a twin of the first (the middle of the picture). Look format 19
// keeps an old look's choice.
// Knob D round: uChoice.w, a whole round of splits, a hold and the fusing takes 2, 4, 8 or 16
// bars (each stage at least a second).
// The fifth control, Skin: uDetail, no rim, to a fat dark rim with a soft highlight.
// Knob 6 crawl: uKnob2.x, 0 = still cells (as before), up to cells that creep, wobble and breathe
// while the whole family wanders.
// Knob 7 shape: uKnob2.y, 0 = round (as before); lumpy, then flowing amoeba arms, then spiky
// stars on the outer skin; each cell its own size.
// Knob 8 texture: uChoice2.z, what the cells hold: plain (as before), veins, grain, a dark
// nucleus, a lens that bulges the picture, or all of them teeming.
// Knob 9 background: uKnob2.w, around the cells: black, to the picture dimmed to 0.75 (as before,
// its start), to the full picture.
// Every new movement turns a whole number of times in sixteen bars, where the bar count wraps,
// so nothing jumps. 3 to 5 reads a pixel; up to 64 field terms. Follows the bar.
// Thauma's own maths.

vec2 fissionSquare(vec2 z) { return vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y); }

// A cell's own creep (x, y) and breathing, from its random number: whole turns in sixteen bars.
vec3 fissionWobble(float h, float t16) {
    float ph = kTurn * h;
    float kx = 3.0 + floor(h * 7.0), ky = 3.0 + floor(fract(h * 13.7) * 7.0);
    return vec3(sin(kx * t16 + ph), cos(ky * t16 + 2.0 * ph), sin((kx + 2.0) * t16 + 3.0 * ph));
}

// A tiny RGBA32F preparation pass stores per-cell data shared by every pixel.
// The original arithmetic remains the fallback if the target cannot be made.
uniform bool uFissionPrepare;
uniform bool uFissionPrepared;
vec4 gFissionPreparedCell = vec4(0.0, 0.0, 1.0, 0.0);

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float a = uAmount;
    if (a <= 0.0) return live;
    vec2 p = toPlane(uv);
    float tb = uBarCount + uBarPhase;
    float px = 1.0 / float(textureSize(uPicture, 0).y);
    // (1) The round.
    int G = min(clamp(uChoice.z, 0, 5), 3) + 1;
    int fams = uChoice.z >= 5 ? 4 : uChoice.z == 4 ? 2 : 1;
    float Rb = exp2(float(clamp(uChoice.w, 0, 3) + 1));
    float stages = float(G + 2);
    while (Rb * uBarSeconds / stages < 1.0 && Rb < 16.0) Rb *= 2.0;
    // (2) Where we are.
    float u = mod(tb, Rb) / Rb * stages;
    int st = min(int(floor(u)), G + 1);
    float w = fract(u);
    int g = st < G ? st + 1 : G;
    float s = st < G ? smoothstep(0.0, 0.7, w) : 1.0;
    float f = st == G + 1 ? 1.0 - smoothstep(0.0, 0.85, w) : 1.0;
    int roundId = int(floor(tb / Rb));
    // The new knobs, each at its start doing nothing.
    float crawl = clamp(uKnob2.x, 0.0, 1.0);
    float famEff = float(fams);
    float shp = clamp(uKnob2.y, 0.0, 1.0);
    float spike = smoothstep(0.65, 1.0, shp);
    int tex = clamp(uChoice2.z, 0, 5);
    float mutTop = max((uKnob.y - 0.5) * 2.0, 0.0);
    mutTop *= mutTop;
    bool wantRandom = crawl > 0.0 || shp > 0.0 || mutTop > 0.0 || tex > 0;
    float t16 = kTurn * tb / 16.0;  // one turn in sixteen bars
    // (3, 4) The family tree and its field over the current generation's cells.
    float spread = mix(0.2, 1.0, uKnob.x);
    int n = 1 << g;
    float r = 0.28 / sqrt(float(n) * famEff);
    float famShrink = mix(1.0, 0.55, (famEff - 1.0) / 3.0);
    // Shape: lumps and amoeba arms bend the plane the field is read in.
    vec2 pw = p;
    if (shp > 0.0) {
        float lump = smoothstep(0.0, 0.7, shp);
        vec2 o = 1.7 * vec2(cos(2.0 * t16), sin(2.0 * t16));
        vec2 w1 = vec2(softNoise(p * 2.2 + o, 0x6411u), softNoise(p * 2.2 - o.yx + 7.3, 0x6412u)) - 0.5;
        vec2 w2 = vec2(softNoise(p * 7.0 - o, 0x6413u), softNoise(p * 7.0 + o.yx + 2.9, 0x6414u)) - 0.5;
        pw += (w1 * (0.9 * r + 0.045) + w2 * (0.3 * r) * shp) * lump;
    }
    float Fm = 0.0;
    vec2 grad = vec2(0.0);
    float best = 1e9;
    vec2 Cb = vec2(0.0);
    float hb = 0.0, rb = r;
    for (int fam = 0; fam < 4; ++fam) {
        if (fam >= fams) break;
        float hRoot = wantRandom ? cellRandom(ivec2(0, fam), 0x6430u) : 0.0;
        vec3 wRoot = crawl > 0.0 ? fissionWobble(hRoot, t16) : vec3(0.0);
        vec2 C[16];
        if (!uFissionPrepared) {
            uint salt = 0x6401u + uint(fam) * 0x9e37u;
            vec2 home = vec2(0.0);  // one family: the middle; two: left and right; four: the quarters
            if (fams > 1) {  // each drifts slowly round its place, never jumping at a new round
                home = fams == 2 ? vec2((fam == 0 ? -0.36 : 0.36) * uAspect, 0.0)
                                 : vec2(((fam & 1) == 0 ? -0.34 : 0.34) * uAspect, fam < 2 ? 0.22 : -0.22);
                home += vec2(0.06 * uAspect * sin(t16 + 1.7 * float(fam)), 0.05 * cos(t16 + 2.9 * float(fam)));
            }
            // Each cell's own random number belongs to its place in the family tree, not to the round:
            // a daughter eases from her mother's number to her own as she splits off (s), and while
            // the family fuses every cell eases back to the root's (f), which the next round starts
            // from. So size, creep, hue and texture never jump.
            C[0] = home;
            if (crawl > 0.0)
                C[0] += crawl * 0.1 * vec2(sin(2.0 * t16 + 2.3 * float(fam)), sin(3.0 * t16 + 4.1 * float(fam)));
            for (int j = 1; j <= 4; ++j) {
                if (j > g) break;
                float D = spread * 0.45 * pow(0.72, float(j - 1)) * famShrink;
                float sj = j < g ? 1.0 : s;
                for (int m = (1 << j) - 1; m >= 0; --m) {
                    int parent = m >> 1;  // not yet overwritten: m counts down
                    float th = kTurn * cellRandom(ivec2(j * 17 + parent, roundId), salt);
                    vec2 dir = ((m & 1) == 1 ? 1.0 : -1.0) * vec2(cos(th), sin(th));
                    C[m] = C[parent] + dir * D * sj * f;
                }
            }
        }
        for (int i = 0; i < 16; ++i) {
            if (i >= n) break;
            vec2 Ci;
            float k = 1.0, hi = 0.0;
            if (uFissionPrepared) {
                vec4 cellData = texelFetch(uExtra, ivec2(i, fam), 0);
                Ci = cellData.xy;
                k = cellData.z;
                hi = cellData.w;
            } else {
                Ci = C[i];
                if (wantRandom) {
                    float hSelf = cellRandom(ivec2(i, g * 4 + fam), 0x6430u);
                    float hMum = s < 1.0 ? cellRandom(ivec2(i >> 1, (g - 1) * 4 + fam), 0x6430u) : hSelf;
                    hi = mix(hRoot, mix(hMum, hSelf, s), f);
                    if (crawl > 0.0) {
                        vec3 wSelf = fissionWobble(hSelf, t16);
                        vec3 wMum = s < 1.0 ? fissionWobble(hMum, t16) : wSelf;
                        vec3 wob = mix(wRoot, mix(wMum, wSelf, s), f);
                        Ci += crawl * (0.3 * r + 0.015) * wob.xy;
                        k *= 1.0 + 0.18 * crawl * wob.z;
                    }
                }
                if (shp > 0.0) k *= 1.0 + 0.7 * shp * (hi - 0.5);
            }
            if (uFissionPrepare) {
                if (fam == int(gl_FragCoord.y) && i == int(gl_FragCoord.x)) {
                    gFissionPreparedCell = vec4(Ci, k, hi);
                    return vec3(0.0);
                }
                continue;
            }
            float rr = r * k;
            vec2 d = pw - Ci;
            float dd = dot(d, d) + 1e-4;
            float term = rr * rr / dd;
            Fm += term;
            grad += -2.0 * term / dd * d;
            float key = dd / (k * k);  // the cell that weighs most here
            if (key < best) { best = key; Cb = Ci; hb = hi; rb = rr; }
        }
    }
    if (uFissionPrepare) return vec3(0.0);
    float gl = max(length(grad), 1e-4);
    float din = (Fm - 1.0) / gl;  // about how far inside the edge, screen heights
    // Spikes on the outer skin: an eight-pointed star round the cell that weighs most, fading
    // where two cells share the skin, so necks stay smooth.
    if (spike > 0.0) {
        vec2 z = turn(normalize(pw - Cb + vec2(1e-6)), kTurn * hb + 2.0 * t16);
        float c8 = fissionSquare(fissionSquare(fissionSquare(z))).x;
        float share = r * r / max(best * Fm, 1e-6);  // this cell's part of the field
        din += spike * pow(max(c8, 0.0), 6.0) * rb * 0.8 * smoothstep(0.45, 0.8, share);
    }
    float inside = smoothstep(-px, px, din);
    // (5, 6) The content: the root's slice, later and turned by generation.
    vec2 v = p - Cb;
    vec2 lp = v / max(rb, 1e-3);  // inside the cell, its radius 1
    float rho = length(lp);
    if (tex == 4) v *= mix(0.3, 1.0, smoothstep(0.0, 1.2, rho));  // lens: the middle bulges
    vec2 q = toUV(v);
    float gen = (float(g - 1) + s) * f;
    float age = min(0.25 * uBarSeconds * gen, 15.0);
    vec3 cell = age > 0.0 ? pastAny(clamp(q, 0.0, 1.0), age) : mirrored(q);
    cell = turnHue(max(cell, vec3(0.0)), gen * radians(15.0 + 150.0 * uKnob.y));
    if (mutTop > 0.0) cell = turnHue(cell, gen * mutTop * (hb - 0.5) * radians(150.0));
    // Textures, fixed to each cell so they travel with it.
    if (tex > 0) {
        vec2 tp = lp + 7.0 * hb;
        if (tex == 1 || tex == 5) {  // veins: branching dark threads
            float n1 = softNoise(tp * 2.2, 0x6441u), n2 = softNoise(tp * 5.0 + 5.1, 0x6442u);
            float vein = max(smoothstep(0.86, 0.96, 1.0 - abs(2.0 * n1 - 1.0)),
                             0.7 * smoothstep(0.90, 0.97, 1.0 - abs(2.0 * n2 - 1.0)));
            // Pale threads, lit from the cell's own colour, so they show on dark and bright alike.
            vec3 thread = 0.25 * vec3(1.0, 0.75, 0.8) + 0.6 * cell;
            cell = mix(cell, thread, (tex == 5 ? 0.6 : 0.85) * vein);
        }
        if (tex == 2 || tex == 5) {  // grain: clumped cytoplasm with dark granules and bright specks
            vec2 gp = tp * 16.0 * clamp(rb / 0.07, 0.35, 1.0);  // coarser on small cells, so it never shimmers
            float clump = softNoise(gp * 0.3, 0x6443u);
            float dots = smoothstep(0.72, 0.84, softNoise(gp, 0x6444u));
            float speck = smoothstep(0.85, 0.92, softNoise(gp * 1.7 + 3.3, 0x6445u));
            cell *= (0.78 + 0.44 * clump) * (1.0 - 0.6 * dots);
            cell += 0.15 * speck * (1.0 - min(cell, vec3(1.0)));
        }
        if (tex == 3 || tex == 5) {  // nucleus: a dark drifting core with a bright ring and a seed
            vec2 nc = lp - 0.22 * vec2(cos(kTurn * hb + 3.0 * t16), sin(kTurn * hb * 1.7 + 2.0 * t16));
            float nd = length(nc) * (1.0 + 0.25 * (softNoise(nc * 3.0 + 17.0 * hb, 0x6446u) - 0.5));
            float nuc = 1.0 - smoothstep(0.30, 0.36, nd);
            float ring = smoothstep(0.26, 0.33, nd) * (1.0 - smoothstep(0.36, 0.45, nd));
            float seed = 1.0 - smoothstep(0.05, 0.09, length(nc - vec2(0.09, 0.06)));
            cell = mix(cell, cell * vec3(0.32, 0.28, 0.4), 0.85 * nuc);
            cell += 0.3 * ring * (1.0 - min(cell, vec3(1.0)));
            cell += vec3(0.35) * seed * nuc;
        }
        if (tex == 4) {  // lens: a bright glint high on the left of each cell
            float glint = 1.0 - smoothstep(0.06, 0.24, length(lp - vec2(-0.36, 0.38)));
            float edge = smoothstep(0.55, 0.95, rho) * (1.0 - smoothstep(0.95, 1.25, rho));
            cell *= 1.0 - 0.3 * edge;  // the bent edge of the drop
            cell += 0.6 * glint * glint * smoothstep(0.0, 0.5 * rb, din);
        }
    }
    // (7) Skin.
    float wd = 0.045 * uDetail / sqrt(famEff);  // thinner on the smaller cells of 32 and 64
    if (wd > 0.0) {
        float rim = 1.0 - smoothstep(0.6 * wd, wd, din);
        vec2 nrm = -grad / gl;
        float hi = max(dot(nrm, normalize(vec2(-1.0, 1.0))), 0.0);
        cell *= 1.0 - 0.45 * rim;
        cell += 0.25 * rim * hi * hi * (1.0 - min(cell, vec3(1.0)));
    }
    // (8) Around the cells.
    vec3 full = mix(live * uKnob2.w, cell, inside);
    return fadeIn(live, full, a);
}

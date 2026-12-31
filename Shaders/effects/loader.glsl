// Loader (a picture being rendered; reworked 15 Nov 2026 from the old tape-loading screen, which
// Athron asked to be completely reworked): the live picture arrives the way a 3D render engine
// builds a frame. What has not been rendered yet shows a preview pass (grey clay lit from the top
// left, a normals pass in its lilac colours, a wireframe of the picture's edges, or a dark void).
// The render works through the screen in square buckets: each bucket in turn gets bright corner
// brackets, a scan line fills it from the top, and behind the line the picture appears full of
// render grain (coloured noise and fireflies) that clears as the samples add up, until the frame
// is clean. Knob A order (from the middle out in a spiral, in rows from the top, scattered, or a
// spiral from the edges in), knob B progress (how far the render has come; the first share is the
// preview alone), knob C sync (by the progress knob, or one whole render each bar, every 4 bars or
// every 16 bars), knob D bucket size (small to big), the fifth control the preview's light, knob 6
// noise (clean to very grainy, the middle the usual), knob 7 workers (1 to 16 buckets at once, 4
// to start), knob 8 the preview pass, knob 9 the brackets' and scan line's tint (a whole turn of
// the hues; amber at the middle). At the top of the progress the picture is untouched; synced to the bar,
// the render holds clean for a moment and the last moments of each render fade back to the
// preview, so the restart is never a flash. The amount fades it in. Thauma's own shader.
const float kLoaderLead = 0.06;      // the share of a render that is the preview alone
const float kLoaderRenderEnd = 0.82; // the last bucket is done here
const float kLoaderClear = 0.18;     // a bucket's grain clears over this much progress after it is done
const float kLoaderRestart = 0.04;   // synced to the bar, the last share of each render fades back to the start
const float kLoaderGrainRate = 12.0; // the grain changes this many times a second (a render's passes)

// A random number for a pixel (in whole pixels), a grain step and a lane.
float loaderHash(vec2 px, float step_, float lane) { return cellRandom(ivec2(px), uint(step_) * 8u + uint(lane)); }

// The preview pass at uv (light 1 is the usual): 0 clay, 1 normals, 2 wire, 3 void. `grid` is how
// close the pixel is to a bucket's edge, 1 on it.
vec3 loaderPreview(vec2 uv, vec3 base, int pass, float light, float grid, vec3 tint) {
    vec2 e = vec2(3.0 * uPixelScale) / vec2(textureSize(uPicture, 0));
    e = max(e, 1.0 / vec2(textureSize(uPicture, 0)));
    float lx = sqrt(lum(texture(uPicture, uv + vec2(e.x, 0.0)).rgb)) - sqrt(lum(texture(uPicture, uv - vec2(e.x, 0.0)).rgb));
    float ly = sqrt(lum(texture(uPicture, uv + vec2(0.0, e.y)).rgb)) - sqrt(lum(texture(uPicture, uv - vec2(0.0, e.y)).rgb));
    float l = sqrt(lum(base));
    vec3 n = normalize(vec3(-lx * 6.0, -ly * 6.0, 1.0));
    vec3 c;
    if (pass == 0) {
        // Clay: one matte grey, shaded by the picture's light as if it were height, lit from the top left.
        float shade = 0.18 + 0.82 * max(dot(n, normalize(vec3(-0.55, 0.6, 0.6))), 0.0);
        c = vec3(0.30, 0.29, 0.27) * shade * (0.55 + 0.45 * l);
        c *= mix(vec3(1.0), tint / max(lum(tint), 1e-3), 0.25);  // warmed a little by the tint
        c += vec3(0.010) * grid;
    } else if (pass == 1) {
        // Normals: the slope of the picture's light as a normals pass, in its usual lilac colours.
        c = n * 0.5 + 0.5;
        c = c * c * 0.55;
    } else if (pass == 2) {
        // Wire: the picture's edges as thin lines of the tint on near black, with the bucket grid.
        float edge = smoothstep(0.03, 0.12, length(vec2(lx, ly)));
        c = vec3(0.004) + tint * 0.35 * edge + tint * 0.05 * grid;
    } else {
        // Void: the picture, dark and flat.
        c = base * base * 0.08 * mix(vec3(1.0), tint / max(lum(tint), 1e-3), 0.25);
        c += vec3(0.004) * grid;
    }
    return c * light;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float progress = uKnob.y, restart = 0.0, load = 0.0;
    if (uChoice.z > 0) {
        float every = uChoice.z == 1 ? 1.0 : (uChoice.z == 2 ? 4.0 : 16.0);
        progress = (mod(uBarCount, every) + uBarPhase) / every;
        load = floor(uBarCount / every);
        restart = smoothstep(1.0 - kLoaderRestart, 1.0, progress);
        progress = min(progress / (1.0 - 2.0 * kLoaderRestart), 1.0);  // the render is whole for a while before the fade back
    }
    if (progress >= 1.0 && restart <= 0.0) return base;  // finished: the picture, untouched

    // The bucket grid, centred, in screen heights.
    float side = exp2(mix(log2(1.0 / 24.0), log2(1.0 / 3.0), uKnob.w));
    vec2 p = toPlane(uv);
    vec2 cell = floor(p / side + 0.5);
    vec2 local = p / side - cell + 0.5;  // 0..1 across the bucket, y upwards
    float kx = ceil(0.5 * uAspect / side - 0.5), ky = ceil(0.5 / side - 0.5);
    float count = (2.0 * kx + 1.0) * (2.0 * ky + 1.0);

    // Where this bucket comes in the render's order, 0..1.
    float rank;
    if (uChoice.x == 0 || uChoice.x == 3) {
        // A spiral from the middle out, round rectangular rings the screen's shape; the last
        // choice runs it backwards, from the edges in.
        float dx = max(kx - ky, 0.0), dy = max(ky - kx, 0.0);
        float k = max(abs(cell.x) - dx, abs(cell.y) - dy);
        float inner = k > 0.0 ? (2.0 * (k - 1.0 + dx) + 1.0) * (2.0 * (k - 1.0 + dy) + 1.0) : 0.0;
        float ring = (2.0 * (k + dx) + 1.0) * (2.0 * (k + dy) + 1.0) - inner;
        float along;
        if (k > 0.0) {
            along = fract(atan(cell.y, cell.x) / kTurn + 0.25);
        } else {
            float a = dx > 0.0 ? cell.x : cell.y;
            along = (2.0 * abs(a) - (a > 0.0 ? 1.0 : 0.0)) / max(ring, 1.0);
        }
        rank = (inner + floor(along * ring)) / count;
        if (uChoice.x == 3) rank = (count - 1.0) / count - rank;
    } else if (uChoice.x == 1) {
        rank = ((ky - cell.y) * (2.0 * kx + 1.0) + (cell.x + kx)) / count;  // rows, from the top left
    } else {
        rank = cellRandom(ivec2(cell), 0x4C6FA3u + uint(load) * 0x9E3779B9u);  // scattered; synced, a new order each render within the bar counter's 16 bars
    }
    // The order never reads the picture, so a moving picture never flips a bucket back and forth.
    rank = clamp(rank, 0.0, 1.0);

    // Workers: how many buckets render at once (1 to 16, the knob cut in 16), so how long each takes.
    float workers = min(floor(uKnob2.y * 16.0), 15.0) + 1.0;
    float span = clamp(workers / count, 0.0005, 1.0);
    float start = rank * (1.0 - span);
    float spanT = (progress - kLoaderLead) / (kLoaderRenderEnd - kLoaderLead);
    float u = (spanT - start) / span;  // below 0 waiting, 0..1 rendering, above 1 done
    float doneAt = kLoaderLead + (start + span) * (kLoaderRenderEnd - kLoaderLead);

    // The tint of the brackets and scan line: amber, turned round the hues by knob 9.
    vec3 tint = vec3(1.0, 0.42, 0.08);
    if (abs(uKnob2.w - 0.5) > 1e-4) tint = max(turnHue(tint, (uKnob2.w - 0.5) * kTurn), vec3(0.0));
    float px = side * 1080.0 * uPixelScale;  // the bucket's side in real pixels
    vec2 edgeDist = min(local, 1.0 - local) * px;
    float grid = 1.0 - smoothstep(0.5, 1.5, min(edgeDist.x, edgeDist.y));
    float light = 2.0 * uDetail;
    vec3 preview = loaderPreview(uv, base, uChoice2.z, light, grid, tint);

    vec3 full;
    float fill = 1.0 - local.y;  // the scan line runs down the bucket
    if (u <= 0.0 || (u < 1.0 && fill > u)) {
        full = preview;
    } else {
        // Rendered: grain that clears as the samples add up. Fresh behind the scan line, the
        // picture is also coarse, in blocks that halve as the bucket fills.
        float clearing = u < 1.0 ? 0.0 : clamp((progress - doneAt) / kLoaderClear, 0.0, 1.0);
        float grain = (1.0 - clearing) * (1.0 - clearing) * (2.0 * uKnob2.x);
        vec3 c = base;
        if (u < 1.0) {
            float block = exp2(floor((1.0 - u) * 4.0));  // 8 picture pixels down to 1
            vec2 size = vec2(textureSize(uPicture, 0));
            vec2 at = (floor(uv * size / block) + 0.5) * block / size;
            c = texture(uPicture, at).rgb;
        }
        if (grain > 0.0) {
            vec2 pix = floor(uv * vec2(textureSize(uPicture, 0)));
            float step_ = floor(uPhase * kLoaderGrainRate);
            // Coloured noise with a long bright tail, as a path tracer's few samples give: most
            // pixels darker, a few far brighter, the same light on average up to the middle of
            // the noise knob; above it the grain also brightens the picture a little.
            vec3 r = vec3(loaderHash(pix, step_, 1.0), loaderHash(pix, step_, 2.0), loaderHash(pix, step_, 3.0));
            vec3 spread = -log(max(r, vec3(1e-3)));  // averages 1
            c = mix(c, c * spread, min(grain, 1.0));
            float firefly = step(1.0 - 0.004 * grain, loaderHash(pix, step_, 4.0));
            c += firefly * vec3(0.9, 0.85, 0.8) * (0.3 + lum(base));
            c = mix(c, c * spread, max(grain - 1.0, 0.0));  // above the middle, grainier still
        }
        full = c;
    }

    // The bucket's brackets and scan line while it renders, fading out just after.
    float lit = u > 0.0 ? 1.0 - smoothstep(1.0, 1.4, u) : 0.0;
    if (lit > 0.0) {
        float thick = max(3.0 * uPixelScale, 1.0);
        float arm = 0.22 * px;
        vec2 d = edgeDist;
        bool corner = (d.x < thick && min(local.y, 1.0 - local.y) * px < arm) || (d.y < thick && min(local.x, 1.0 - local.x) * px < arm);
        float scan = u < 1.0 ? 1.0 - smoothstep(0.0, thick, abs(fill - u) * px) : 0.0;
        float glow = max(corner ? 1.0 : 0.0, scan * 0.8) * lit;
        full = mix(full, tint * 0.9, glow);
    }

    full = mix(full, preview, restart);
    return fadeIn(base, full, uAmount);
}

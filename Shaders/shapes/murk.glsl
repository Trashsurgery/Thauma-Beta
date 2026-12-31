// Murk: cloudy texture that slowly changes. Knob A adds finer layers of detail;
// knob B lays a fine grain over it (the grain is fixed to the cloud, so it never fizzes).
// Travel drifts the cloud sideways; its own clock keeps it slowly changing shape.
// Strengthened 16 Nov 2026 (docs/design/murk.md): the biggest layer is as it was, so a cloud
// keeps its place and drift; the finer layers are turned so no square blocks show, each keeps
// more of its strength as detail rises, the sum is scaled so adding layers never greys it out,
// the contrast curve leaves dark gaps and bright billows, and the grain shows at the top of its knob.
// Knob C, ridges: the billows hollow out until only bright veins are left, where the cloud crosses its middle.
// Knob D, terraces: the greys gather into flat steps, about six tones and then fewer, two at the top. Knob E, warp: a
// second cloud, fixed to the screen, pulls the first about like marble or smoke. All three rest at 0 and
// cost nothing there (27 Dec 2026, docs/design/murk.md).

// A smooth noise from its four corners a (0,0), b (1,0), d (0,1), e (1,1) at f in the cell: how steep it is along
// x and y, and the noise.
vec3 murkSlopes(float a, float b, float d, float e, vec2 f) {
    vec2 w = easeCurve(f);
    vec2 dw = 30.0 * f * f * (f - 1.0) * (f - 1.0);
    return vec3(dw.x * mix(b - a, e - d, w.y), dw.y * mix(d - a, e - b, w.x), mix(mix(a, b, w.x), mix(d, e, w.x), w.y));
}

vec3 murkNoise(vec2 p) {  // smoothNoise with its slopes
    vec2 i = floor(p);
    ivec2 c = ivec2(i);
    return murkSlopes(cellHash(c, 3), cellHash(c + ivec2(1, 0), 3), cellHash(c + ivec2(0, 1), 3), cellHash(c + ivec2(1, 1), 3), p - i);
}

vec3 murkNoise3(vec3 p) {  // smoothNoise3 with its slopes along x and y
    vec3 i = floor(p);
    vec3 f = p - i;
    ivec3 c = ivec3(i);
    vec3 lower = murkSlopes(cellHash3(c, 5), cellHash3(c + ivec3(1, 0, 0), 5), cellHash3(c + ivec3(0, 1, 0), 5), cellHash3(c + ivec3(1, 1, 0), 5), f.xy);
    vec3 upper = murkSlopes(cellHash3(c + ivec3(0, 0, 1), 5), cellHash3(c + ivec3(1, 0, 1), 5), cellHash3(c + ivec3(0, 1, 1), 5), cellHash3(c + ivec3(1, 1, 1), 5), f.xy);
    return mix(lower, upper, f.z * f.z * f.z * (f.z * (f.z * 6.0 - 15.0) + 10.0));
}

// The cloud's height c as brightness, with the ridges in: from the contrast curve (ridges 0) the bright side sinks
// and the peak comes down to the cloud's middle.
float murkTone(float c, float ridges) {
    if (ridges <= 0.0) return smoothstep(-0.44, 0.44, c);
    float peak = 0.44 * (1.0 - ridges);
    float rise = smoothstep(mix(-0.44, -0.3, ridges), peak, c);
    float sink = smoothstep(peak, peak + 0.3, c) * smoothstep(0.0, 0.5, ridges);
    return pow(max(rise * (1.0 - sink), 0.0), 1.0 + 0.6 * ridges);
}

// The cloud as brightness, without its grain, with any of the three turned up: the same layers as shapeMurk's, which
// draws them at rest as it always has. p is the place in the cloud, q the place on the screen.
float murkTurned(vec3 p, vec2 q, float detail, float aa) {
    float ridges = gMore.x, terraces = gMore.y, warp = gMore.z;
    mat2 bend = mat2(1.0);  // how p moves for a step across the screen: its columns are a step along x and along y
    float cellAa = aa;      // a pixel's size in the cloud
    if (warp > 0.0) {
        vec3 along = murkNoise(q * 0.55 + vec2(17.0, 3.0)), up = murkNoise(q * 0.55 + vec2(41.0, 29.0));
        p.xy += 2.4 * warp * (vec2(along.z, up.z) - 0.5);
        bend += 2.4 * 0.55 * warp * mat2(along.x, up.x, along.y, up.y);
        // Where the cloud is squeezed its fine layers fade sooner, so they never fizz.
        cellAa *= max(1.0, max(length(bend[0]), length(bend[1])));
    }
    vec2 steep = vec2(0.0);  // how steep the cloud is across the screen, for the terraces' edges
    float layers = 1.5 + 4.5 * detail;
    float keep = 0.5 + 0.2 * detail;
    float sum = 0.0, power = 0.0, weight = 1.0, cell = 1.0;
    for (int i = 0; i < 6; ++i) {
        float w = clamp(layers - float(i), 0.0, 1.0);
        w *= 1.0 - smoothstep(0.3, 0.55, cellAa / cell);
        if (w <= 0.0) break;
        vec3 look = murkNoise3(p + vec3(float(i) * 7.0, float(i) * 3.0, 0.0));
        sum += w * weight * (look.z - 0.5);
        steep += w * weight * (look.xy * bend);
        power += (w * weight) * (w * weight);
        weight *= keep;
        cell *= 0.4472136;
        p = vec3(2.0 * p.x - p.y, p.x + 2.0 * p.y, 2.0 * p.z);
        bend = mat2(2.0, 1.0, -1.0, 2.0) * bend;  // turned as p is
    }
    float scale = inversesqrt(max(power, 1e-6));
    float c = sum * scale;
    float v = murkTone(c, ridges);
    if (terraces > 0.0) {
        float steps = pow(7.0, 1.0 - terraces);  // seven steps down to one
        float settled = smoothstep(0.0, 0.15, terraces);  // 0 the smooth cloud, 1 flats with sharp edges
        // How much of a step one pixel and a half covers here: the width of the edge between two flats. It comes in
        // from a whole step, which is the smooth cloud itself, so the flats spread out from nothing.
        float reach = 1.5 * aa * length(steep) * scale;
        float across = max(abs(murkTone(c + reach, ridges) - v), abs(v - murkTone(c - reach, ridges)));
        float edge = mix(1.0, clamp(steps * across, 1e-3, 1.0), settled);
        float u = v * steps;
        // The half step left out below the line keeps the brightest flat white at every place of the knob: as the
        // steps grow fewer, the flat under it brightens until the two are one, and nothing pops.
        // Each flat is held to white by itself, before the edge between them, so that edge keeps its width.
        float top = steps - 0.5 * settled;
        v = mix(min(floor(u) / top, 1.0), min((floor(u) + 1.0) / top, 1.0), clamp((fract(u) - 0.5) / edge + 0.5, 0.0, 1.0));
    }
    return v;
}

float shapeMurk(vec2 q, vec2 k, float travel, float clock, float aa) {
    vec3 p = vec3(q + vec2(travel, 0.0), clock / 16.0);
    float v;
    if (gMore.x > 0.0 || gMore.y > 0.0 || gMore.z > 0.0) {
        v = murkTurned(p, q, k.x, aa);
    } else {
        // Half of the second layer is always in, so detail 0 is a soft cloud, not square blobs.
        float layers = 1.5 + 4.5 * k.x;
        // How much of its strength each finer layer keeps: a half at detail 0 (as before), more as
        // detail rises, so the top of the knob still adds something you can see.
        float keep = 0.5 + 0.2 * k.x;
        float sum = 0.0, power = 0.0, weight = 1.0, cell = 1.0;
        for (int i = 0; i < 6; ++i) {
            float w = clamp(layers - float(i), 0.0, 1.0);
            // A layer fades out as its cells shrink from about three pixels to under two, instead of fizzing.
            w *= 1.0 - smoothstep(0.3, 0.55, aa / cell);
            if (w <= 0.0) break;
            float n = smoothNoise3(p + vec3(float(i) * 7.0, float(i) * 3.0, 0.0)) - 0.5;
            sum += w * weight * n;
            power += (w * weight) * (w * weight);
            weight *= keep;
            // The next layer is about 2.24 times finer and turned about 27 degrees, so the layers'
            // square grids never line up into blocks. Whole numbers only: a step of 64 along x stays a
            // whole number of 64s, so the cloud still repeats every 64 and travel wraps unseen.
            cell *= 0.4472136;
            p = vec3(2.0 * p.x - p.y, p.x + 2.0 * p.y, 2.0 * p.z);
        }
        // The sum scaled to the same spread however many layers are in, then a curve that leaves dark
        // gaps and bright billows (most of it lies within about -0.2..0.2).
        float c = sum * inversesqrt(max(power, 1e-6));
        v = smoothstep(-0.44, 0.44, c);
    }
    if (k.y > 0.0) {
        // Two fine layers on offset grids, so no square cells show. Both repeat a whole number of
        // times per travel wrap (64), so the grain never jumps when travel wraps. The finer one
        // fades out as its cells shrink under about a pixel and a half, then the other, so the
        // grain never sparkles at a high frequency.
        vec2 g = (q + vec2(travel, 0.0)) * 100.0;
        float fine = 1.0 - smoothstep(0.4, 0.8, aa * 150.0);
        float coarse = 1.0 - smoothstep(0.5, 0.9, aa * 100.0);
        float grain = (smoothNoise(g) - 0.5 + fine * (smoothNoise(g * 1.5 + vec2(0.5, 0.25)) - 0.5)) * inversesqrt(1.0 + fine * fine);
        // Scaled up (typically about plus or minus 0.6), strongest in the mid tones like film grain.
        grain *= 4.2 * coarse;
        v += k.y * grain * (0.05 + 0.65 * v * (1.0 - v));
    }
    // The darkest gaps stop at 0.05 rather than 0: still black on screen (under half of one 8-bit
    // step at full brightness), but a near-black that keeps its colour exactly, so effects that turn
    // darks to lights (Negative after Dry) never meet colours too faint to store (17 Nov 2026).
    return 0.05 + 0.95 * clamp(v, 0.0, 1.0);
}

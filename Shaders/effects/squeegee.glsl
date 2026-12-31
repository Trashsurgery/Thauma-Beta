// Squeegee: wet slugs that wipe (reworked 15 Nov 2026 on Athron's note: "keep the wiping idea but
// make it way more interesting, less hard and straight, more organic and strange"). One to four
// soft, glistening blobs with wobbling, lobed edges crawl winding, looping paths over the picture.
// Where one passes it wipes the picture to what lies under it: the picture frozen at the moment the
// slug went by, its negative, or that picture melting down the screen. The wet trail shines, then
// dries back to the live picture from its edges inward, the edge breaking into fingers and leaving
// a darker rim as it goes. The head bulges the picture like a lens and pushes it aside.
// The inputs are listed at the top of shaders/effects/common.glsl.
// Knob A under (saved as inkset): uKnob.x, a smooth slide: frozen (0), negative (0.5), melting (1),
//   the frozen picture solarising on its way to the negative and back.
// Knob B surge (saved as bars): uChoice.y, the crawl lurches forward on every beat, bar or two bars,
//   or (0) glides steadily.
// Knob C wander (saved as slip): uKnob.z, lazy arcs to tight looping curls.
// Knob D trail (saved as stencil): uKnob.w, how long the wipe stays wet before it has dried away,
//   0.5 s to 8 s.
// The fifth control, Gloss: uDetail, a matte wipe to a glistening, darkened wet one (0.5 at rest).
// Knob 6 size (saved as stroke): uKnob2.x, small slugs to ones over half the screen high.
// Knob 7 slugs: uKnob2.y, one to four, each next one growing in from nothing as it turns.
// Knob 8 drag: uKnob2.z, how hard the head bulges and shoves the picture and smears its fresh trail.
// Knob 9 ragged: uKnob2.w, smooth round edges to lumpy, fingered ones.
// Time is bar time (uBarCount + uBarPhase, 16 bars round); every path closes after 8 bars, so the
// wrap never jumps, and the crawl follows the tempo. Each slug's path is three circles turning inside each other; the
// trail is that path a moment back, walked in 14 short steps by turning each circle a fixed angle
// (no sines inside the loop). One read of the past a pixel, two of the live picture.
// Thauma's own maths.

const int kSqSteps = 14;

// Bar time warped by the surge: fastest just after each beat, slowest just before the next.
float squeegeeWarp(float t, float period, float q) {
    if (q <= 0.0) return t;
    return t + q * period / 6.2831853 * sin(6.2831853 * t / period);
}
// Its inverse, by halving: the answer lies within a of w (a = the warp's widest reach), and the
// warp only ever rises, so twelve halvings pin it to a few thousandths of a bar.
float squeegeeUnwarp(float w, float period, float q) {
    if (q <= 0.0) return w;
    float a = q * period / 6.2831853;
    float lo = w - a, hi = w + a;
    for (int i = 0; i < 12; ++i) {
        float mid = 0.5 * (lo + hi);
        if (squeegeeWarp(mid, period, q) < w) lo = mid; else hi = mid;
    }
    return 0.5 * (lo + hi);
}

vec2 squeegeeMul(vec2 a, vec2 b) { return vec2(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x); }

vec3 runEffect(vec2 uv) {
    vec3 live = texture(uPicture, uv).rgb;
    float amt = uAmount;
    if (amt <= 0.0) return live;
    vec2 p = toPlane(uv);
    float px = 1.0 / 1080.0;
    float kUnder = uKnob.x, kWander = uKnob.z, kTrail = uKnob.w;
    float kGloss = clamp(uDetail, 0.0, 1.0);
    float kSize = uKnob2.x, kCount = uKnob2.y, kDrag = uKnob2.z, kRag = uKnob2.w;

    // (1) Time: bar time, warped into surges.
    float barS = max(uBarSeconds, 0.05);
    float T = uBarCount + uBarPhase;
    int surge = clamp(uChoice.y, 0, 3);
    float period = surge == 1 ? 0.25 : surge == 2 ? 1.0 : 2.0;
    float q = surge == 0 ? 0.0 : 0.85;
    float tau = squeegeeWarp(T, period, q);
    float trailS = mix(0.5, 8.0, pow(kTrail, 1.3));
    float L = trailS / barS;                       // trail length in bars of path
    float dt = L / float(kSqSteps);

    // (2) The slugs.
    float r = 0.05 + 0.23 * pow(kSize, 1.2);
    float count = 1.0 + 3.0 * kCount;
    vec2 scale = vec2(0.55 * uAspect, 0.62);
    float soft = max(1.5 * px, 0.05 * r);
    // The edge noise, fixed to the picture, slowly drifting: lumps and fingers.
    // (It drifts round a closed circle in 16 bars, so the bar count's wrap never jumps it.)
    vec2 np = p / max(r, 0.04) * 1.6 + 0.127 * vec2(cos(6.2831853 * tau / 16.0), sin(6.2831853 * tau / 16.0));
    float nEdge = 0.62 * softNoise(np, 0x53514801u) + 0.38 * softNoise(np * 2.3 + 7.1, 0x53514802u) - 0.5;
    float rag = mix(0.12, 1.1, kRag);
    // Melting: thin runs, each column its own length, hanging further below the trail as it ages.
    float melt = smoothstep(0.5, 1.0, kUnder);
    float drip = melt > 0.0 ? pow(softNoise(vec2(p.x * 38.0, 0.3), 0x53514803u), 2.0) * (0.4 + 0.6 * softNoise(vec2(p.x * 9.0, 1.7), 0x53514804u)) : 0.0;

    float bestE = 1e9, bestAge = 0.0, bestD = 1.0, bestW = 1.0;
    vec2 bestU = vec2(0.0), bestDir = vec2(1.0, 0.0);
    bool headWins = false;
    vec2 headLens = vec2(0.0), headPush = vec2(0.0);
    for (int i = 0; i < 4; ++i) {
        float grow = clamp(count - float(i), 0.0, 1.0);
        if (grow <= 0.0) break;
        float ri = r * grow * grow * (3.0 - 2.0 * grow) * (i == 0 ? 1.0 : 0.85 + 0.1 * float(i & 1));  // grows in from nothing
        // Three circles: a slow sweep, a middle swing, and the curl the wander knob grows.
        float fi = float(i);
        vec3 k = i == 0 ? vec3(1.0, -3.0, 10.0) : i == 1 ? vec3(-1.0, 4.0, -11.0) : i == 2 ? vec3(2.0, -5.0, 9.0) : vec3(-2.0, 3.0, -12.0);
        vec3 w = 6.2831853 / 8.0 * k;                 // closes after 8 bars, so after 16 too
        vec3 R = vec3(0.34, 0.13 * (1.0 - 0.5 * kWander), 0.115 * kWander);
        vec3 ph = vec3(1.7, 4.1, 0.6) + fi * vec3(2.39, 1.31, 3.77);
        vec2 c = i == 0 ? vec2(-0.42, 0.08) : i == 1 ? vec2(0.4, -0.1) : i == 2 ? vec2(-0.08, -0.06) : vec2(0.22, 0.12);
        vec2 z0 = R.x * vec2(cos(w.x * tau + ph.x), sin(w.x * tau + ph.x));
        vec2 z1 = R.y * vec2(cos(w.y * tau + ph.y), sin(w.y * tau + ph.y));
        vec2 z2 = R.z * vec2(cos(w.z * tau + ph.z), sin(w.z * tau + ph.z));
        vec2 s0 = vec2(cos(w.x * dt), -sin(w.x * dt));
        vec2 s1 = vec2(cos(w.y * dt), -sin(w.y * dt));
        vec2 s2 = vec2(cos(w.z * dt), -sin(w.z * dt));
        vec2 a = c + scale * (z0 + z1 + z2);
        vec2 head = a;
        // The head's heading: the path a hair back.
        float hb = 0.02;
        vec2 back = c + scale * (R.x * vec2(cos(w.x * (tau - hb) + ph.x), sin(w.x * (tau - hb) + ph.x)) +
                                 R.y * vec2(cos(w.y * (tau - hb) + ph.y), sin(w.y * (tau - hb) + ph.y)) +
                                 R.z * vec2(cos(w.z * (tau - hb) + ph.z), sin(w.z * (tau - hb) + ph.z)));
        vec2 dir = head - back;
        dir = dot(dir, dir) > 1e-12 ? normalize(dir) : vec2(1.0, 0.0);
        // The trail: the path walked back, step by step, narrowing as it dries.
        float farW = ri * 0.95 * (1.0 + 1.2 * rag * 0.5) + melt * drip * ri * 2.2 + soft;
        // Each pixel takes the nearest point of the path, so the moment it shows runs smoothly
        // along the trail (choosing by edge instead let wider, fresher steps cut across in blocks).
        float sD = 1e9, sX = 1.0;
        vec2 sOff = vec2(0.0), sBa = vec2(0.0);
        for (int j = 0; j < kSqSteps; ++j) {
            z0 = squeegeeMul(z0, s0); z1 = squeegeeMul(z1, s1); z2 = squeegeeMul(z2, s2);
            vec2 b = c + scale * (z0 + z1 + z2);
            vec2 ba = b - a, pa = p - a;
            // Far from this step (beyond its length and the widest edge): nothing to find here.
            vec2 pm = pa - 0.5 * ba;
            float far = 0.5 * length(ba) + farW;
            if (dot(pm, pm) > far * far) { a = b; continue; }
            float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-9), 0.0, 1.0);
            vec2 off = pa - ba * h;
            float d2 = dot(off, off);
            if (d2 < sD) { sD = d2; sX = (float(j) + h) / float(kSqSteps); sOff = off; sBa = ba; }
            a = b;
        }
        if (sD < 1e8) {
            float d = sqrt(sD), x = sX;                                   // x: 0 fresh .. 1 dry
            float wid = ri * 0.95 * sqrt(max(1.0 - pow(x, 2.5), 0.0));   // full width, closing round as it dries
            float e = d - wid + rag * wid * (0.3 + 0.9 * x) * nEdge;
            e -= melt * drip * ri * 2.2 * x * clamp(-sOff.y / max(d, 1e-6), 0.0, 1.0);
            if (e < bestE) {
                bestE = e; bestAge = x; bestD = d; bestW = max(wid, 1e-4); headWins = false;
                bestU = d > 1e-6 ? sOff / d : vec2(0.0);
                bestDir = dot(sBa, sBa) > 1e-12 ? -normalize(sBa) : dir;
            }
        }
        // The head: a lobed, wobbling blob, its lobes reaching forward like feelers.
        vec2 ph2 = p - head;
        float dh = length(ph2);
        if (dh < 2.2 * ri) {
            float th = dh > 1e-6 ? atan(dot(ph2, vec2(-dir.y, dir.x)), dot(ph2, dir)) : 0.0;
            float wob = 6.2831853 * tau;
            // Whole turns in 16 bars (14, 20, 32), so the wrap never snaps the outline.
            float lobes = 0.16 * sin(3.0 * th + 0.875 * wob + fi) + 0.09 * sin(5.0 * th - 1.25 * wob + 2.0 * fi) + 0.12 * cos(th);
            float rh = ri * (1.0 + rag * lobes) * (1.0 + 0.04 * sin(2.0 * wob + fi));
            float e = dh - rh + 0.35 * rag * rh * nEdge;
            if (e < bestE) {
                bestE = e; bestAge = 0.0; bestD = dh; bestW = max(rh, 1e-4); headWins = true;
                bestU = dh > 1e-6 ? ph2 / dh : vec2(0.0);
                bestDir = dir;
            }
            // Its lens (the picture inside swells) and its bow wave (the picture outside shoved
            // aside, harder in front).
            float inside = 1.0 - smoothstep(0.7 * rh, 1.05 * rh, dh);
            headLens -= ph2 * inside * (0.35 + 0.35 * kDrag) * (1.0 - dh / max(rh, 1e-4));
            float front = 0.55 + 0.45 * dot(dh > 1e-6 ? ph2 / dh : dir, dir);
            float bq = (dh - rh) / (0.45 * rh);
            float bow = exp(-bq * bq) * (1.0 - inside) * (1.0 - smoothstep(1.7 * ri, 2.2 * ri, dh));
            headPush -= (dh > 1e-6 ? ph2 / dh : vec2(0.0)) * bow * front * kDrag * 0.22 * rh;
        }
    }

    // (3) Coverage: how far inside the wet wipe this pixel is.
    float cover = 1.0 - smoothstep(-soft, soft, bestE);
    float wet = pow(clamp(1.0 - bestAge, 0.0, 1.0), 0.7);

    // (4) The live picture outside, shoved by the bow waves.
    vec2 pLive = p + headPush + headLens * (1.0 - cover);
    vec3 outside = (headPush != vec2(0.0) || headLens != vec2(0.0)) ? texture(uPicture, clamp(toUV(pLive), 0.0, 1.0)).rgb : live;
    if (cover <= 0.0 && bestE > 3.0 * soft + 0.25 * r) return fadeIn(live, outside, amt);

    // (5) What lies under: the picture as it was when the slug went by.
    float tauPass = tau - bestAge * L;
    float ageS = max((T - squeegeeUnwarp(tauPass, period, q)) * barS, 0.0);
    float neg = smoothstep(0.0, 0.5, kUnder) * (1.0 - smoothstep(0.5, 1.0, kUnder) * 0.85);
    vec2 pu = p + headLens;
    pu += bestDir * kDrag * 0.35 * r * wet * cover;                         // a fresh smear, settling as it dries
    pu.y += melt * (0.01 + 0.45 * drip * bestAge);                       // the picture runs down with them
    vec3 under = pastAny(clamp(toUV(pu), 0.0, 1.0), min(ageS, 15.0));
    vec3 lab = linearToLab(under);
    // Frozen to negative through a solarised middle (never a flat grey), the colours turning to
    // their opposites as it goes.
    float Lw = lab.x;
    lab.x = neg <= 0.0 ? Lw : abs(Lw - neg) / max(neg, 1.0 - neg) * mix(1.0, max(neg, 1.0 - neg), neg);
    lab.yz = turn(lab.yz, 3.1415926 * neg);
    // Wet: darker and richer while fresh.
    float gl = kGloss * wet;
    lab.x *= 1.0 - 0.14 * gl;
    lab.yz *= 1.0 + 0.45 * gl;
    // The drying rim: a darker line just inside the edge, strongest as it dries.
    float rq = (bestE + 0.6 * soft) / max(0.07 * r, 2.0 * px);
    float rim = exp(-rq * rq) * (0.25 + 0.75 * bestAge);
    lab.x *= 1.0 - 0.35 * rim * (0.4 + 0.6 * kGloss);
    vec3 wiped = labToLinear(lab);

    // (6) The shine: a light from the upper left on the wet surface's slope.
    float slope;
    if (headWins) {
        float u = clamp(bestD / bestW, 0.0, 0.97);
        slope = u / sqrt(1.0 - u * u);
    } else {
        slope = 2.2 * wet * clamp(bestD / bestW, 0.0, 1.0);
    }
    vec3 n = normalize(vec3(bestU * slope * 0.6, 1.0));
    vec3 hv = normalize(vec3(-0.35, 0.45, 1.0) + vec3(0.0, 0.0, 1.0));
    float spec = pow(max(dot(n, hv), 0.0), 120.0) * kGloss * (headWins ? 1.0 : wet);
    wiped = addLight(wiped, vec3(0.9, 0.93, 1.0) * 0.85 * spec);

    vec3 full = mix(outside, wiped, cover);
    return fadeIn(live, full, amt);
}

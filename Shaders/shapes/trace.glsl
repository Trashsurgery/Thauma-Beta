// Trace: the sound input drawn as a glowing line across the screen or a ring round the middle.
// Knob A sets the height of the wave; knob B moves from line (left) to ring (right).
// Knob C (Fill) makes the wave a solid shape, mirrored around the middle; knob D (Smooth) irons out the jitter.
// Travel scrolls the line and turns the ring. With no sound it is a still line or circle.
float traceSample(float u) { return texture(uSound, vec2(u, 0.5)).r; }

// The wave averaged over its neighbours, and how steep it is there (per whole length of the sound); `amount` is knob D.
// 4 to 48 of the 512 sound samples count on each side. They are read two at a time, always the same pairs, so the
// average holds every sample and slides without a step. The two ends meet, as they do round the ring.
vec2 traceSmooth(float u, float amount) {
    float at = u * 256.0;
    float wide = 2.0 * pow(12.0, amount);  // in pairs
    vec2 sum = vec2(0.0), weights = vec2(1e-6, 0.0);
    float first = ceil(at - wide - 0.5), last = min(floor(at + wide - 0.5), first + 50.0);
    for (float pair = first; pair <= last; pair += 1.0) {
        float x = (pair + 0.5 - at) / wide;
        float inside = max(1.0 - x * x, 0.0);
        vec2 w = vec2(inside * inside, 4.0 * x * inside);  // the weight, and how it changes as the place moves on
        sum += w * traceSample((pair + 0.5) / 256.0);
        weights += w;
    }
    float wave = sum.x / weights.x;
    float slope = (sum.y - wave * weights.y) / weights.x * 256.0 / wide;
    // An average is flatter than what it averages. A quiet swell is lifted, up to four times; a full one stays as it is.
    float lift = 3.0 * amount;
    float held = 1.0 / (1.0 + lift * abs(wave));
    return vec2((1.0 + lift) * wave * held, (1.0 + lift) * slope * held * held);
}

// The two pictures (line, ring) with Fill or Smooth up.
vec2 traceTurned(vec2 q, vec2 k, float u, float ur, float height, float ends, float aa) {
    float e = 1.0 / 512.0, ringHeight = 0.4 * height * ends, r = length(q);
    vec2 wave = vec2(traceSample(u), traceSample(ur));
    vec2 slope = vec2(traceSample(u + e) - traceSample(u - e), traceSample(ur + e) - traceSample(ur - e)) / (2.0 * e);
    if (gMore.y > 0.0) {
        float much = smoothstep(0.0, 0.25, gMore.y);
        vec2 line = k.y < 1.0 ? traceSmooth(u, gMore.y) : vec2(0.0);
        vec2 ring = k.y > 0.0 ? traceSmooth(ur, gMore.y) : vec2(0.0);
        wave = mix(wave, vec2(line.x, ring.x), much);
        slope = mix(slope, vec2(line.y, ring.y), much);
    }
    wave *= vec2(height, ringHeight);
    slope *= vec2(0.25 * height, ringHeight / (kTurn * max(r, 0.35)));
    vec2 steep = sqrt(1.0 + slope * slope);
    vec2 d = vec2(abs(q.y - wave.x) / steep.x, abs(r - (0.7 + wave.y)));
    vec2 value = vec2(lineOf(d.x, 0.008, aa), lineOf(d.y, 0.008, aa)) + 0.3 * exp(-d * 30.0);
    // Fill: from the middle out to the wave, on both sides, and the glow gives way to a clean edge. How steep counts up
    // to 8 only, or a jump in the sound would throw a needle out of the solid.
    vec2 past = max(vec2(abs(q.y), abs(r - 0.7)) - abs(wave), 0.0) / min(steep, 8.0);
    return mix(value, vec2(lineOf(past.x, 0.008, aa), lineOf(past.y, 0.008, aa)), gMore.x);
}

float shapeTrace(vec2 q, vec2 k, float travel, float clock, float aa) {
    float height = 0.9 * k.x;
    float u = fract(q.x * 0.25 + 0.5 + travel);
    float e = 1.0 / 512.0;
    float slope = (traceSample(u + e) - traceSample(u - e)) / (2.0 * e) * 0.25 * height;
    float lineDistance = abs(q.y - height * traceSample(u)) / sqrt(1.0 + slope * slope);
    // Round the ring the buffer's two ends meet; both are eased to zero there.
    float ur = fract(atan(q.y, q.x) / kTurn + 0.5 + travel);
    float ends = smoothstep(0.0, 0.04, ur) * smoothstep(1.0, 0.96, ur);
    float ringDistance = abs(length(q) - (0.7 + 0.4 * height * ends * traceSample(ur)));
    float lineValue = lineOf(lineDistance, 0.008, aa) + 0.3 * exp(-lineDistance * 30.0);
    float ringValue = lineOf(ringDistance, 0.008, aa) + 0.3 * exp(-ringDistance * 30.0);
    if (gMore.x > 0.0 || gMore.y > 0.0) {
        vec2 turned = traceTurned(q, k, u, ur, height, ends, aa);
        lineValue = turned.x;
        ringValue = turned.y;
    }
    return clamp(mix(lineValue, ringValue, smoothstep(0.0, 1.0, k.y)), 0.0, 1.0);
}

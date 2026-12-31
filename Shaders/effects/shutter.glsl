// Shutter (rolling shutter): a phone camera's sensor reads its rows one after another, top first,
// so each row of the picture is a slightly different moment. Fast movement leans, a shaking camera
// turns straight edges to jelly, a flash lights only a band of rows, and stage lights flickering at
// the mains roll through as soft stripes. Each row shows the picture from the history as long ago
// as its place in the read-out (the top the oldest, the bottom now), mixed smoothly between the
// stored moments. The shake is a small wobble at 4 and 5.5 a second, worked out at each row's own
// moment and steadied on the middle row, as a phone's stabiliser steadies the frame but cannot
// straighten its rows. On each bar of the tempo a flash fires for 4 ms and its glow dies away over a
// third of a bar; each row's exposure (a frame, 1/60 s) takes what light fell in it, so rows read
// before the flash stay dark and the flash comes in as a band, brightening what is there.
// Knob A readout (0, a shutter that takes every row at once, to 60 ms), knob B shake, knob C flash
// (the band's strength; the fifth control sets how often it fires), knob D bands (mains stripes 10 ms of read-out apart, a
// quarter deep at most, rolling slowly). The amount fades it in. Maths after readout by
// Stoatworks Labs (MIT); Thauma's own code: the flash is fired by the bar, the stripes roll slowly
// (never at the beat of the mains against the frame rate) and the history is Thauma's half-size
// ring, so the oldest rows are a little softer than the bottom.
const float kShutterMostReadout = 0.06;  // seconds from the top row to the bottom
const float kShutterFlash = 0.004;       // the flash, in seconds
const float kShutterExposure = 1.0 / 60.0;  // a row's exposure, a frame (the fifth control's middle before 12 Nov 2026)
// The fifth control (Flash Every, shutter-1, 12 Nov 2026; it set the exposure, which showed for
// four frames a bar): the flash fires every 4 bars in its left third, every bar in its middle third
// (as before), every half bar in its right third. At the fastest tempo (300 beats a minute) a half
// bar is 2.5 flashes a second, under the flash limit of 3.
float shutterEvery() { return uDetail < 1.0 / 3.0 ? 4.0 : (uDetail < 2.0 / 3.0 ? 1.0 : 0.5); }
const float kShutterShake = 4.0;         // the shake's beat, a second
// Shake Speed (knob 6, set B, 15 Nov 2026): how fast the clock runs, so how fast the shake beats.
// Its middle is 1 (4 and 5.5 a second, as before); to the left down to a tenth (a slow sway), to
// the right up to 2.5 times (10 a second), the shake smaller as it speeds up, and never faster
// than Yin-Yang's top already ran it (the engine caps it): faster, the shake nears the frame rate
// and flickers from frame to frame, as its new strobe line found at 4 and 3 times. The engine runs Shutter's clock at this rate
// (shutterShakeRate in engine_effects.cpp, the same sum), so the knob never jumps the shake: the
// clock counts "shake seconds" and each row's moment is its age at that rate. The mains stripes'
// slow roll follows the clock too (at most 0.6 of a stripe a second at the top).
float shutterShakeRate() {
    float k = uKnob2.x - 0.5;
    return k < 0.0 ? pow(10.0, 2.0 * k) : pow(2.5, 2.0 * k);
}

vec2 shutterShake(float t) {
    return vec2(sin(kTurn * kShutterShake * t + 1.3), 0.6 * sin(kTurn * 1.37 * kShutterShake * t));
}

// A flash `since` seconds ago, burning 4 ms at full and dying away over a third of the time
// between flashes: the share of full light an exposure of one frame ending now took from it. Rows
// read before it fired took none, so the first frame shows the lit band's edge.
float shutterCaught(float since, float gap) {
    float tail = gap / 3.0;
    float a = max(since - kShutterExposure, 0.0), b = max(since, 0.0);
    float burst = max(0.0, min(b, kShutterFlash) - min(a, kShutterFlash)) / kShutterExposure;
    float glow = tail * (exp(-max(a - kShutterFlash, 0.0) / tail) - exp(-max(b - kShutterFlash, 0.0) / tail)) / kShutterExposure;
    return min(burst * 2.5 + 0.5 * glow, 1.0);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float readout = kShutterMostReadout * uKnob.x;
    // The top row (uv.y 1) was read `readout` ago, the bottom row now.
    float age = readout * uv.y;
    float now = uPhase;  // seconds, Yin-Yang's pace inside
    float rate = shutterShakeRate();  // 1 at the middle: exactly the old sum
    vec2 wobble = uKnob.y * 0.07 * (shutterShake(now - rate * age) - shutterShake(now - rate * 0.5 * readout));
    if (rate > 1.0) wobble /= rate;  // faster, smaller (set B)
    vec3 c = pastFast(clamp(uv + wobble / vec2(uAspect, 1.0), 0.0, 1.0), age);
    // The flash: the light the row's exposure (the frame before its read-out) took from this bar's
    // flash and the tail of the last one.
    float every = shutterEvery();
    float gap = every * uBarSeconds;
    float sinceBar = mod(uBarCount + uBarPhase, every) * uBarSeconds - age;
    if (sinceBar < 0.0) sinceBar += gap;
    float caught = shutterCaught(sinceBar, gap) + shutterCaught(sinceBar + gap, gap);
    c += uKnob.z * 0.6 * caught * vec3(1.0, 0.92, 0.8) * (0.3 + lum(c));
    // Mains stripes: 100 a second of read-out, rolling at most 0.15 of a stripe a second.
    c *= 1.0 - uKnob.w * 0.125 * (1.0 + cos(kTurn * (100.0 * age + 0.15 * now)));
    return fadeIn(base, c, uAmount);
}

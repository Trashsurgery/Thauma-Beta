// Slab (sheets of time): the picture copied onto a stack of glass sheets one behind the other, each
// sheet a slightly older moment, and the stack turned in space, so movement becomes a glowing
// sculpture in time. Each pixel's ray from a camera in front is met with every sheet (a ray and a
// plane); where it passes through a sheet it takes that sheet's picture, with dark parts clear
// glass and bright parts glowing, and the sheets add up, scaled by how many there are so a deep
// stack is no brighter than a shallow one. A little of the live picture lies underneath, so the
// screen is never empty. The sheets wave gently, each by its own place in the stack, on a slow
// clock of their own. Knob A sheets (8, 12, 16 or 24), knob B spacing (0 to 0.2 of the screen's
// height between sheets), knob C turn (the stack turned -80 to +80 degrees about the upright; put
// a mover on it to spin it), knob D time (every sheet now, to the stack spanning the last second).
// The amount fades it in. Thauma's own maths (ray and plane) from the project's own written
// description; no other code read.
// Flagship lift (12 Nov 2026). Knob 6 tip (rests at the middle): the stack leans back or forward,
// -60 to +60 degrees about the line across, so the sheets are seen from above or below; with the
// turn knob it sets the stack anywhere in space. Knob 7 lamp (rests at 0): a light from the front
// left and above; each sheet casts a shadow on the one behind it where it is bright, the shadow
// thrown the lamp's way by the gap between them, so the sheets shade each other and the stack
// reads as solid depth. At 0 no shadows are read (nothing is added to Slab's cost there).
// The review's continuous sheet count was not built: knob A's four counts are what saved looks hold,
// and a count between them would change how those looks draw.
const float kSlabCamera = 2.4;      // the camera's distance in front of the stack's middle
const float kSlabHalfView = 0.4663; // tan(25 degrees): a 50-degree view from top to bottom
const float kSlabUnder = 0.15;      // the live picture under the sheets
#define kSlabWave (0.08 * uDetail)       // how far the sheets wave, in screen heights

vec3 slabSlice(vec2 uv, float ago) {
    int at = min(int(ago * uFastRate + 0.5), max(uFastFilled - 1, 0));
    return at <= 0 ? texture(uPicture, uv).rgb : historySlice(uFast, uFastSlices, uFastHead, uv, at);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    int count = uChoice.x == 0 ? 8 : (uChoice.x == 1 ? 12 : (uChoice.x == 2 ? 16 : 24));
    // The world is measured so that a sheet at the stack's middle fills the view: one screen height
    // of picture is `scale` across.
    float scale = 2.0 * kSlabCamera * kSlabHalfView;
    float gap = 0.2 * uKnob.y * scale;
    float yaw = radians(mix(-80.0, 80.0, uKnob.z));
    vec3 n = vec3(sin(yaw), 0.0, cos(yaw));     // the sheets' facing
    vec3 across = vec3(cos(yaw), 0.0, -sin(yaw)); // a sheet's own left to right
    vec3 up = vec3(0.0, 1.0, 0.0);                // a sheet's own bottom to top
    if (uKnob2.x != 0.5) {
        // Tip: the facing and the up turned about the line across.
        float pitch = radians((uKnob2.x - 0.5) * 120.0);
        vec3 n0 = n;
        n = cos(pitch) * n0 + sin(pitch) * up;
        up = cos(pitch) * up - sin(pitch) * n0;
    }
    vec2 p = toPlane(uv);
    vec3 o = vec3(0.0, 0.0, -kSlabCamera);
    vec3 v = normalize(vec3(p * 2.0 * kSlabHalfView, 1.0));
    float facing = dot(n, v);
    float apart = uKnob.w / float(count);  // seconds between sheets
    vec3 sum = vec3(0.0);
    if (abs(facing) > 1e-3) {
        // A sheet `depth` deep meets the ray at o + t v with t = (depth - n.o) / facing, so the point
        // on the sheet, and its place in the sheet's own picture, move in a straight line with depth:
        // the first sheet's place and the step from one sheet to the next, worked out once.
        float no = dot(n, o);
        vec3 h0 = o - (no / facing) * v, dh = v / facing - n;
        vec2 q0 = vec2(dot(h0, across), dot(h0, up)) / scale, dq = vec2(dot(dh, across), dot(dh, up)) / scale;
        float first = -0.5 * float(count - 1) * gap;
        // Lamp: the shadow a sheet throws on the one behind it is read from the sheet in front, a
        // step the lamp's way (from the front left and above) that grows with the gap.
        float lamp = uKnob2.y;
        vec2 lampStep = vec2(-0.35, 0.35) * (0.05 + gap / scale);
        // Each sheet's wave, sin(0.7 k + a turn of the clock), stepped on by turning a pair.
        vec2 wave = vec2(cos(kTurn * uPhase), sin(kTurn * uPhase));
        const vec2 waveStep = vec2(0.7648422, 0.6442177);  // cos 0.7, sin 0.7
        // The lamp's loop and the plain loop are two loops, not one with a branch inside: a per-sheet
        // branch, an unused rim and an extra add cost real time on the 24-sheet speed check even at
        // Lamp 0 (13 Nov 2026). With Lamp at 0 the plain loop is the pre-round-three loop to the letter.
        if (lamp > 0.0) {
            for (int k = 0; k < 24; ++k) {
                if (k >= count) break;
                float depth = first + float(k) * gap;
                vec2 q = q0 + depth * dq;
                q.y -= kSlabWave * wave.y;
                wave = vec2(wave.x * waveStep.x - wave.y * waveStep.y, wave.x * waveStep.y + wave.y * waveStep.x);
                if ((depth - no) / facing <= 0.0) continue;
                vec2 at = toUV(q);
                if (at.x < 0.0 || at.x > 1.0 || at.y < 0.0 || at.y > 1.0) continue;
                // A sheet's edges fade over 2% of it, so they never cut hard.
                vec2 edge = smoothstep(vec2(0.0), vec2(0.02), min(at, 1.0 - at));
                vec3 c = slabSlice(at, float(k) * apart);
                float shade = 1.0;
                // Lamp's rim (round three, 13 Nov 2026; the shadows alone vanish on a dark picture): the
                // edges a sheet turns to the lamp, its left and its top, catch a thin warm light, 2% to
                // 6% in from the edge, so every sheet's edge is drawn in the dark.
                float band = max(1.0 - smoothstep(0.02, 0.06, at.x), 1.0 - smoothstep(0.02, 0.06, 1.0 - at.y));
                vec3 rim = lamp * band * 0.16 * vec3(1.0, 0.95, 0.85) * edge.x * edge.y;
                if (k > 0) {
                    // The sheet in front, where its shadow would fall on this one.
                    vec2 front = toUV(q - depth * dq + (depth - gap) * dq + lampStep);
                    front = clamp(front, 0.0, 1.0);
                    vec3 f = slabSlice(front, float(k - 1) * apart);
                    shade = 1.0 - lamp * 0.85 * clamp(lum(f), 0.0, 1.0);
                }
                sum += c * lum(c) * edge.x * edge.y * shade + rim * shade;
            }
        } else {
            for (int k = 0; k < 24; ++k) {
                if (k >= count) break;
                float depth = first + float(k) * gap;
                vec2 q = q0 + depth * dq;
                q.y -= kSlabWave * wave.y;
                wave = vec2(wave.x * waveStep.x - wave.y * waveStep.y, wave.x * waveStep.y + wave.y * waveStep.x);
                if ((depth - no) / facing <= 0.0) continue;
                vec2 at = toUV(q);
                if (at.x < 0.0 || at.x > 1.0 || at.y < 0.0 || at.y > 1.0) continue;
                vec2 edge = smoothstep(vec2(0.0), vec2(0.02), min(at, 1.0 - at));
                vec3 c = slabSlice(at, float(k) * apart);
                sum += c * lum(c) * edge.x * edge.y;
            }
        }
    }
    vec3 full = sum * (2.2 / float(count)) + kSlabUnder * base;
    full = min(full, vec3(max(7.5, maxChannel(base))));
    return fadeIn(base, full, uAmount);
}

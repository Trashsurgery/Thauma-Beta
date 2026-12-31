// Judder (analog glitch): the picture as a signal that keeps losing its grip. Lines tear sideways
// by different amounts, the frame rolls through a tear line as if the vertical hold had slipped,
// and the green slides off the red and blue. Knob A tear (how many lines tear and how far; from
// half way up the whole picture shakes a little too), knob B roll (how far the frame slips at the
// rolling tear line, from none to a full roll), knob C drift (how far the green slides, up to 4%
// of the width, more in some rows than others), knob D speed (the effect's own clock, 0.5 to 13
// steps a second, the top reached at about four fifths of the knob; it moves uPhase, which counts
// steps). Each line's tear takes a new value every step and eases into it, the roll goes round
// once every 30 steps (at most once in a little over two seconds) and the
// drift wanders at most half a swing every eight steps, so nothing jumps. Lines are rows of a
// 1080-line picture fixed to the screen, so a still picture with a slow clock stays still.
// Sideways sway is Warble's and the worn tape's tearing is Dropout's: this is a clean picture
// losing sync. The amount fades it all in.
// Rows that tear, down the picture: 1080 at the middle of Tear Resolution, down to 60 (thick torn
// bands) at the left and 2160 at the right, never more than the picture's own lines (finer rows
// only re-dealt the tears; judder-1).
#define kJudderLines min(1080.0 * (uDetail < 0.5 ? exp2((uDetail - 0.5) * 2.0 * log2(18.0)) : exp2((uDetail - 0.5) * 2.0)), 1080.0 * uPixelScale)
const float kRollSteps = 30.0;      // steps for one roll; divides kDamageWrap
const float kDriftSteps = 8.0;      // steps between the drift's wanderings; divides kDamageWrap

// From KinoGlitch (AnalogGlitch.shader and AnalogGlitch.cs: scan line jitter, its threshold and
// displacement), MIT, Copyright (C) 2015 Keijiro Takahashi. Changed for Thauma: each row's random
// number is Thauma's hash on the effect's clock, easing from one step's to the next's, and the
// threshold is soft, so a row slides into its tear instead of snapping.
float judderTear(float row, float t, float tear) {
    float jitter = 2.0 * clockNoise(t, kDamageWrap, int(row), 0x1d7u) - 1.0;
    float threshold = clamp(1.0 - tear * 1.2, 0.0, 1.0);
    float displacement = 0.002 + tear * tear * tear * 0.05;
    return sign(jitter) * smoothstep(threshold, threshold + 0.08, abs(jitter)) * displacement;
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    float tear = uKnob.x, roll = uKnob.y, drift = uKnob.z;
    float t = uPhase;
    // Knob 7 Burst (effect upgrades train J, 13 Nov 2026): the judder on the downbeat. As set in the
    // middle; to the right the tear and the roll burst to full on each bar's first beat and die away
    // over about a fifth of the bar; to the left the judder is quiet between downbeats and only the
    // bursts remain.
    if (abs(uKnob2.y - 0.5) > 1e-4) {
        float burst = exp(-uBarPhase * 5.0);
        if (uKnob2.y > 0.5) {
            tear = mix(tear, 1.0, (uKnob2.y - 0.5) * 2.0 * burst);
            roll = mix(roll, 1.0, (uKnob2.y - 0.5) * 2.0 * burst);
        } else {
            tear *= mix(1.0, burst, (0.5 - uKnob2.y) * 2.0);
        }
    }

    // From KinoGlitch (AnalogGlitch.shader: vertical jump, horizontal shake and colour drift), MIT,
    // Copyright (C) 2015 Keijiro Takahashi, with the drift's slope down the screen from Kino
    // (Glitch.hlsl), Unlicense, Keijiro Takahashi. Changed for Thauma: the roll's speed and the
    // shake and drift's randomness run on the effect's clock and ease, the shake belongs to tear
    // (a small one, from half way up), and the rows are screen rows.
    // Slant, knob 6 (effect upgrades, train 4, 12 Nov 2026): the tear rows lean, up to about 30
    // degrees either way; level at its middle, as they always were.
    float row = floor((uv.y + (uKnob2.x - 0.5) * 1.15 * (uv.x - 0.5) * uAspect) * kJudderLines);
    float x = uv.x + judderTear(row, t, tear);
    x += 0.03 * tear * tear * tear * (2.0 * clockNoise(t / 2.0, kDamageWrap / 2.0, -1, 0x1d8u) - 1.0) *
         smoothstep(0.5, 0.9, tear);
    float y = mix(uv.y, fract(uv.y + t / kRollSteps), roll);
    float wander = 3.0 * clockNoise(t / kDriftSteps, kDamageWrap / kDriftSteps, -2, 0x1d9u);
    float slide = 0.04 * drift * sin(2.0 * y + wander);

    vec3 c1 = texture(uPicture, fract(vec2(x, y))).rgb;
    vec3 c2 = texture(uPicture, fract(vec2(x + slide, y))).rgb;
    return fadeIn(base, vec3(c1.r, c2.g, c1.b), uAmount);
}

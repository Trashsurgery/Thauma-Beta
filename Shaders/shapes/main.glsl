// Shape program, last part: the controls every shape type shares.
// Signal order: the moved/bent shape feeds Symmetry, then edge colour/key/crop.
// Sampling runs backwards: fold screen coordinates first, then evaluate Movement.
// Wobble and jitter read that folded frame, so movement cannot displace the fold axes.
// Then edge colour, luma key and crops. Outlines are a second pass (outline.frag).
// Output: r = brightness 0..1, g = edge colour weight, b = coverage (crops and key),
// a = hue shift in turns (0 unless the Tint cross-mod mode; a loop block on the shape can turn its echoes).
// Second output, written only when a Reel or a Shader is drawn: the picture's OkLab a and b times
// its weight, and that weight (the mixer shows the picture's own colour from it).

in vec2 vUV;
layout(location = 0) out vec4 fragColor;
layout(location = 1) out vec4 fragChroma;

uniform float uAspect;       // width / height
uniform float uPixel;        // one pixel, in screen heights
uniform float uPixelScale;   // picture height / 1080

// Up to six type slots: the type and its morph partner, and the picture it is gliding away from.
const int kMaxSlots = 6;  // must match Engine::kMaxSlots
uniform int uSlots;
uniform int uType[kMaxSlots];
uniform float uWeight[kMaxSlots];
uniform float uScale[kMaxSlots];
uniform float uTravel[kMaxSlots];
uniform float uClock[kMaxSlots];
uniform vec2 uKnob;
uniform vec4 uMoreKnobs[kMaxSlots];  // each slot's own knobs C to F, 0..1 (docs/design/shape-knobs.md)

uniform float uAngle;        // radians, rotation plus spin
uniform float uTwist;
uniform float uPolarize;
uniform vec2 uWobble;
uniform vec2 uWobblePhase;
uniform float uJitter;
uniform float uJitterPhase;
uniform float uMirror;
uniform int uMirrorMode;
uniform int uMirrorCount;
uniform float uFractalDepth;
uniform float uFractalZoom;
uniform float uMirrorAngle;   // radians the fold lines are turned (mirror turn); 0 = as before
uniform float uPanY;          // screen heights the shape has slid up (drift Y), 0..1
uniform vec2 uPosition;       // static position in screen widths/heights
uniform float uShapeAspect;   // the shape's own stretch, 0.25..4: 2 twice as wide, 1 = as before

uniform sampler2D uCrossTex;   // the bending shape, last frame, or the mix's last frame
uniform float uCross;
uniform int uCrossMode;        // how it bends: 0 push, 1 scale, 2 turn, 3 pixelate, 4 repeat, 5 scroll, 6 tint
uniform int uCrossMix;         // the mix bends it: by its brightness, as a shape bends by its own
uniform sampler2D uTrailTex;   // the trails, last frame
uniform float uFeedback;

uniform vec2 uCrop;
uniform vec2 uKey;             // brightness kept: min, max
uniform float uSoftness;       // pixels at 1080p
uniform float uEdge;

// Pixelate leaves the drawing coordinate flat inside a cell and Repeat tears it at a tile's edge,
// so when either is on, the anti-aliasing width comes from the coordinate before the snap or wrap.
bool gAaOwn = false;
vec2 gAaPoint = vec2(0.0);
float gTint = 0.0;  // Tint's hue shift in turns, written to the output alpha

// The shape type recipes' types (src/shapetypes/, docs/design/shape-recipe.md): written after this
// file by the engine, with each recipe's own shader; 0 for a number no recipe has.
float recipeShape(int type, vec2 q, vec2 k, float travel, float clock, float aa);

float shapeField(int type, vec2 q, float travel, float clock, float aa) {
    switch (type) {
        case 0: return shapeStrata(q, uKnob, travel, clock, aa);
        case 1: return shapePalisade(q, uKnob, travel, clock, aa);
        case 2: return shapeHalo(q, uKnob, travel, clock, aa);
        case 3: return shapeNest(q, uKnob, travel, clock, aa);
        case 4: return shapeVault(q, uKnob, travel, clock, aa);
        case 5: return shapeMurk(q, uKnob, travel, clock, aa);
        case 6: return shapeLasso(q, uKnob, travel, clock, aa);
        case 7: return shapeBloom(q, uKnob, travel, clock, aa);
        case 8: return shapeMembrane(q, uKnob, travel, clock, aa);
        case 9: return shapeMaze(q, uKnob, travel, clock, aa);
        case 10: return shapeIsobar(q, uKnob, travel, clock, aa);
        case 11: return shapeStarstream(q, uKnob, travel, clock, aa);
        case 12: return shapePond(q, uKnob, travel, clock, aa);
        case 13: return shapePlume(q, uKnob, travel, clock, aa);
        case 14: return shapeLava(q, uKnob, travel, clock, aa);
        case 15: return shapeTrace(q, uKnob, travel, clock, aa);
        case 16: return shapeReel(q, uKnob, travel, clock, aa);
        case 17: return shapeFiligree(q, uKnob, travel, clock, aa);
        case 18: return shapeMagnet(q, uKnob, travel, clock, aa);
        case 19: return shapeMandala(q, uKnob, travel, clock, aa);
        case 20: return shapeHorizon(q, uKnob, travel, clock, aa);
        case 21: return shapeGlobe(q, uKnob, travel, clock, aa);
        case 22: return shapeRain(q, uKnob, travel, clock, aa);
        case 23: return shapeRadar(q, uKnob, travel, clock, aa);
        case 24: return shapeShader(q, uKnob, travel, clock, aa);
        case 25: return shapeTangent(q, uKnob, travel, clock, aa);
    }
    return recipeShape(type, q, uKnob, travel, clock, aa);
}

// Folds a value into 0..period/2 and back, with no jumps.
float zigzag(float x, float period) { return 0.5 * period - abs(mod(x, period) - 0.5 * period); }

vec2 mirrorFold(vec2 p) {
    if (uMirrorMode == 0) return vec2(abs(p.x), p.y);
    if (uMirrorMode == 1) {
        float slice = kTurn / float(uMirrorCount);
        float a = atan(p.y, p.x);
        float local = abs(a - slice * floor(a / slice + 0.5));
        return length(p) * vec2(cos(local), sin(local));
    }
    if (uMirrorMode == 2) {
        float r = length(p);
        return r > 1e-6 ? p / r * zigzag(r, 1.0 / float(uMirrorCount)) : p;
    }
    float period = 2.0 / float(uMirrorCount);
    return vec2(zigzag(p.x, period), zigzag(p.y, period));
}

// Step fold (mirror mode 4; rebuilt from scratch 5 Nov 2026, docs/design/classic-fold.md). The
// mirror knob climbs six steps, one per sixth, and snaps between them on purpose. Each step adds
// one more fold line. The first is the upright centre line, keeping the left half. Every later
// line is turned on by the golden angle (about 137.5 degrees) from the one before and sits a
// little further from the middle, so the folds pile up into facets instead of a tidy kaleidoscope.
// Mirror turn turns every line together, anticlockwise for a positive angle, as in the other modes.
const int kStepFolds = 6;
const float kStepGolden = 2.39996323;  // the golden angle in radians
const float kStepSpacing = 0.08;       // how much further from the middle each next line sits
vec2 stepFold(vec2 p, float k, float angle) {
    int steps = min(kStepFolds, int(floor(k * float(kStepFolds))) + 1);
    for (int i = 0; i < kStepFolds; ++i) {
        if (i >= steps) break;
        float a = angle + kTurn * 0.5 + kStepGolden * float(i);  // line 0's normal points left
        vec2 n = vec2(cos(a), sin(a));
        float d = dot(p, n) - kStepSpacing * float(i);
        if (d < 0.0) p -= 2.0 * d * n;
    }
    return p;
}

// Each fold step is eased in by how far the depth knob has passed it.
vec2 fractalFold(vec2 p) {
    for (int i = 0; i < 6; ++i) {
        float w = clamp(uFractalDepth - float(i), 0.0, 1.0);
        if (w <= 0.0) break;
        vec2 f = turn(abs(p) * uFractalZoom - vec2(0.4, 0.25), 0.35);
        p = mix(p, f, w);
    }
    return p;
}

// Polar bend: the flat plane is curled round a centre that comes in from far left
// as the knob rises, so x becomes the radius and y the angle. At full bend the
// number of repeats round the circle is whole, so there is no seam; on the way
// there, the seam is far off-screen or softened across a narrow wedge.
vec2 bendSpace(vec2 p, float scale, out float seamWeight, out float seamStep) {
    seamWeight = 0.0;
    seamStep = 0.0;
    float k = uPolarize;
    if (k < 0.001) return p;
    float repeats = max(1.0, floor(kHalfTurn * scale + 0.5));
    float r1 = repeats / (kTurn * scale);
    float radius = r1 / k;
    vec2 d = p + vec2(radius - r1, 0.0);
    float a = atan(d.y, d.x);
    seamStep = kTurn * radius * sign(a);
    seamWeight = 0.5 * smoothstep(kHalfTurn - 0.25, kHalfTurn, abs(a));
    return vec2(length(d) - radius + r1 * (1.0 - k), a * radius);
}

float slotValue(int i, vec2 p) {
    float seamWeight, seamStep;
    vec2 q = bendSpace(p, uScale[i], seamWeight, seamStep) * uScale[i];
    float aaQ = length(fwidth(q));
    float aaOwn = length(fwidth(gAaPoint)) * uScale[i];
    float aa = clamp(0.7071 * (gAaOwn ? aaOwn : aaQ), 1e-5, 0.5);
    gMore = uMoreKnobs[i];
    float v = shapeField(uType[i], q, uTravel[i], uClock[i], aa);
    if (seamWeight > 0.0) {
        vec2 other = q - vec2(0.0, seamStep * uScale[i]);
        v = mix(v, shapeField(uType[i], other, uTravel[i], uClock[i], aa), seamWeight);
    }
    return v;
}

void main() {
    vec2 screen = (vUV - 0.5) * vec2(uAspect, 1.0);
    vec2 p = screen;
    // All Symmetry modes share this downstream stage, including Step fold.
    if (uMirrorMode == 4 && uMirror > 0.0) p = stepFold(p, uMirror, uMirrorAngle);
    if (uMirror > 0.0 && uMirrorMode != 4) {
        // Mirror turn: fold in a frame turned by the angle, then turn back, so the fold lines turn
        // anticlockwise (for a positive angle, like spin) while the picture they fold stays put.
        vec2 folded = uMirrorAngle != 0.0 ? turn(mirrorFold(turn(p, -uMirrorAngle)), uMirrorAngle) : mirrorFold(p);
        p = mix(p, folded, uMirror);
    }
    if (uFractalDepth > 0.0) p = fractalFold(p);
    vec2 movementScreen = p;
    // Other spatial inputs use the same folded frame; otherwise a bending source
    // can leak unmirrored motion back into the downstream Symmetry result.
    vec2 inputUV = (uMirror > 0.0 || uFractalDepth > 0.0) ?
        movementScreen / vec2(uAspect, 1.0) + 0.5 : vUV;
    p -= uPosition * vec2(uAspect, 1.0);
    if (uWobble.x != 0.0) p.x += 0.12 * uWobble.x * sin(kTurn * (movementScreen.y * 0.8 + uWobblePhase.x));
    if (uWobble.y != 0.0) p.y += 0.12 * uWobble.y * sin(kTurn * (movementScreen.x * 0.6 + uWobblePhase.y));
    if (uPanY != 0.0) {
        // Straight translation: the top exits into the bottom, without reversing or mirroring.
        p.y = mod(p.y - uPanY + 0.5, 1.0) - 0.5;
    }
    if (uJitter > 0.0) {
        vec2 n = vec2(smoothNoise(movementScreen * 9.0 + vec2(uJitterPhase, 0.0)),
                      smoothNoise(movementScreen * 9.0 + vec2(31.0, uJitterPhase)));
        p += 0.05 * uJitter * (n - 0.5);
    }
    if (uCross != 0.0) {
        float s = texture(uCrossTex, inputUV).r;
        if (uCrossMix != 0) {
            s = clamp(dot(texture(uCrossTex, inputUV).rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
        }
        float a = uCross * s;  // how far this pixel is bent: the amount times the source's brightness
        if (uCrossMode == 0) {
            // Push: as it always was (a push that swirls with brightness).
            p += 0.25 * uCross * s * vec2(cos(kTurn * s), sin(kTurn * s));
        } else if (uCrossMode == 1) {
            // Scale: bright parts of the source zoom this shape in (out when the amount is negative).
            p /= max(1.0 + a, 0.05);
        } else if (uCrossMode == 2) {
            // Turn: a quarter turn about the middle at full amount and brightness.
            p = turn(p, a * 0.25 * kTurn);
        } else if (uCrossMode == 3) {
            // Pixelate: the coordinate snaps to the middle of a cell whose size grows with the
            // source's brightness, from under a pixel (no visible snap) to a quarter of the screen's
            // height at amount 1, so blocks are coarse where the source is bright and absent where
            // it is dark, with no pops as the source changes. Either sign of amount.
            float cell = 0.25 * abs(a);
            gAaPoint = p;
            gAaOwn = true;
            if (cell > 1e-5) p = floor(p / cell + 0.5) * cell;
        } else if (uCrossMode == 4) {
            // Repeat: the shape repeats up to six times across the screen where the source is bright,
            // odd rows staggered half a tile like bricks. One tile is the whole screen, so at zero
            // nothing wraps; the wrap eases in over the first bit of amount so wobbled edge pixels
            // never jump. Either sign of amount.
            float m = 1.0 + 5.0 * abs(a);
            vec2 tile = vec2(uAspect, 1.0);
            vec2 g = p * m / tile;
            g.x += 0.5 * mod(floor(g.y + 0.5), 2.0);
            vec2 wrapped = (g - floor(g + 0.5)) * tile;
            gAaPoint = p * m;
            gAaOwn = true;
            p = mix(p, wrapped, smoothstep(0.0, 0.05, abs(a)));
        } else if (uCrossMode == 5) {
            // Scroll: slides along the shape's own rotation, a quarter of the screen's height at full.
            p += 0.25 * a * vec2(cos(uAngle), sin(uAngle));
        } else {
            // Tint: no bending; the hue walks half a turn round the wheel at full (the mixer reads
            // the shape's alpha as a hue shift in turns).
            gTint = 0.5 * a;
        }
    }
    if (uFeedback != 0.0) {
        vec3 t = texture(uTrailTex, inputUV).rgb;
        float l = dot(t, vec3(0.2126, 0.7152, 0.0722));
        l = l / (1.0 + l);
        p += 0.25 * uFeedback * l * vec2(cos(kTurn * l + 1.3), sin(kTurn * l + 1.3));
    }
    p = turn(p, -uAngle);
    p.x /= uShapeAspect;  // aspect: stretched along the shape's own axes (the engine keeps it 0.25..4)
    if (uTwist != 0.0) p = turn(p, -uTwist * kTurn * length(p));

    float v = 0.0, reel = 0.0, opaque = 0.0;
    vec2 chroma = vec2(0.0);
    for (int i = 0; i < uSlots; ++i) {
        v += uWeight[i] * slotValue(i, p);
        if (uType[i] == 16 || uType[i] == 24) {  // a Reel or a Shader: a picture with its own colours
            reel += uWeight[i];
            chroma += uWeight[i] * gReelLab.yz;
            opaque += uWeight[i] * gReelAlpha;
        } else {
            opaque += uWeight[i];
        }
    }
    v = clamp(v, 0.0, 1.0);

    // Edge colour marks where the shape crosses half brightness, measured in pixels.
    // (Outlines are drawn afterwards by outline.frag, which can reach further than a pixel.)
    float toEdge = abs(v - 0.5) / max(fwidth(v), 1e-4);
    float edge = uEdge * (1.0 - smoothstep(1.0, 2.5 + uSoftness * uPixelScale, toEdge));

    float cover = reel > 0.0 ? clamp(opaque, 0.0, 1.0) : 1.0;  // a video's transparent parts are cut away
    if (uKey.x > 0.0) cover *= smoothstep(uKey.x - 0.02, uKey.x + 0.02, v);
    if (uKey.y < 1.0) cover *= 1.0 - smoothstep(uKey.y - 0.02, uKey.y + 0.02, v);
    vec2 keep = (1.0 - uCrop) * vec2(uAspect, 1.0) * 0.5;
    if (uCrop.x > 0.0) cover *= 1.0 - smoothstep(keep.x - uPixel, keep.x + uPixel, abs(screen.x));
    if (uCrop.y > 0.0) cover *= 1.0 - smoothstep(keep.y - uPixel, keep.y + uPixel, abs(screen.y));
    fragColor = vec4(v, edge, cover, gTint);  // alpha: hue shift in turns (Tint cross-mod; else 0)
    fragChroma = vec4(chroma, reel, 0.0);
}

// Mixer, part 3 (after common.glsl and colour.glsl): colours each shape with the shape colour
// model and lays the four in stacking order, twice: the part that feeds the trails (wet) and
// the crisp part laid on top afterwards (dry). Layers arrive in stacking order, bottom first.
layout(location = 0) out vec4 wetColour;
layout(location = 1) out vec4 dryColour;  // a = how much of the trails the dry part covers

uniform sampler2D uLayer0;
uniform sampler2D uLayer1;
uniform sampler2D uLayer2;
uniform sampler2D uLayer3;
uniform sampler2D uTrails;  // last frame's trails, for ghost
// Each layer's colour picture (a Reel's own colours: OkLab a and b times its weight, and the weight).
uniform sampler2D uChroma0;
uniform sampler2D uChroma1;
uniform sampler2D uChroma2;
uniform sampler2D uChroma3;
uniform float uOwn[4];      // how much of a Reel's own colour shows, 0 when the layer has no Reel
uniform float uHueDepth[4]; // how far the layer's hue turns a Reel's own colours, 0 when it has no Reel

uniform int uOn[4];
uniform int uMode[4];       // see Blend in mixer.h
uniform int uInvert[4];
uniform int uBlendInvert[4];  // the blend's inverted mode (Inv on the blend list)
uniform float uLevel[4];    // fader, already turned into a perceptual gain
uniform float uAmount[4];
uniform float uHue[4];      // radians: root hue plus offset
uniform float uSat[4];
uniform float uBright[4];
uniform float uContrast[4];
uniform float uGamma[4];
uniform float uKey[4];
// The luma key blend's band per layer (mixer keys, K1): (0.35, 0.65) is the old band, taken literally.
uniform vec2 uLumaKey[4];
// Key between's high end per layer (F1, 22 Dec 2026): xy its band (0, 0 = no upper edge, the key as before
// it), z how much the key does not act (1 = shut). On a blend that is no luma key it cuts the layer.
uniform vec3 uKeyHigh[4];
uniform int uKeyCut[4];
uniform float uEdgeHue[4];  // radians added on edges
uniform int uFrom[4];       // layer whose pattern recolours this one, -1 none
uniform float uFromAmount[4];
uniform int uMaskFrom[4];   // layer whose brightness masks this one, -1 none
uniform float uMaskAmount[4];  // -1..1, below 0 masks by the other layer's dark parts
uniform vec2 uMove[4];
uniform float uZoom[4];
uniform float uTurn[4];     // radians
uniform float uTiles[4];
uniform float uGhost[4];
uniform float uToTrails[4];
uniform float uMixLevel;    // the whole mix's own fader before the feedback, already a perceptual gain; 1 = as mixed
// A channel's own effects chain (routing core PR 2): uOnly >= 0 draws that one layer alone,
// coloured, on black, its coverage in alpha (the chain's input); uPre[k] = 1 takes layer k from
// its chain's picture (uPre0..3: colour, coverage in alpha) instead of colouring the shape.
uniform int uOnly;
uniform int uPre[4];
uniform sampler2D uPre0;
uniform sampler2D uPre1;
uniform sampler2D uPre2;
uniform sampler2D uPre3;
vec4 preTexture(int k, vec2 uv) {
    if (k == 0) return texture(uPre0, uv);
    if (k == 1) return texture(uPre1, uv);
    if (k == 2) return texture(uPre2, uv);
    return texture(uPre3, uv);
}

const float kStartHue = 250.0 / 360.0 * kTurn;  // the mixer's starting root hue (mixer.h)

// A Reel's own colours. At the channel's starting saturation (0.8) and brightness (0.9) the video
// shows as it is; above them it is more colourful or brighter, below them less.
vec3 ownColour(float value, vec2 ab, float saturation, float brightness) {
    return labToLinear(vec3(brightness / 0.9 * value, ab * (saturation / 0.8) * smoothstep(0.0, 0.05, value)));
}

// CIE lightness and back, per channel: mixing in lightness makes 10% look like 10%.
vec3 toLightness(vec3 y) {
    vec3 cube = 1.16 * pow(max(y, vec3(0.0)), vec3(1.0 / 3.0)) - 0.16;
    return mix(9.033 * y, cube, step(vec3(0.008856), y));
}
vec3 fromLightness(vec3 l) {
    vec3 t = (l + 0.16) / 1.16;
    return mix(l / 9.033, t * t * t, step(vec3(0.08), l));
}
vec3 perceptualMix(vec3 a, vec3 b, float t) {
    if (t <= 0.0) return a;
    if (t >= 1.0) return b;
    return fromLightness(mix(toLightness(a), toLightness(b), t));
}

// A layer's shape picture, or with `chroma` its colour picture.
vec4 layerTexture(int k, vec2 uv, bool chroma) {
    if (chroma) {
        if (k == 0) return texture(uChroma0, uv);
        if (k == 1) return texture(uChroma1, uv);
        if (k == 2) return texture(uChroma2, uv);
        return texture(uChroma3, uv);
    }
    if (k == 0) return texture(uLayer0, uv);
    if (k == 1) return texture(uLayer1, uv);
    if (k == 2) return texture(uLayer2, uv);
    return texture(uLayer3, uv);
}

vec2 turnBy(vec2 p, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// One tile count. A single tile has a soft one-pixel border; more tiles repeat forever.
vec4 tiled(int k, vec2 at, vec2 pixel, float n, bool chroma) {
    if (n <= 1.0) {
        vec2 inside = clamp(min(at, 1.0 - at) / pixel + 0.5, 0.0, 1.0);
        float w = inside.x * inside.y;
        return w > 0.0 ? layerTexture(k, clamp(at, 0.0, 1.0), chroma) * (chroma ? vec4(1.0) : vec4(1.0, 1.0, w, 1.0)) : vec4(0.0);
    }
    return layerTexture(k, fract(at * n), chroma);
}

// Placement: move, turn, zoom about the centre, then tile. Tiles fade in near each count change.
vec4 placedShape(int k, bool chroma) {
    vec2 p = (vUV - 0.5) * vec2(uAspect, 1.0) - uMove[k];
    p = turnBy(p, -uTurn[k]) / uZoom[k];
    vec2 at = p / vec2(uAspect, 1.0) + 0.5;
    vec2 pixel = max(fwidth(at), vec2(1e-6));
    float t = clamp(uTiles[k], 1.0, 16.0);
    float n = floor(t);
    float w = smoothstep(0.75, 1.0, t - n);
    vec4 s = tiled(k, at, pixel, n, chroma);
    if (w > 0.0) s = mix(s, tiled(k, at, pixel, n + 1.0, chroma), w);
    return s;
}

// Colours can be brighter than full white in places (strong colours at high brightness),
// so screen and exclusion are written so that a black layer leaves anything below unchanged.
vec3 blendOver(int mode, vec3 under, vec3 over) {
    vec3 u = min(under, vec3(1.0)), o = clamp(over, 0.0, 1.0);
    if (mode == 0) return under + over;
    if (mode == 1) return under + o - u * o;
    if (mode == 2) return max(under, over);
    if (mode == 3) return abs(under - over);
    if (mode == 4) return max(under + o - 2.0 * u * o, vec3(0.0));
    if (mode == 5) return under * over;
    if (mode == 6) return max(under - over, vec3(0.0));
    if (mode == 7) return min(under, over);
    return over;
}

// The blends worked in lightness (overlay to burn), so mid grey looks like the middle.
float overlayOf(float u, float o) { return u < 0.5 ? 2.0 * u * o : 1.0 - 2.0 * (1.0 - u) * (1.0 - o); }
float softLightOf(float u, float o) { return (1.0 - 2.0 * o) * u * u + 2.0 * o * u; }
float dodgeOf(float u, float o) { return u <= 0.0 ? 0.0 : (o >= 1.0 ? 1.0 : min(1.0, u / (1.0 - o))); }
float burnOf(float u, float o) { return u >= 1.0 ? 1.0 : (o <= 0.0 ? 0.0 : max(0.0, 1.0 - (1.0 - u) / o)); }
vec3 lightnessBlend(int mode, vec3 under, vec3 over) {
    vec3 u = toLightness(min(under, vec3(1.0))), o = toLightness(clamp(over, 0.0, 1.0)), r;
    for (int i = 0; i < 3; ++i) {
        if (mode == 12) r[i] = overlayOf(u[i], o[i]);
        else if (mode == 13) r[i] = softLightOf(u[i], o[i]);
        else if (mode == 14) r[i] = overlayOf(o[i], u[i]);
        else if (mode == 15) r[i] = dodgeOf(u[i], o[i]);
        else r[i] = burnOf(u[i], o[i]);
    }
    return fromLightness(r) + max(under - vec3(1.0), vec3(0.0));  // light past white stays
}

// Hue and Colour: what is below keeps its lightness and takes the layer's hue (and, for Colour,
// its colourfulness), in OkLab. They act where the layer is lit and has a hue to give.
// Glow brightens what is below by up to three times the layer's light, keeping its colours.
vec3 recolour(int mode, vec3 under, vec3 colour, float v, float level) {
    vec3 lu = linearToLab(under), lo = linearToLab(colour);
    float co = length(lo.yz);
    vec2 dir = co > 1e-6 ? lo.yz / co : vec2(0.0);
    vec2 ab = mode == 17 ? dir * length(lu.yz) : lo.yz * min(1.0, lu.x / max(lo.x, 1e-4));
    float w = level * v * (mode == 17 ? min(1.0, co / 0.03) : 1.0);
    return mix(under, labToLinear(vec3(lu.x, ab)), w);
}

// The level fades a layer towards the colour that leaves its blend unchanged,
// so a layer at level zero never changes the picture, whatever its blend.
// `below` is how much picture there is beneath this layer (0 = nothing yet): the blends that
// can only act on what is below (multiply, subtract, darken, mask and the blends from overlay on)
// show the layer as itself where there is nothing below, as a paint program's layers do.
// `inverted` is the blend's inverted mode: the keys and the mask swap bright and dark; every
// other blend turns its result into its negative where the layer is lit, so dark parts of the
// layer look as they do without it, and a layer at level zero still changes nothing.
// A band moved off the old one; a band that is not a band (a missing upload) keeps the old one.
bool customKey(vec2 e) { return e != vec2(0.35, 0.65) && e.y > e.x; }

// What Key between lets through of value v: the low end as the luma key always cut, then the high end
// (`inverted` lets through the rest), then eased in from shut, where all of it goes through.
float keyBetween(bool inverted, float v, vec2 low, vec3 high) {
    float keyed = inverted ? 1.0 - v : v;
    float pass = customKey(low) ? smoothstep(low.x, low.y, keyed) : smoothstep(0.35, 0.65, keyed);
    if (high.y > high.x) {
        float under = 1.0 - smoothstep(high.x, high.y, v);
        pass = inverted ? 1.0 - (1.0 - pass) * under : pass * under;
    }
    if (high.z > 0.0) pass = mix(pass, 1.0, high.z);
    return pass;
}

vec3 applyLayer(int mode, bool inverted, vec3 under, vec3 colour, float v, float level, float amount, float below, vec2 keyEdge, vec3 keyHigh) {
    if (amount <= 0.0) return under;
    float keyed = (inverted && (mode == 9 || mode == 11)) ? 1.0 - v : v;
    vec3 result;
    if (mode == 8) result = mix(under, colour, keyBetween(inverted, v, keyEdge, keyHigh) * level);
    else if (mode == 9) result = under * mix(1.0, keyed, level);
    else if (mode == 10) result = mix(under, colour, level);
    else if (mode == 11) result = mix(under, colour, keyed * level);
    else if (mode >= 12 && mode <= 16) result = mix(under, lightnessBlend(mode, under, colour), level);
    else if (mode == 17 || mode == 18) result = recolour(mode, under, colour, v, level);
    else if (mode == 19) result = under * (1.0 + 2.0 * lum(min(colour, vec3(1.0))) * level);
    else if (mode == 20) result = mix(under, colour, smoothstep(0.02, 0.25, lum(colour)) * level);
    else if (mode == 21) result = mix(under, colour, level);
    else if (mode == 22) {
        vec3 lu = linearToLab(under), lo = linearToLab(colour);
        result = mix(under, labToLinear(vec3(lo.x, lu.yz * min(1.0, lo.x / max(lu.x, 1e-4)))), level);
    }
    else if (mode == 5 || mode == 7) result = mix(under, blendOver(mode, under, colour), level);
    else result = blendOver(mode, under, colour * level);
    if (mode == 5 || mode == 6 || mode == 7 || mode == 9 || (mode >= 12 && mode <= 19) || mode == 22)
        result = mix(under + colour * level, result, below);
    if (inverted && mode != 8 && mode != 9 && mode != 11)
        result = mix(result, max(vec3(1.0) - result, vec3(0.0)), v * level);
    return perceptualMix(under, result, amount);
}

// Keep opacity/masks and the wet/dry send outside the blend's travel: a half-covered pixel
// at 100% is still a half-covered normal layer, not the midpoint of the blend formula.
vec3 applyBlendLayer(int mode, bool inverted, vec3 under, vec3 colour, float v, float level, float strength, float coverage, float below, vec2 keyEdge, vec3 keyHigh) {
    if (mode < 23) return applyLayer(mode, inverted, under, colour, v, level, strength * coverage, below, keyEdge, keyHigh);
    vec3 classic = applyLayer(mode - 23, inverted, under, colour, v, level, 1.0, below, keyEdge, keyHigh);
    vec3 normal = mix(under, colour, level);
    vec3 result = strength <= 0.5 ? perceptualMix(under, classic, 2.0 * strength)
                                  : perceptualMix(classic, normal, 2.0 * strength - 1.0);
    return perceptualMix(under, result, coverage);
}

// Mix - Grading (28 Dec 2026, docs/design/mix-grading.md): the whole mix's colour, the last thing before the
// feedback. uGrade is 0 while every knob rests, and the mix then goes on exactly as it was laid together.
// The sums are the master colour stage's (output.frag), but black stays black at every setting.
uniform int uGrade;            // 0 at rest, 1 on, 2 on with a shape that is sent part way into the feedback
uniform vec3 uGradeGain;       // brightness and warmth together, per channel
uniform float uGradeContrast;
uniform float uGradeGamma;
uniform float uGradeCut;       // lightness below this is black
uniform float uGradeSaturation;

// Contrast about the middle, then gamma. Together they lift a dark by four times at most, so black is left alone and
// the faintest edge of a shape does not become a grey field.
float gradeTone(float l) {
    return min(pow(max((l - 0.5) * uGradeContrast + 0.5, 0.0), 1.0 / uGradeGamma), 4.0 * l);
}

// The lightness of a colour as if it were laid full: a shape held in part is mixed in by toLightness.
float gradeLight(vec3 part, float held) {
    vec3 whole = held > 0.0 && held < 1.0 ? fromLightness(toLightness(part) / held) : part;
    return max(linearToLab(max(whole * uGradeGain, vec3(0.0))).x, 0.0);
}

// How far a shape sent `into` a part counts in that part's whole: all of it from a tenth on, eased in from nothing.
float inWhole(float into) { return smoothstep(0.0, 0.1, into); }

// One of the mixer's two parts, graded by its whole: the same shapes laid as if none were divided between the two parts,
// since half of a light shape is not a dark one. The part loses or gains the share of its light the whole does, as the eye
// counts it. With no shape divided, `whole` is the part itself. `covered` is how much of the whole its shapes cover, and
// `hides` how much of the trails the whole would hide.
// `cover` is what the crisp part hides of the trails (0 for the part that goes into them). It gives way where Black cut
// takes the light, and on a soft edge as far as contrast and gamma darken the edge more than the same colour laid solid,
// so neither leaves a dark hole or rim. A dark shape that is solid stays solid.
vec3 gradedPart(vec3 part, vec3 whole, float covered, float hides, inout float cover) {
    vec3 lab = linearToLab(max(part * uGradeGain, vec3(0.0)));
    float own = max(lab.x, 0.0), all = uGrade == 2 ? gradeLight(whole, 1.0) : own;
    float l = max(all, own), t = gradeTone(l);
    float left = t > uGradeCut ? (t - uGradeCut) / ((1.0 - uGradeCut) * t) : 0.0;  // what the cut leaves of it
    if (cover > 0.0) {
        // The same colour laid solid: at full coverage, and at the shape's full value (what it hides follows its value).
        float full = gradeLight(whole, covered), solid = min(full * clamp(covered / max(hides, 1e-6), 1.0, 1e3), max(full, 1.0)), tone = gradeTone(solid);
        if (all > 0.0 && tone > 0.0 && hides > 0.0)
            cover *= min(hides * mix(1.0, gradeTone(all) / all * solid / tone, smoothstep(0.0, 0.1, tone)), 1.0) / hides;
        cover = min(cover, 1.0) * mix(1.0, min(left, 1.0), smoothstep(0.0, 0.05, uGradeCut));
    }
    if (own <= 0.0) return vec3(0.0);
    float keeps = t * left / l;
    if (uGrade == 2 && l > 1e-4) {  // below it the eye's scale is a straight line, so `keeps` is right as it is
        vec3 light = toLightness(pow(vec3(own, l * keeps, l), vec3(3.0)));
        keeps = pow(fromLightness(vec3(light.x * light.y / light.z)).x, 1.0 / 3.0) / own;
    }
    // The colour axes follow the lightness, as a change of exposure would move them, so a colour keeps its hue.
    return labToLinear(vec3(own, lab.yz * uGradeSaturation) * keeps);
}

void main() {
    vec4 s[4];
    for (int k = 0; k < 4; ++k) s[k] = placedShape(k, false);
    float trailLight = dot(texture(uTrails, vUV).rgb, kLuma);

    vec3 wet = vec3(0.0), dry = vec3(0.0);
    float cover = 0.0, wetCover = 0.0, dryCover = 0.0;
    // Each part's whole for the grading (gradedPart), its coverage, and what the crisp one would hide.
    vec3 wetAll = vec3(0.0), dryAll = vec3(0.0);
    float wetAllCover = 0.0, dryAllCover = 0.0, allHides = 0.0;
    for (int k = 0; k < 4; ++k) {
        if (uOn[k] == 0) continue;
        if (uOnly >= 0 && k != uOnly) continue;
        float v, alpha;
        vec3 colour;
        if (uPre[k] != 0 && uOnly < 0) {
            // The layer as its chain left it: colour and coverage ready, its brightness read back.
            vec4 pre = preTexture(k, vUV);
            colour = pre.rgb;
            alpha = clamp(pre.a, 0.0, 1.0);
            v = clamp(lum(min(colour, vec3(1.0))), 0.0, 1.0);
        } else {
        v = s[k].r;
        if (uInvert[k] != 0) v = 1.0 - v;
        v = pow(clamp((v - 0.5) * uContrast[k] + 0.5, 0.0, 1.0), uGamma[k]);
        alpha = s[k].b;
        if (uKey[k] > 0.0) alpha *= smoothstep(uKey[k], uKey[k] + 0.04, v);
        if (uKeyCut[k] != 0) alpha *= keyBetween(false, v, uLumaKey[k], uKeyHigh[k]);
        if (uGhost[k] > 0.0) alpha *= mix(1.0, smoothstep(0.01, 0.25, trailLight), uGhost[k]);
        if (uMaskFrom[k] >= 0) {
            float m = s[uMaskFrom[k]].r * s[uMaskFrom[k]].b;
            if (uMaskAmount[k] < 0.0) m = 1.0 - m;
            alpha *= mix(1.0, m, abs(uMaskAmount[k]));
        }
        // A shape's alpha carries a hue shift in turns (a loop block on the shape turns its echoes).
        float hue = uHue[k] + kTurn * s[k].a;
        if (uFrom[k] >= 0) hue += uFromAmount[k] * kHalfTurn * s[uFrom[k]].r;
        colour = shapeColour(v, hue, uSat[k], uBright[k]);
        if (uOwn[k] > 0.0) {
            vec4 c = placedShape(k, true);
            float own = uOwn[k] * clamp(c.b, 0.0, 1.0);
            if (own > 0.0) {
                vec2 ab = c.rg / max(c.b, 1e-4);
                // Hue depth turns the video's own colours by the hue's move from the starting root
                // hue (the short way round), so at the starting hue or depth 0 it shows as it is.
                if (uHueDepth[k] > 0.0) {
                    float t = uHueDepth[k] * (mod(hue - kStartHue + kHalfTurn, kTurn) - kHalfTurn);
                    ab = mat2(cos(t), sin(t), -sin(t), cos(t)) * ab;
                }
                colour = mix(colour, ownColour(v, ab, uSat[k], uBright[k]), own);
            }
        }
        if (s[k].g > 0.0)
            colour = mix(colour, shapeColour(max(v, 0.6), hue + uEdgeHue[k], 1.0, uBright[k]), clamp(s[k].g, 0.0, 1.0));
        }
        if (uOnly >= 0) {
            // The one layer for its chain: coloured on black, coverage in alpha; nothing stacked.
            wetColour = vec4(colour * alpha, alpha);
            dryColour = vec4(0.0);
            return;
        }
        float amount = uAmount[k] * alpha;
        bool extended = uMode[k] >= 23;
        float visible = extended ? min(2.0 * uAmount[k], 1.0) : uAmount[k];
        float presence = visible * alpha * smoothstep(0.0, 0.05, uLevel[k]);  // how much this layer is there at all
        wet = applyBlendLayer(uMode[k], uBlendInvert[k] != 0, wet, colour, v, uLevel[k], uAmount[k], alpha * uToTrails[k], wetCover, uLumaKey[k], uKeyHigh[k]);
        wetCover += (1.0 - wetCover) * clamp(presence * uToTrails[k], 0.0, 1.0);
        float dryAmount = amount * (1.0 - uToTrails[k]);
        if (dryAmount > 0.0) {
            dry = applyBlendLayer(uMode[k], uBlendInvert[k] != 0, dry, colour, v, uLevel[k], uAmount[k], alpha * (1.0 - uToTrails[k]), dryCover, uLumaKey[k], uKeyHigh[k]);
            dryCover += (1.0 - dryCover) * clamp(presence * (1.0 - uToTrails[k]), 0.0, 1.0);
            // A luma key moved off its old band covers the trails as its key moved, so a bright part
            // it cuts leaves no dark hole (a faint fringe stays below v 0.5; docs/design/mixer-keys.md);
            // the old band with no high end keeps the old cover exactly.
            float cv = v;
            if ((uMode[k] == 8 || uMode[k] == 31) && (customKey(uLumaKey[k]) || uKeyHigh[k].y > uKeyHigh[k].x)) {
                bool inverted = uBlendInvert[k] != 0;
                cv = clamp(v + keyBetween(inverted, v, uLumaKey[k], uKeyHigh[k]) - smoothstep(0.35, 0.65, inverted ? 1.0 - v : v), 0.0, 1.0);
            }
            float covers = extended ? visible * alpha * (1.0 - uToTrails[k]) * mix(cv, 1.0, max(2.0 * uAmount[k] - 1.0, 0.0)) : dryAmount * cv;
            cover += (1.0 - cover) * clamp(covers * uLevel[k], 0.0, 1.0);
            if (uGrade == 2) {
                float sent = inWhole(1.0 - uToTrails[k]);
                float hide = extended ? visible * alpha * mix(cv, 1.0, max(2.0 * uAmount[k] - 1.0, 0.0)) : amount * cv;
                dryAll = applyBlendLayer(uMode[k], uBlendInvert[k] != 0, dryAll, colour, v, uLevel[k], uAmount[k], alpha * sent, dryAllCover, uLumaKey[k], uKeyHigh[k]);
                dryAllCover += (1.0 - dryAllCover) * clamp(presence * sent, 0.0, 1.0);
                allHides += (1.0 - allHides) * clamp(hide * sent * uLevel[k], 0.0, 1.0);
            }
        }
        if (uGrade == 2 && uToTrails[k] > 0.0) {
            float sent = inWhole(uToTrails[k]);
            wetAll = applyBlendLayer(uMode[k], uBlendInvert[k] != 0, wetAll, colour, v, uLevel[k], uAmount[k], alpha * sent, wetAllCover, uLumaKey[k], uKeyHigh[k]);
            wetAllCover += (1.0 - wetAllCover) * clamp(presence * sent, 0.0, 1.0);
        }
    }
    if (uGrade != 0) {
        if (uGrade == 1) wetAll = wet, dryAll = dry, dryAllCover = dryCover, allHides = cover;
        float none = 0.0;
        wet = gradedPart(wet, wetAll, 0.0, 0.0, none);
        dry = gradedPart(dry, dryAll, dryAllCover, allHides, cover);
    }
    wetColour = vec4(wet * uMixLevel, 1.0);
    dryColour = vec4(dry, cover) * uMixLevel;
}

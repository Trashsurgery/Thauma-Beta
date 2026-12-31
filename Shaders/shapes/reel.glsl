// Reel: the shape's video player (a video file, a still picture or the webcam) drawn as a shape
// like any other. Its brightness is the picture's OkLab lightness; its OkLab colour (a and b) goes
// to the shape's colour picture, where the mixer shows as much of the video's own colour as the
// shape's "own colour" asks. Transparent parts of the picture are cut away like a crop.
// Knob A (fit): 0 fills the screen with the picture, 1 shows the whole picture. Beyond the
// picture its mirror images repeat, so higher frequencies tile it without seams.
// Knob B (edge fade): darkens the picture towards its edges, so tiles melt into each other.
// Travel pans the picture sideways.
// View (18 Oct 2026): Picture shows the picture; Motion only what changed since the frame before
// (a still background vanishes, so only movement feeds the trails); Outlines the picture's edges
// as lines. Gain sets how strongly both show what they find. Either way the lines and the moving
// parts keep the video's own colour. The colour key cuts away a band of colours (green screen by
// default) and takes the same colour out of the soft border, so no green fringe is left.
uniform bool uReelTiling;
uniform bvec2 uReelFlip;
uniform float uReelZoom;
uniform float uReelSpan;           // tiling off: picture widths the slide runs before the picture is back
                                   // (the screen's width, never under one picture); 0 = tiling on
uniform sampler2D uVideo;          // the picture, as on a screen (sRGB), upright, mirrored beyond its edges
uniform sampler2D uVideoPrev;      // the picture shown before it (the same picture until there is one)
uniform sampler2D uVideoNext;      // smooth slow motion: the clip's next frame
uniform float uVideoBlend;         // and how far towards it the playhead is, 0..1
uniform float uVideoAspect;        // its width / height; 0 = no picture yet
uniform float uReelScreenAspect;   // the output's width / height
uniform int uReelView;             // 0 picture, 1 motion, 2 outlines
uniform float uReelGain;           // 0..4
uniform vec2 uReelKey;             // x: how wide a band of colours is cut (0 = no key), y: its hue in radians
uniform vec2 uReelKeyOff;          // x: the share cut whole, less 0.6; y: how much the key does not act yet (F1)
uniform vec3 uReelAlphaHigh;       // the alpha range's high end: its band (0, 0 = none), z: how much it does not act (F1)
uniform vec2 uReelAlpha;           // the alpha key (mixer keys, K1): the band the clip's own transparency is
                                   // stretched through; (0, 1) = as the clip was made

vec3 gReelLab = vec3(0.0);  // the last Reel sample's OkLab colour (lightness, a, b)
float gReelAlpha = 1.0;      // and how opaque it is

vec3 reelLinear(vec3 c) {
    c = clamp(c, 0.0, 1.0);
    return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

// Linear light to OkLab, from the published OkLab maths.
vec3 reelOklab(vec3 c) {
    vec3 lms = vec3(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b,
                    0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b,
                    0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b);
    lms = pow(max(lms, vec3(0.0)), vec3(1.0 / 3.0));
    return vec3(0.2104542553 * lms.x + 0.7936177850 * lms.y - 0.0040720468 * lms.z,
                1.9779984951 * lms.x - 2.4285922050 * lms.y + 0.4505937099 * lms.z,
                0.0259040371 * lms.x + 0.7827717662 * lms.y - 0.8086757660 * lms.z);
}

// The picture at uv, blended towards the next frame for smooth slow motion.
vec4 reelSample(vec2 uv) {
    if (!uReelTiling && (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0))))) return vec4(0.0);
    vec4 c = texture(uVideo, uv);
    return uVideoBlend > 0.0 ? mix(c, texture(uVideoNext, uv), uVideoBlend) : c;
}

float shapeReel(vec2 q, vec2 k, float travel, float clock, float aa) {
    gReelLab = vec3(0.0);
    gReelAlpha = 1.0;
    if (uVideoAspect <= 0.0) return 0.0;
    // The picture's height in screen heights: covering the screen at fit 0, all of it at fit 1.
    float cover = max(uReelScreenAspect / uVideoAspect, 1.0);
    float contain = min(uReelScreenAspect / uVideoAspect, 1.0);
    float h = mix(cover, contain, clamp(k.x, 0.0, 1.0));
    vec2 uv = q / vec2(uVideoAspect * h, h) + 0.5;
    // q already contains frequency. Reverse its scale in both modes: increasing
    // frequency enlarges the picture/tiles; decreasing it makes smaller repeats.
    uv = (uv - 0.5) / (uReelZoom * uReelZoom) + 0.5;
    if (uReelSpan > 0.0) {
        // Tiling off (Athron, 2 Nov 2026, his B): the one picture slides across the screen and
        // comes back in at the other side as it leaves, never gone and never popping back.
        uv.x = 0.5 + mod(uv.x - 0.5 + travel + 0.5 * uReelSpan, uReelSpan) - 0.5 * uReelSpan;
    } else {
        uv.x += travel;
    }
    if (uReelFlip.x) uv.x = 1.0 - uv.x;
    if (uReelFlip.y) uv.y = 1.0 - uv.y;
    vec4 c = reelSample(uv);
    // Edge fade: by the distance to the nearest edge of a tile, in picture heights.
    vec2 toEdge = 0.5 - abs(fract(uv) - 0.5);
    float fade = 1.0;
    if (k.y > 0.0) fade = smoothstep(0.0, 0.5 * k.y, min(toEdge.x * uVideoAspect, toEdge.y));
    vec3 lab = reelOklab(reelLinear(c.rgb));
    float clipAlpha = clamp(c.a, 0.0, 1.0);
    float alpha = clipAlpha;
    // The alpha key: chokes, fills or hardens the clip's own see-through parts. The ends are taken
    // as they are, so a solid part stays exactly solid and an empty part exactly empty.
    if (uReelAlpha != vec2(0.0, 1.0) && uReelAlpha.y > uReelAlpha.x)
        alpha = alpha <= uReelAlpha.x ? 0.0 : (alpha >= uReelAlpha.y ? 1.0 : (alpha - uReelAlpha.x) / (uReelAlpha.y - uReelAlpha.x));
    // The range's high end (F1): what is more solid than it goes too. Shut, the clip keeps its own parts.
    if (uReelAlphaHigh.y > uReelAlphaHigh.x) alpha *= 1.0 - smoothstep(uReelAlphaHigh.x, uReelAlphaHigh.y, clipAlpha);
    if (uReelAlphaHigh.z > 0.0) alpha = mix(alpha, clipAlpha, uReelAlphaHigh.z);
    if (uReelKey.x > 0.0) {
        // The colours cut away: uReelKey.x times 60 degrees either side of the key's hue, the outer
        // part of it fading out (40% before F1); greys and near-greys are never cut, whatever their
        // hue reads as.
        float width = uReelKey.x * kHalfTurn / 3.0;
        float h = atan(lab.z, lab.y) - uReelKey.y;
        float off = abs(atan(sin(h), cos(h)));
        float cut = (1.0 - smoothstep((0.6 + uReelKeyOff.x) * width, width, off)) * smoothstep(0.03, 0.08, length(lab.yz));
        cut *= 1.0 - uReelKeyOff.y;  // eased in from shut
        alpha *= 1.0 - cut;
        lab.yz *= 1.0 - cut;
    }
    if (uReelView == 1) {
        float moved = clamp(2.0 * uReelGain * length(c.rgb - texture(uVideoPrev, uv).rgb), 0.0, 1.0);
        lab = vec3(moved, lab.yz * moved);
    } else if (uReelView == 2) {
        // The slope of the lightness across about a pixel on screen (never finer than the picture's own pixels).
        vec2 d = max(fwidth(uv), 1.0 / vec2(textureSize(uVideo, 0)));
        float lx = reelOklab(reelLinear(reelSample(uv + vec2(d.x, 0.0)).rgb)).x - reelOklab(reelLinear(reelSample(uv - vec2(d.x, 0.0)).rgb)).x;
        float ly = reelOklab(reelLinear(reelSample(uv + vec2(0.0, d.y)).rgb)).x - reelOklab(reelLinear(reelSample(uv - vec2(0.0, d.y)).rgb)).x;
        float line = clamp(2.0 * uReelGain * length(vec2(lx, ly)), 0.0, 1.0);
        lab = vec3(line, lab.yz * line);
    }
    gReelLab = lab * fade;
    gReelAlpha = alpha;
    return clamp(lab.x * fade, 0.0, 1.0);
}

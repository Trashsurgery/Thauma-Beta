// Shape colours, part 2 (after common.glsl): the colour model the mixer, the panel's thumbnails
// and paint share. Saturation walks along the edge of what the screen can show, from white (0)
// to the most vivid colour of the hue (1), always as colourful as that lightness allows;
// brightness and the shape's value then scale the colour towards black, keeping its hue.
// The walk is a table over hue (across) and saturation (down) of OkLab lightness and chroma,
// made by the program from the OkLab maths (src/mixer.cpp) and read here the same way, four
// corners blended, so the self-check can predict every colour.
uniform sampler2D uColourTable;  // kColourHues x kColourSats, r lightness, g chroma
const int kColourHues = 1024;
const int kColourSats = 65;

vec2 colourTableAt(int x, int y) { return texelFetch(uColourTable, ivec2(x, y), 0).rg; }

// The point of the walk for a hue (radians) and saturation: lightness and chroma.
vec2 shapeColourPath(float hue, float saturation) {
    float x = fract(hue / kTurn) * float(kColourHues);
    if (x >= float(kColourHues)) x = 0.0;
    float y = clamp(saturation, 0.0, 1.0) * float(kColourSats - 1);
    int x0 = int(x), x1 = (x0 + 1) % kColourHues;
    int y0 = min(int(y), kColourSats - 2);
    float fx = x - float(x0), fy = y - float(y0);
    return mix(mix(colourTableAt(x0, y0), colourTableAt(x1, y0), fx),
               mix(colourTableAt(x0, y0 + 1), colourTableAt(x1, y0 + 1), fx), fy);
}

// OkLCh (lightness, chroma, hue in radians) to linear light.
vec3 lchToLinear(float lightness, float chroma, float hue) {
    return labToLinear(vec3(lightness, chroma * cos(hue), chroma * sin(hue)));
}

// A shape value 0..1 coloured with hue (radians), saturation and brightness, all 0..1.
// Brightness and value darken the colour but keep its chroma, as deep as the screen can show
// at that lightness (below the most vivid colour, that is its chroma scaled with the lightness).
vec3 shapeColour(float value, float hue, float saturation, float brightness) {
    vec2 p = shapeColourPath(hue, saturation);
    vec2 cusp = shapeColourPath(hue, 1.0);
    float l = brightness * value * p.x;
    float c = min(p.y, cusp.y * l / max(cusp.x, 1e-4));
    return lchToLinear(l, c, hue);
}

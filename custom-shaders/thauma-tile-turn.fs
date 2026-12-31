/*{
    "DESCRIPTION": "Thauma example: the picture cut into square tiles, each turned on its own centre by a slowly changing angle, with gaps between them and a colour shift that follows the turn.",
    "CREDIT": "Written for Thauma",
    "ISFVSN": "2",
    "CATEGORIES": ["Geometry"],
    "INPUTS": [
        {"NAME": "inputImage", "TYPE": "image"},
        {"NAME": "tiles", "TYPE": "long", "VALUES": [2, 3, 4, 6, 8, 12], "LABELS": ["2", "3", "4", "6", "8", "12"], "DEFAULT": 4},
        {"NAME": "turn", "TYPE": "float", "MIN": 0.0, "MAX": 1.0, "DEFAULT": 0.35},
        {"NAME": "shift", "TYPE": "float", "MIN": 0.0, "MAX": 1.0, "DEFAULT": 0.2},
        {"NAME": "gap", "TYPE": "float", "MIN": 0.0, "MAX": 0.25, "DEFAULT": 0.06}
    ]
}*/

// Each tile has its own slow angle from a simple hash of its place; the colour channels are
// rotated a little with the tile, so turned tiles also shift in colour.

float tileHash(vec2 cell) {
    return fract(sin(dot(cell, vec2(41.3, 289.1))) * 15731.743);
}

vec3 spinColour(vec3 c, float a) {
    // Turns the colour round the grey axis by angle a.
    vec3 k = vec3(0.57735);
    float co = cos(a), si = sin(a);
    return c * co + cross(k, c) * si + k * dot(k, c) * (1.0 - co);
}

void main() {
    vec2 uv = isf_FragNormCoord;
    float aspect = RENDERSIZE.x / RENDERSIZE.y;
    vec2 p = vec2(uv.x * aspect, uv.y) * float(tiles);
    vec2 cell = floor(p);
    vec2 local = p - cell - 0.5;
    float own = tileHash(cell);
    float angle = turn * 3.1415927 * sin(TIME * (0.2 + 0.3 * own) + own * 6.2831853);
    float c = cos(angle), s = sin(angle);
    vec2 turned = vec2(c * local.x - s * local.y, s * local.x + c * local.y);
    float edge = 0.5 - gap;
    float soft = float(tiles) / RENDERSIZE.y;  // about a pixel, so turning edges do not crawl
    float inside = (1.0 - smoothstep(edge - soft, edge, abs(turned.x))) * (1.0 - smoothstep(edge - soft, edge, abs(turned.y)));
    vec2 source = (cell + 0.5 + turned) / float(tiles);
    source.x /= aspect;
    vec3 colour = IMG_NORM_PIXEL(inputImage, clamp(source, 0.0, 1.0)).rgb;
    colour = max(spinColour(colour, angle * shift * 2.0), 0.0);
    gl_FragColor = vec4(colour * inside, 1.0);
}

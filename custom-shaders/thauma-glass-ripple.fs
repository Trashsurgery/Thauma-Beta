/*{
    "DESCRIPTION": "Thauma example: the picture seen through rippled glass. Rings of ripples spread from the middle and bend what is behind them.",
    "CREDIT": "Written for Thauma",
    "ISFVSN": "2",
    "CATEGORIES": ["Distortion"],
    "INPUTS": [
        {"NAME": "inputImage", "TYPE": "image"},
        {"NAME": "ripples", "TYPE": "float", "MIN": 2.0, "MAX": 40.0, "DEFAULT": 12.0},
        {"NAME": "depth", "TYPE": "float", "MIN": 0.0, "MAX": 0.05, "DEFAULT": 0.015},
        {"NAME": "speed", "TYPE": "float", "MIN": 0.0, "MAX": 4.0, "DEFAULT": 1.0},
        {"NAME": "sheen", "TYPE": "float", "MIN": 0.0, "MAX": 1.0, "DEFAULT": 0.3}
    ]
}*/

// A ring wave travels outwards; each point is pushed along the wave's slope, as glass of
// uneven thickness would bend the light. Where the glass slopes most it catches a little light.

void main() {
    vec2 uv = isf_FragNormCoord;
    float aspect = RENDERSIZE.x / RENDERSIZE.y;
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
    float r = length(p);
    float wave = ripples * 6.2831853 * r - TIME * speed * 6.2831853;
    float slope = cos(wave) * smoothstep(0.0, 0.08, r);
    vec2 away = r > 0.0001 ? p / r : vec2(0.0);
    vec2 bent = uv + away * slope * depth / vec2(aspect, 1.0);
    vec4 colour = IMG_NORM_PIXEL(inputImage, clamp(bent, 0.0, 1.0));
    float catchLight = sheen * 0.25 * max(slope, 0.0) * max(slope, 0.0);
    gl_FragColor = vec4(colour.rgb + catchLight, 1.0);
}

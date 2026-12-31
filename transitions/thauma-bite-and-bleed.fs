/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Horror"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Bitten and Bleeding: Offset circular bites chew through the edges; dark blood runs down from the ragged punctures.",
    "ISFVSN": "2",
    "INPUTS": [
        {
            "NAME": "startImage",
            "TYPE": "image"
        },
        {
            "NAME": "endImage",
            "TYPE": "image"
        },
        {
            "NAME": "progress",
            "TYPE": "float",
            "MIN": 0,
            "MAX": 1,
            "DEFAULT": 0
        }
    ]
}*/

// Original Thauma transition. MIT; see LICENSE.
// No clock-driven noise: scrubbing progress is deterministic in either direction.
float gh(vec2 p) {
    vec3 q = fract(vec3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}
float gn(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(gh(i), gh(i + vec2(1,0)), f.x),
               mix(gh(i + vec2(0,1)), gh(i + vec2(1,1)), f.x), f.y);
}
float grit(vec2 p) {
    return 0.57 * gn(p) + 0.29 * gn(p * 2.03 + 7.1) + 0.14 * gn(p * 4.11 + 19.7);
}
vec2 metric(vec2 uv) {
    return (uv - 0.5) * vec2(RENDERSIZE.x / max(RENDERSIZE.y, 1.0), 1.0);
}
float pulse(float p) { return 16.0 * p * p * (1.0-p) * (1.0-p); }
float front(float field, float p, float width) {
    return smoothstep(field - width, field + width, p * (1.0 + 2.0*width) - width);
}
float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }
vec4 oldAt(vec2 uv) {
    vec2 edge = min(uv, 1.0-uv);
    float inside = step(0.0, min(edge.x, edge.y));
    return IMG_NORM_PIXEL(startImage, clamp(uv, 0.0, 1.0)) * inside;
}
vec4 newAt(vec2 uv) {
    vec2 edge = min(uv, 1.0-uv);
    float inside = step(0.0, min(edge.x, edge.y));
    return IMG_NORM_PIXEL(endImage, clamp(uv, 0.0, 1.0)) * inside;
}
// Convex image mix, then multiplication by a pigment in [0,1]. Never additive,
// screen, channel-wise maximum, exposure lift or an invented white edge.
vec4 dirtyMix(vec2 a, vec2 b, float reveal, float dirt, vec3 pigment) {
    vec3 c = mix(oldAt(a).rgb, newAt(b).rgb, clamp(reveal, 0.0, 1.0));
    c *= mix(vec3(1.0), clamp(pigment, 0.0, 1.0), clamp(dirt, 0.0, 0.94));
    return vec4(c, 1.0);
}

vec4 transition(vec2 uv, float p) {
    float e = pulse(p);

    float wound = 2.0;
    for (int i=0;i<7;++i) {
        float f=float(i);
        vec2 c=vec2(gh(vec2(f,8.0)),gh(vec2(f,13.0)));
        c = mix(c,vec2(mod(f,2.0),c.y),0.65);
        vec2 d=uv-c;
        float angle=atan(d.y,d.x);
        float bite=length(d)*(1.0+0.15*cos(angle*11.0+f));
        wound=min(wound,0.08+f*0.036+bite*1.26);
    }
    float lane=gn(vec2(uv.x*49.0,5.0));
    float run=pow(lane,5.0)*smoothstep(0.08,0.75,p)*(1.0-uv.y);
    float m=front(clamp(wound-run*0.21,0.025,0.975),p,0.048);
    vec2 a=uv+vec2(e*0.014*sin(uv.y*56.0),e*run*0.23);
    float scar=4.0*m*(1.0-m);
    return dirtyMix(a,uv,m,e*(0.20+0.51*scar+0.33*run),vec3(0.38,0.018,0.025));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}


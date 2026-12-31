/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Grime"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Root Rot: Branching black roots travel up from below, fork into smaller fibres and pull apart patches of the old picture along their infected paths.",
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

    vec2 q=metric(uv);
    float trunk=10.0;
    float reach=0.0;
    for (int i=0; i<5; ++i) {
        float id=float(i), x=(id-2.0)*0.33;
        float wave=0.10*sin(uv.y*6.5+id*2.1)+0.045*sin(uv.y*19.0+id);
        float d=abs(q.x-x-wave);
        float branch=abs(abs(q.x-x-wave)-0.13*sin(uv.y*12.0+id*3.0));
        float width=0.018+0.034*(1.0-uv.y);
        float root=exp(-d/width)+0.42*exp(-branch/0.011);
        trunk=min(trunk,d);
        reach=max(reach,root);
    }
    float soil=grit(vec2(q.x*33.0,q.y*17.0));
    float field=clamp(0.12+uv.y*0.59+0.30*(1.0-clamp(reach,0.0,1.0))+0.10*(soil-0.5),0.035,0.96);
    float m=front(field,p,0.085), rootline=clamp(reach,0.0,1.0);
    vec2 tug=vec2(sin(uv.y*19.0)*rootline, -rootline)*e*0.06;
    return dirtyMix(uv+tug,uv-tug*0.35,m,e*(0.18+0.55*rootline+0.18*soil),vec3(0.105,0.075,0.035));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}


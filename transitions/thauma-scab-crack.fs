/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Grime"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Scab Crack: A dry polygonal crust splits along connected cracks; fissures open first and spread into the plates, which shrink toward their centres like detached scabs.",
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

    vec2 q=metric(uv)*6.5, cell=floor(q), f=fract(q);
    float d1=10.0,d2=10.0,id=0.0;
    vec2 local=vec2(0);
    for(int y=-1;y<=1;++y) for(int x=-1;x<=1;++x) {
        vec2 key=cell+vec2(x,y);
        vec2 delta=f-vec2(x,y)-0.2-0.6*vec2(gh(key+8.0),gh(key+31.0));
        float d=length(delta);
        if(d<d1) { d2=d1; d1=d; id=gh(key+53.0); local=delta; }
        else d2=min(d2,d);
    }
    float border=d2-d1;
    float crack=1.0-smoothstep(0.008,0.10,border);
    float field=clamp(0.11+0.69*smoothstep(0.0,0.55,border)+0.16*id+
        0.07*(grit(q*17.0)-0.5),0.035,0.96);
    float m=front(field,p,0.08);
    vec2 shrink=local/6.5*e*(0.16+0.7*p);
    return dirtyMix(uv+shrink,uv,m,e*(0.15+0.70*crack+0.17*grit(q*39.0)),vec3(0.16,0.05,0.035));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}


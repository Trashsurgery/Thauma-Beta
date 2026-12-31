/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Intense"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Root Rot Intense: A dense branching root mat climbs from below; thick crooked trunks fork into fine capillaries, knot into rotten nodules and pull the surface apart along their infected paths.",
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


// Domain-warped, multiscale material detail. No time/random-frame reseeding.
float rag(vec2 p) {
    vec2 w=vec2(gn(p*0.61+3.1),gn(p*0.73-7.4))-0.5;
    p+=w*1.7;
    return 0.53*gn(p)+0.27*gn(p*2.13+9.7)+0.13*gn(p*4.37-3.1)+0.07*gn(p*8.63+17.1);
}

vec4 transition(vec2 uv, float p) {
    float e=pulse(p);

    vec2 q=metric(uv);float roots=0.0;vec2 tug=vec2(0.0);
    for(int i=0;i<7;++i){float f=float(i),x=(f-3.0)*0.27;
        float path=x+0.12*sin(uv.y*8.0+f*2.0)+0.06*sin(uv.y*23.0+f);
        float dx=q.x-path,width=0.009+0.026*(1.0-uv.y);
        float trunk=exp(-abs(dx)/width);
        float fork=exp(-abs(abs(dx)-0.11*sin(uv.y*19.0+f*3.0))/0.009);
        float fibre=exp(-abs(sin(dx*113.0+uv.y*47.0+f*4.0))*21.0)*exp(-abs(dx)*9.0);
        float root=trunk+0.64*fork+0.37*fibre;roots=max(roots,root);
        tug+=vec2(sign(dx)*root,-root)*0.038;
    }
    float soil=rag(q*43.0),nodule=pow(rag(q*19.0),3.0);
    float field=clamp(0.09+uv.y*0.62+0.30*(1.0-clamp(roots,0.0,1.0))+0.13*(soil-0.5)-nodule*0.17,0.04,0.96);
    return dirtyMix(uv+e*tug,uv-e*tug*0.4,front(field,p,0.06),e*(0.29+0.53*roots+0.31*soil+0.39*nodule),vec3(0.065,0.045,0.015));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}


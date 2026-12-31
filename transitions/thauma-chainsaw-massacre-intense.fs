/*{
    "CATEGORIES": [
        "Transition",
        "Thauma Intense"
    ],
    "CREDIT": "Written for Thauma (MIT, see LICENSE)",
    "DESCRIPTION": "Chainsaw Massacre Intense: A broad travelling chain chews a ragged trench; double rows of hooked teeth rake the kerf, throwing torn splinters and dragging the severed slabs in opposing directions.",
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

    vec2 q=uv-0.5, n=vec2(-0.64,0.77), t=vec2(0.77,0.64);
    float x=dot(q,t)+0.5, y=dot(q,n);
    float chew=rag(vec2(x*23.0,y*71.0));
    float head=p*1.5-0.25, passed=1.0-smoothstep(head-0.09,head+0.04,x);
    float tooth=pow(0.5+0.5*sin(x*207.0-p*72.0+sin(y*53.0)),3.0);
    float trench=abs(y+0.035*(chew-0.5))-e*(0.025+0.10*passed);
    float chain=1.0-smoothstep(0.0,0.025,trench-0.024*tooth);
    float hook=exp(-abs(abs(y)-e*0.13)*57.0)*tooth*passed;
    float splinter=pow(rag(vec2(x*47.0,y*9.0)),3.0)*exp(-abs(y)*7.0)*passed;
    float tear=passed*(0.12+0.58*p)*e;
    vec2 a=uv-n*sign(y)*(tear+hook*0.09*e)-t*e*passed*(0.07+0.12*chew);
    a+=n*e*0.035*sin(x*83.0-p*17.0)*passed;
    float field=clamp(0.12+abs(y)*1.22+x*0.36+0.12*(chew-0.5)-0.20*splinter,0.04,0.96);
    float m=front(field,p,0.045);
    return dirtyMix(a,uv+t*e*hook*0.07,m,e*(0.22+0.69*chain*passed+0.50*hook+0.40*splinter),vec3(0.16,0.025,0.012));
}
void main() {
    vec2 uv = isf_FragNormCoord;
    float p = clamp(progress, 0.0, 1.0);
    if (p <= 0.0) gl_FragColor = IMG_NORM_PIXEL(startImage, uv);
    else if (p >= 1.0) gl_FragColor = IMG_NORM_PIXEL(endImage, uv);
    else gl_FragColor = transition(uv, p);
}


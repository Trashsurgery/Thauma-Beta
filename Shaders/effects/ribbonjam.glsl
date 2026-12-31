// Analogue slip and time slicing share soft ribbon boundaries.
// Set B (15 Nov 2026, docs/design/effects-set-b.md): knobs 6 to 9, each the old picture at its middle.
// Knob 6 hue shift: each ribbon's colour turned round the wheel, by a hue of its own (left) or by
// its place down the stack, a rainbow (right). Knob 7 tilt: the ribbons slant, up to upright at
// either end, the slip running along them. Knob 8 wave: the ribbons bend, into zigzags (left) or
// smooth waves (right), drifting on the clock. Knob 9 seams: a thin line between ribbons, a dark gap
// (left) or bright tape noise flickering along it (right).
// Where the ribbons slide, across the picture (in picture coordinates): sideways at rest, along the
// slanted ribbons with tilt.
vec2 gRibbonAlong = vec2(1.0, 0.0);
vec2 ribbonFold(vec2 at) { return 1.0 - abs(1.0 - mod(at, 2.0)); }
vec3 ribbonSample(vec2 uv,float lane) {
    float phase=kTurn*uPhase;
    float bend=sin(phase+lane*1.73)+0.35*sin(phase*2.0-lane*0.71);
    float slip=0.08*extendedReach(uKnob.y,3.0)*bend;
    // Folded back at the left and right edges, so a slid ribbon never drags the edge column out
    // as streaks (ribbonjam-1).
    vec2 at=vec2(1.0-abs(1.0-mod(uv.x+slip,2.0)),uv.y);
    if(gRibbonAlong.y!=0.0)at=ribbonFold(uv+slip*gRibbonAlong);
    float age=extendedReach(uKnob.z,1.15)*0.85*(0.5+0.5*sin(lane*2.31+phase));
    vec3 c=pastFast(at,age);
    float fringe=0.004*uKnob.y;
    if(gRibbonAlong.y==0.0){
        c.r=pastFast(vec2(1.0-abs(1.0-mod(at.x+fringe,2.0)),at.y),age).r;
        c.b=pastFast(vec2(1.0-abs(1.0-mod(at.x-fringe,2.0)),at.y),age).b;
    }else{
        c.r=pastFast(ribbonFold(at+fringe*gRibbonAlong),age).r;
        c.b=pastFast(ribbonFold(at-fringe*gRibbonAlong),age).b;
    }
    float hue=(uKnob2.x-0.5)*2.0;
    if(hue!=0.0){
        float rows=mix(3.0,40.0,extendedReach(uKnob.x,2.08));
        float share=hue<0.0?cellRandom(ivec2(int(lane),7),0x7b1au)-0.5:lane/rows;
        c=turnHue(c,abs(hue)*kTurn*share);
    }
    return c;
}
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    float rows=mix(3.0,40.0,extendedReach(uKnob.x,2.08));
    // Where across the stack this pixel lies, 0..1 (uv.y at rest).
    float y01=uv.y;
    float tilt=(uKnob2.y-0.5)*2.0;
    if(tilt!=0.0){
        float ang=0.5*kHalfTurn*tilt;
        vec2 pp=toPlane(uv);
        vec2 n=vec2(-sin(ang),cos(ang));
        y01=dot(pp,n)/(0.5*uAspect*abs(sin(ang))+0.5*abs(cos(ang)))*0.5+0.5;
        gRibbonAlong=vec2(cos(ang),sin(ang)*uAspect);
    }
    float wave=(uKnob2.z-0.5)*2.0;
    if(wave!=0.0){
        float along=dot(toPlane(uv),vec2(gRibbonAlong.x,gRibbonAlong.y/uAspect));
        float w=fract(3.0*along+uPhase);
        float shape=wave>0.0?sin(kTurn*w):1.0-4.0*abs(w-0.5);
        y01+=abs(wave)*0.06*shape;
    }
    float y=y01*rows;
    float lane=floor(y),f=fract(y);
    float feather=mix(0.02,0.48,uDetail);
    vec3 c=ribbonSample(uv,lane);
    if(f<feather)c=mix(ribbonSample(uv,lane-1.0),c,0.5+0.5*smoothstep(0.0,feather,f));
    if(f>1.0-feather)c=mix(c,ribbonSample(uv,lane+1.0),0.5*smoothstep(1.0-feather,1.0,f));
    float seams=(uKnob2.w-0.5)*2.0;
    if(seams!=0.0){
        // About a pixel and a half of a 1080-line picture either side of each boundary.
        float half_=max(1.5, 1.2/max(uPixelScale, 1e-3))/1080.0*rows;  // at least about a real pixel
        float near=min(f,1.0-f);
        float lineW=abs(seams)*(1.0-smoothstep(0.5*half_,half_,near));
        if(seams<0.0)c*=1.0-0.85*lineW;
        else{
            float noise=cellRandom(ivec2(int(gl_FragCoord.x*0.25),int(lane)),uint(uFrame/2)*0x9E37u+3u);
            c=mix(c,vec3(0.25+0.9*noise),0.8*lineW);
        }
    }
    return fadeIn(base,c,uAmount);
}

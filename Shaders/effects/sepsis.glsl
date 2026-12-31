// Infected blisters: jittered colonies, pitted rims and non-emissive bile. Each point weighs the
// colonies round it by nearness (a soft nearest), so where two blisters meet the pull, swelling and
// crust run smoothly from one to the other instead of cracking along a line (sepsis-1, 12 Nov 2026).
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    vec2 q=toPlane(uv)*mix(5.0,19.0,extendedReach(uKnob.x,1.8)), cell=floor(q);
    float near[9]; vec2 dir[9]; float seeds[9];
    float nearest=10.0;
    for(int y=-1;y<=1;++y) for(int x=-1;x<=1;++x) {
        int n=(y+1)*3+(x+1);
        vec2 id=cell+vec2(x,y);
        float a=cellRandom(ivec2(id),723u), b=cellRandom(ivec2(id),924u);
        vec2 d=q-id-vec2(0.2+0.6*a,0.2+0.6*b);
        near[n]=length(d); dir[n]=d; seeds[n]=a;
        nearest=min(nearest,near[n]);
    }
    // Spread, knob 6 (effect upgrades, train 5, 12 Nov 2026): nothing at its middle. Each colony
    // slowly grows and recedes on its own, once a turn of the clock: to the right it swells to twice
    // its size at the peak, to the left it shrinks to half, a pit. (It was meant to take eight turns,
    // but the clock wraps every turn, so it played an eighth and snapped back; 20 Nov 2026, horror-fx.md.)
    float spread=(uKnob2.x-0.5)*2.0;
    float weights=0.0, blister=0.0, rim=0.0;
    vec2 pull=vec2(0.0);
    for(int n=0;n<9;++n) {
        float w=exp(-(near[n]-nearest)*14.0);
        float swell=0.55+0.45*sin(kTurn*(uPhase+seeds[n]));
        float size=0.45+0.80*swell;
        if (abs(spread)>1e-4) size*=exp2(spread*(0.5+0.5*sin(kTurn*(uPhase+seeds[n]*3.0))));
        float b=exp(-near[n]*near[n]*mix(22.0,3.0,uKnob.y)/size);
        pull+=w*dir[n]*b*(0.02+0.08*swell);
        blister+=w*b;
        rim+=w*exp(-pow(abs((near[n]-0.40*(0.75+0.25*swell))*11.0),2.0));
        weights+=w;
    }
    pull/=weights; blister/=weights; rim/=weights;
    vec2 a=uv+pull*extendedReach(uKnob.y,2.5);
    float scab=softNoise(q*7.0,725u);
    float crust=clamp(uKnob.z*(0.28+0.65*blister+0.65*uDetail*scab+0.25*rim),0.0,0.97);
    vec3 c=fetch(uPicture,a).rgb*mix(vec3(1.0),vec3(0.20,0.24,0.015),crust);
    return fadeIn(base,c,uAmount);
}

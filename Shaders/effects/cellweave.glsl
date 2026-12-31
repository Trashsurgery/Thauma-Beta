// Nine softly overlapping cell lenses sample staggered moments from history.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    float size=mix(0.035,0.25,extendedReach(uKnob.x,1.93));
    vec2 p=toPlane(uv),cell=floor(p/size);
    vec3 sum=vec3(0.0);float total=0.0;
    for(int j=-1;j<=1;++j)for(int i=-1;i<=1;++i) {
        vec2 id=cell+vec2(i,j);
        vec2 centre=(id+0.5)*size;
        float seed=fract(sin(dot(id,vec2(12.9898,78.233)))*43758.5453);
        vec2 d=(p-centre)/size;
        float radius=length(d);
        float weight=1.0-smoothstep(0.35,0.85,radius);
        if(weight<=0.0)continue;
        float lens=1.0-extendedReach(uKnob.y,1.6)*0.5*max(1.0-radius*radius,0.0);
        float angle=0.22*extendedReach(uKnob.y,1.6)*sin(kTurn*(uPhase+seed));
        // Spin (knob 6, effect upgrades train D, 13 Nov 2026): every lens turned, up to half a turn
        // either way; none at the middle.
        angle+=(uKnob2.x-0.5)*kTurn;
        // Each cell's look-point also drifts round a small circle once a turn, in its own phase,
        // so Speed shows; with Speed at nothing (the clock stopped) the cells read where they did.
        float wander=kTurn*(uPhase+seed*7.0);
        vec2 look=0.12*size*vec2(cos(wander),sin(wander))*smoothstep(0.0,0.05,uKnob.w);
        vec2 at=centre+look+turn(d*size*lens,angle);
        vec3 c=pastFast(toUV(at),extendedReach(uKnob.z,1.15)*0.85*seed);
        float border=1.0-smoothstep(0.40,0.70,radius);
        c*=mix(1.0,0.55+0.45*border,uDetail);
        sum+=c*weight;total+=weight;
    }
    return fadeIn(base,total>0.0?sum/total:base,uAmount);
}

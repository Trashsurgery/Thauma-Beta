// Gravity trails with continuous periodic flow; no accumulated render target.
// 12 Nov 2026 (bloodletting-1, -2, -3): each trail runs down from its wound and then fades where it
// lies before the next one starts (it used to shrink back up into the wound); the fifth control
// leans the trails, straight down at its middle, as if the picture were tipped.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    float count=mix(7.0,39.0,extendedReach(uKnob.x,1.65));
    // Lean: the lanes slant by up to about 40 degrees either way from the middle.
    float lean=(uDetail-0.5)*1.6;
    float x=uv.x+lean*(uv.y-0.5)/uAspect;
    float lane=floor(x*count), f=fract(x*count);
    float seed=cellRandom(ivec2(lane,3.0),271u);
    float origin=0.32+seed*0.62;
    float time=kTurn*uPhase+seed*kTurn;
    // One run a turn: the trail's head runs down over the first seven tenths, then the whole trail
    // fades in place over the last fifth while the next run starts from the wound.
    float run=fract(uPhase+seed);
    float most=mix(0.04,0.85,extendedReach(uKnob.y,1.6));
    float reach=most*(0.3+0.7*smoothstep(0.0,0.7,run));
    float fade=1.0-0.75*smoothstep(0.8,1.0,run);
    float down=origin-uv.y;
    float wound=exp(-pow(abs((f-0.5)*8.0),2.0))*exp(-abs(down)*91.0);
    float streak=exp(-pow(abs((f-0.5)*mix(18.0,3.0,uKnob.z)),2.0))*fade;
    streak*=smoothstep(-0.012,0.025,down)*(1.0-smoothstep(reach-0.04,reach+0.02,down));
    float clot=softNoise(vec2(uv.x*179.0,uv.y*71.0),312u);
    float stain=clamp((wound+streak*(0.70+0.3*clot))*uKnob.z,0.0,1.0);
    vec2 a=uv+vec2(0.004*sin(down*59.0+time)-lean*reach*0.22/uAspect,reach*0.22)*streak*extendedReach(uKnob.y,1.6);
    vec3 c=fetch(uPicture,a).rgb*mix(vec3(1.0),vec3(0.43,0.018,0.035),stain);
    c*=1.0-0.5*stain*clot*0.37;  // the clot shade the fifth control gave at its middle
    // Gloss, knob 7 (effect upgrades, train 3, 12 Nov 2026): nothing at its middle. To the right each
    // trail is a wet tube: its rims catch the picture's own light (up to 1.6 times what is there,
    // and a pale wet shine on top, so a dark trail shows it too) and its middle sinks darker, so the
    // trail stands off the picture; to the left the blood has dried, darker brown, flat, with a
    // dusty grain.
    float gloss=(uKnob2.y-0.5)*2.0;
    if (abs(gloss)>1e-4) {
        float across=abs(f-0.5)*mix(18.0,3.0,uKnob.z)*0.5;  // 0 at the trail's middle, about 1 at its rim
        float body=streak*smoothstep(0.0,0.3,stain);
        if (gloss>0.0) {
            float rim=exp(-pow(abs((across-0.75)*3.0),2.0));
            c*=1.0+gloss*body*(1.6*rim-0.6*(1.0-smoothstep(0.0,0.5,across)));
            c+=gloss*body*rim*vec3(0.24,0.21,0.2);  // the wet shine
        } else {
            float dust=softNoise(vec2(uv.x*230.0*uAspect,uv.y*230.0),613u);
            c=mix(c,c*vec3(0.55,0.42,0.33)*(0.75+0.3*dust),-gloss*body);
        }
    }
    // Pool, knob 6 (effect upgrades, train 2, 12 Nov 2026): nothing at its middle. To the right a
    // smooth pool of blood rises from the bottom edge, up to a third of the screen, its surface
    // rippling slowly with the flow and catching a thin line of light; to the left a clotted crust
    // gathers there instead, broken into lumps that darken toward the edge.
    float pool=(uKnob2.x-0.5)*2.0;
    if (abs(pool)>1e-4) {
        float depth=0.33*abs(pool);
        // The surface ripples once a turn of the clock, one way and the other, the same across every
        // lane (20 Nov 2026, horror-fx.md): it used to run 0.7 and 1.3 times the lane's own clock, so
        // it hopped when the clock wrapped and stepped at every lane's edge.
        float ripple=kTurn*uPhase;
        float surface=depth*(1.0+0.08*sin(uv.x*23.0*uAspect+ripple)+0.05*sin(uv.x*61.0*uAspect-ripple));
        float inPool=1.0-smoothstep(surface-0.01,surface+0.004,uv.y);
        if (pool>0.0) {
            float deep=clamp((surface-uv.y)/max(depth,1e-3),0.0,1.0);
            vec3 blood=c*mix(vec3(0.55,0.03,0.05),vec3(0.22,0.01,0.02),deep);
            float gloss=exp(-abs(uv.y-surface)*180.0)*0.25*(0.6+0.4*clot);
            c=mix(c,blood+blood*gloss,inPool*pool);
        } else {
            float lump=smoothstep(0.35,0.65,softNoise(vec2(uv.x*97.0*uAspect,uv.y*83.0),907u));
            float crust=inPool*smoothstep(0.0,0.3,surface-uv.y+0.1*lump);
            c=mix(c,c*mix(vec3(0.30,0.02,0.03),vec3(0.12,0.01,0.015),lump),crust*-pool);
        }
    }
    return fadeIn(base,c,uAmount);
}

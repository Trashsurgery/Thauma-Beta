// Quantized glass panes, with chromatic refraction and printed seams.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    float reach=extendedReach(uKnob.x,1.6);
    float cell=mix(0.008,0.12,reach*reach);
    vec2 p=toPlane(uv);
    vec2 drift=vec2(sin(kTurn*uPhase),cos(kTurn*uPhase))*cell*0.15;
    vec2 at=p+drift;
    vec2 centre=(floor(at/cell)+0.5)*cell-drift;
    vec2 local=fract(at/cell);
    vec2 split=vec2(cell*extendedReach(uKnob.z,1.5)*0.45,0.0);
    vec3 c=vec3(mirrored(toUV(centre+split)).r,mirrored(toUV(centre)).g,mirrored(toUV(centre-split)).b);
    float levels=mix(3.0,24.0,uKnob.y);
    vec3 print=fromScreen(floor(toScreen(max(c,vec3(0.0)))*levels+0.5)/levels);
    float seam=min(min(local.x,1.0-local.x),min(local.y,1.0-local.y));
    // The seam covers the same share of a pane at every size. At 1080 lines and above it is the
    // old soft edge, a pixel wide from 0.025 of a pane; under that the pixel takes its own cover
    // of the band a 1080-line picture's edge amounts to (0.025 plus half that picture's pixel),
    // so a seam thinner than a real pixel still weighs what it did. Panes under about six real
    // pixels lose their ink.
    float aa=max(max(fwidth(at.x/cell),fwidth(at.y/cell)),0.005);
    // Lead Width (knob 6, effect upgrades train D, 13 Nov 2026): the seam's share of a pane, a
    // third of the old width at the left to three times at the right; 0.025 at the middle, as before.
    float lead=0.025*exp2((uKnob2.x-0.5)*3.17);
    float pane;
    if(uPixelScale>=1.0){
        pane=smoothstep(lead,lead+aa,seam);
    }else{
        float edge=lead+0.5*max(aa*uPixelScale,0.005);
        pane=1.0-clamp((min(edge,seam+0.5*aa)-max(-edge,seam-0.5*aa))/aa,0.0,1.0);
    }
    float ink=uDetail*smoothstep(3.0,6.0,cell*1080.0*uPixelScale);
    print*=mix(1.0,0.25+0.75*pane,ink);
    return fadeIn(base,print,uAmount);
}

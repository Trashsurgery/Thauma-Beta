// Wet muscular folds: independent broad contraction and fine tissue grooves.
vec3 runEffect(vec2 uv) {
    vec3 base=texture(uPicture,uv).rgb;
    vec2 q=toPlane(uv);
    float t=kTurn*uPhase;
    // Fold Turn and Twist, knobs 6 and 7 (effect upgrades, train 2, 12 Nov 2026): the folds' plane
    // turned up to a quarter turn either way, and wound round the middle by up to half a turn at
    // the screen's edge; both nothing at their middle.
    float foldTurn=(uKnob2.x-0.5)*kHalfTurn, twist=(uKnob2.y-0.5)*kTurn;
    if (abs(foldTurn)>1e-4 || abs(twist)>1e-4) q=turn(q,foldTurn+twist*length(q));
    float fold=sin(q.x*mix(9.0,43.0,extendedReach(uKnob.x,1.8))+2.4*sin(q.y*8.0+t));
    float swell=sin(q.y*15.0-t+fold*1.7);
    // Wet, knob 8 (effect upgrades, train 3, 12 Nov 2026): nothing at its middle. To the right the
    // flesh is wet: the folds breathe slowly (their swelling rises and falls once a turn of the
    // clock; it was meant to take about six, but the clock wraps every turn, so it snapped back each
    // turn: 20 Nov 2026, horror-fx.md) and each crest catches the picture's own light, up to twice
    // what is there; to the left it is dry: the folds flatten and the seams between them sink deeper
    // and darker.
    float wet=(uKnob2.z-0.5)*2.0;
    float bulge=extendedReach(uKnob.y,2.5);
    if (wet>1e-4) bulge*=1.0+0.35*wet*sin(t+fold*0.5);
    else if (wet<-1e-4) bulge*=1.0+0.5*wet;
    vec2 a=uv+vec2(fold*0.13,swell*0.055)*bulge;
    float seam=pow(1.0-abs(fold),2.5);
    float groove=pow(0.5+0.5*sin(q.y*137.0+fold*7.0),5.0);
    float stain=uKnob.z*(0.25+0.6*seam+0.3*uDetail*groove);
    if (wet<-1e-4) stain+=-wet*0.6*seam;
    // Read folded back at the edges, so the flesh folds in instead of black bites (viscera-1).
    vec3 c=mirrored(a)*mix(vec3(1.0),vec3(0.50,0.07,0.13),clamp(stain,0.0,0.94));
    if (wet>1e-4) {
        float crest=pow(max(fold,0.0),6.0)*(1.0-seam);
        c*=1.0+wet*1.0*crest*(0.6+0.4*swell);
    }
    return fadeIn(base,c,uAmount);
}

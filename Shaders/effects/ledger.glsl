// Ledger (Time): every pixel has an allowance of change a second, and banks what it does not spend,
// up to a cap. A pixel that has been still for a while can change at once (it has savings); a busy
// one runs out and can only creep towards the live picture. So quiet regions snap to new content and
// busy ones lag and smear, the reverse of ordinary smoothing. The kept picture holds the shown
// picture (keepStore's values, red to blue: the screen's curve, carried on past white) and the bank (alpha, a share of the cap). Each frame the
// pixel's income (rate x the frame's time) and its savings are what it may spend on the way to the
// live picture; what it does not spend goes into the bank. The leak: it always moves by at least
// its income, so with a steady picture it arrives, and the bank is capped. Shown with the live
// picture's fine detail (only the slow part comes from the keep); where a pixel is in debt and
// behind, it is tinted a little cold. Knob A rate (0.05 to 2 a second), knob B cap (0 to 4 s of
// income), knob C debt shade, knob D spend: fair, lavish (it may run into debt as deep as the cap,
// so a busy pixel keeps up for a while and then stalls while it pays back), miser (a quarter of its
// savings a frame and never more than half the way, so even savings arrive as a quick fade). Thauma's own (invented 25 Oct 2026): a token-bucket rate limiter per pixel.

vec4 keepStart(vec2 uv) { return vec4(keepStore(texture(uBlur0, uv).rgb), 1.0); }

vec4 keepStep(vec2 uv) {
    vec4 k = texture(uKeep, uv);
    vec3 want = keepStore(texture(uBlur0, uv).rgb);
    float w = dot(abs(want - k.rgb), vec3(1.0 / 3.0));
    float rate = mix(0.05, 2.0, uKnob.x);
    float capacity = max(4.0 * uKnob.y * rate, 1e-4);  // the cap, in units of change
    float income = rate * uKeepDt;
    float bank = clamp(k.a, -1.0, 1.0) * capacity;
    float spend, low = 0.0, share = 1.0;
    if (uChoice.w == 1) {
        spend = min(w, income + bank + capacity);  // lavish: may run into debt as deep as the cap
        low = -capacity;
    } else if (uChoice.w == 2) {
        spend = min(w, income + 0.25 * max(bank, 0.0));  // miser: a quarter of the savings a frame
        share = 0.5;                                     // and never more than half the way
    } else {
        spend = min(w, income + max(bank, 0.0));
    }
    float step_ = min(spend / max(w, 1e-4), share);
    vec3 shown = k.rgb + (want - k.rgb) * step_;
    float left = clamp(bank + income - step_ * w, low, capacity);
    return vec4(shown, left / capacity);
}

vec3 runEffect(vec2 uv) {
    vec3 base = texture(uPicture, uv).rgb;
    vec4 k = texture(uKeep, uv);
    vec3 half_ = texture(uBlur0, uv).rgb;
    // The kept picture read in linear light (keepLightAt), so a still picture comes back exactly
    // and no dark rim sits on the dark side of its edges (effects review repair 11).
    vec3 c = max((base - half_) * (2.0 * uDetail) + keepLightAt(uv, false), vec3(0.0));
    float behind = dot(abs(keepStore(half_) - k.rgb), vec3(1.0 / 3.0));
    c *= mix(vec3(1.0), vec3(0.7, 0.85, 1.3), uKnob.z * smoothstep(0.02, 0.2, behind) * (1.0 - clamp(k.a, 0.0, 1.0)));
    return fadeIn(base, keepHeld(c), uAmount);
}

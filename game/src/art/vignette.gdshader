shader_type canvas_item;
// The edge of the screen after the fall: a black vignette and a slow red pulse.
// Render only. It never covers the middle of the screen.
uniform float dark = 0.0;   // 0..1 how far the black closes in
uniform float red = 0.0;    // 0..1 strength of the red pulse

void fragment() {
	vec2 p = UV - 0.5;
	p.x *= 1.3;
	float d = length(p) * 1.5;
	float a_dark = smoothstep(0.42 - 0.26 * dark, 1.08 - 0.3 * dark, d) * dark;
	float a_red = (smoothstep(0.18, 0.95, d) * 0.6 + 0.05) * red;
	float a = clamp(a_dark + a_red * (1.0 - a_dark), 0.0, 0.97);
	vec3 col = mix(vec3(0.55, 0.03, 0.04), vec3(0.0), clamp(a_dark / max(a, 0.001), 0.0, 1.0));
	COLOR = vec4(col, a);
}

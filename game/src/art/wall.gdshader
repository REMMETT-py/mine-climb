shader_type canvas_item;
// The back wall: flat colour would read as cardboard, so the rock gets a
// world-anchored grain, soft bedding bands and the thin joints of basalt
// columns. Still darker and calmer than anything you can stand on.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
// The floating origin, put back (playground._place_camera): the grain stays
// on the world when the origin shifts.
uniform vec2 world_shift = vec2(0.0);
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy + world_shift;
}

void fragment() {
	float n = texture(grain, world / 1100.0).r;
	float fine = texture(grain, world / 260.0 + vec2(0.37, 0.11)).r;
	float band = smoothstep(0.42, 0.58, fract(world.y / 210.0 + n * 1.6));
	float joint = abs(fract(world.x / 96.0 + n * 0.9) - 0.5);
	float line = 1.0 - smoothstep(0.0, 0.035, joint);
	float crack = 1.0 - smoothstep(0.0, 0.02, abs(fine - 0.5));
	vec3 c = COLOR.rgb * (0.78 + 0.34 * n) * (0.93 + 0.07 * band);
	c *= 1.0 - 0.22 * line - 0.16 * crack;
	COLOR = vec4(c, COLOR.a);
}

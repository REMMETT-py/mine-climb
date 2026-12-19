shader_type canvas_item;
// All rock is drawn with this one material. Shading comes from a low-resolution
// mask of every solid on screen (red = solid, green = soft ash on top), so the
// lit surface, the dark underside and the grain run unbroken across every box:
// no seams, nothing cut off where two blocks meet. Collision is untouched.

uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 mask_texel = vec2(0.00208333, 0.0037037);
uniform float zoom = 1.0;
// The mask is held still on the world (playground._place_camera): where this
// screen point is in it, from its zoom against the screen's and its shift.
uniform float mask_ratio = 1.0;
uniform vec2 mask_shift = vec2(0.0);
uniform vec4 rock_top : source_color = vec4(0.63, 0.42, 0.40, 1.0);
uniform vec4 rock_deep : source_color = vec4(0.23, 0.13, 0.17, 1.0);
uniform vec4 ash_tint : source_color = vec4(0.54, 0.50, 0.55, 1.0);
uniform vec4 vein_color : source_color = vec4(1.0, 0.48, 0.18, 1.0);
uniform float vein_strength = 0.5;
// Performance mode (pause menu): one flat colour, no mask, no grain.
uniform float plain = 0.0;

// Where the rock is in the whole world, wrapped to a few thousand pixels
// round the camera (playground._place_camera): every pattern below repeats in
// 3000 px, so the wrap never shows, the floating origin's shifts no longer
// make the grain jump, and the numbers stay small enough for every graphics
// card to sample and hash them cleanly ten kilometres from the start.
uniform vec2 world_shift = vec2(0.0);
const float WRAP = 3000.0;
varying vec2 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy + world_shift;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	if (plain > 0.5) {
		COLOR = vec4(mix(rock_top.rgb, rock_deep.rgb, 0.6), COLOR.a);
	} else {
	vec2 uv = vec2(0.5) + (SCREEN_UV - vec2(0.5)) * mask_ratio + mask_shift;
	vec2 near_r = mask_texel * 6.0 * zoom;
	vec2 far_r = mask_texel * 22.0 * zoom;
	// The taps are turned and spread differently at every point of the rock
	// (anchored to the world, so the grain stays put as the camera moves):
	// the soft shading comes out as fine stone grain instead of bands.
	vec2 cell = mod(floor(world * 0.5), WRAP * 0.5);
	float turn = hash(cell) * 6.2831853;
	float cs = cos(turn);
	float sn = sin(turn);
	vec2 here = texture(mask, uv).rg;
	float near = here.r;
	float far = here.r;
	float ash = here.g;
	vec2 lean = vec2(0.0);
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 0.5235988;
		vec2 d = vec2(cos(a) * cs - sin(a) * sn, cos(a) * sn + sin(a) * cs);
		float spread = sqrt(hash(cell + vec2(float(i) * 7.3, 1.7)));
		vec2 n = texture(mask, uv + d * near_r * spread).rg;
		near += n.r;
		ash += n.g;
		float f = texture(mask, uv + d * far_r * spread).r;
		far += f;
		lean += d * (f - 0.5);
	}
	near /= 13.0;
	far /= 13.0;
	ash /= 13.0;
	// 0 at any open surface, 1 well inside the rock.
	float depth = smoothstep(0.5, 1.0, far);
	float skin = 1.0 - smoothstep(0.55, 0.9, near);
	// Which way the surface faces: +1 a floor (rock below), -1 an underside.
	float facing = clamp(lean.y * 0.9, -1.0, 1.0);
	float floor_light = max(facing, 0.0) * (1.0 - depth);
	float under = max(-facing, 0.0) * (1.0 - depth);

	// Grain in world space: soft blotches, bedding lines, and hairline fractures.
	float n1 = texture(grain, world / 1000.0).r;
	float n2 = texture(grain, world / 250.0 + vec2(n1 * 0.35, 0.0)).r;
	float n3 = texture(grain, world / 500.0 + vec2(0.37, 0.61)).r;
	float bedding = smoothstep(0.0, 0.05, abs(fract(world.y / 150.0 + n1 * 1.4) - 0.5));
	float fracture = smoothstep(0.0, 0.01, abs(n2 - 0.5));

	vec3 col = mix(rock_top.rgb, rock_deep.rgb, depth);
	col *= 0.86 + 0.28 * n3;
	col *= mix(0.88, 1.0, bedding);
	col *= mix(0.72, 1.0, fracture);
	col = mix(col, col * 1.22 + rock_top.rgb * 0.10, floor_light);
	col *= 1.0 - 0.45 * under;
	col = mix(col, ash_tint.rgb * (0.85 + 0.3 * n3), clamp(ash * 1.6, 0.0, 1.0) * (0.35 + 0.5 * skin));
	// A few fractures still glow, deep inside, where the heat is.
	float ember = (1.0 - fracture) * smoothstep(0.62, 0.8, n1) * vein_strength;
	col += vein_color.rgb * ember * (0.5 + 0.9 * depth);
	COLOR = vec4(col, COLOR.a);
	}
}

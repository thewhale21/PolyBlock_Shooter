shader_type spatial;
render_mode cull_disabled, shadows_disabled, depth_draw_never;
// Scorch marks and craters burnt into the ground.
// INSTANCE_CUSTOM: x strength, y a random number.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;

varying vec2 info;

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

void vertex() {
	info = INSTANCE_CUSTOM.xy;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = length(q);
	float a = atan(q.y, q.x);
	float rays = noise(vec2(a * 3.0 + info.y * 30.0, 1.0)) * 0.5 + noise(vec2(a * 9.0, info.y * 9.0)) * 0.2;
	float burn = 1.0 - smoothstep(0.15, 0.95, r + rays * 0.55 - 0.15 + (noise(q * 6.0 + info.y * 20.0) - 0.5) * 0.3);
	ALBEDO = mix(vec3(0.055, 0.045, 0.035), vec3(0.012, 0.011, 0.010), burn);
	ALPHA = burn * info.x * 0.85;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

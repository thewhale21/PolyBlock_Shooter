shader_type spatial;
render_mode cull_disabled, shadows_disabled;
// Plain ground beyond the playable area, seen from the air.

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float water_level = -1000.0;
uniform vec3 grass : source_color = vec3(0.36, 0.45, 0.22);
uniform vec3 dry : source_color = vec3(0.52, 0.50, 0.29);
uniform vec3 beach : source_color = vec3(0.70, 0.64, 0.48);

varying vec3 at;

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return texture(noise_map, (i + f + 0.5) / 256.0).r;
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = mix(grass, dry, smoothstep(0.30, 0.72, noise(at.xz * 0.021) * 0.6 + noise(at.xz * 0.057 + 9.0) * 0.4));
	c *= 0.80 + 0.40 * noise(at.xz * 0.31 + 3.0);
	// Woods and fields, and the blue of distance.
	float woods = smoothstep(0.50, 0.60, noise(at.xz * 0.011 + 5.0) * 0.6 + noise(at.xz * 0.033) * 0.3 + noise(at.xz * 0.21) * 0.1);
	c = mix(c, grass * vec3(0.38, 0.48, 0.42) * (0.75 + 0.5 * noise(at.xz * 0.45)), woods * 0.85);
	if (water_level > -900.0) {
		c = mix(beach * 0.7, c, smoothstep(0.5, 2.0, at.y - water_level));
	}
	ALBEDO = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.76) * 0.84;
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}

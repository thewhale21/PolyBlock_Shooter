shader_type spatial;
render_mode cull_disabled;
// Cloth flapping from a pole at UV.x = 0.

uniform vec3 colour : source_color = vec3(0.86, 0.86, 0.80);

varying float fold;

void vertex() {
	float t = TIME * 4.2;
	float loose = UV.x;
	float wave = sin(loose * 7.0 - t + UV.y * 1.2) * 0.16 + sin(loose * 13.0 - t * 1.7) * 0.05;
	VERTEX.z += wave * loose;
	VERTEX.y -= loose * loose * 0.18;
	fold = cos(loose * 7.0 - t + UV.y * 1.2);
	NORMAL = normalize(vec3(-fold * 0.7 * loose, 0.0, 1.0));
}

void fragment() {
	float band = step(0.36, UV.y) * step(UV.y, 0.64);
	vec3 c = mix(colour, colour * 0.45, band * 0.8);
	ALBEDO = c * (0.86 + 0.18 * fold);
	EMISSION = c * 0.10;
	ROUGHNESS = 0.9;
}

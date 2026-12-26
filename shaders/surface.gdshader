shader_type spatial;
// Buildings, vehicles, weapons and props. UV.x picks a material (MeshKit.Mat), and the pattern is worked out from the
// object's own position, so no textures are needed and nothing swims when a vehicle moves.

// Per object, set by VehicleView: x how far the left track has run, y the right one, z 1 when burnt out.
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
instance uniform vec3 state = vec3(0.0);

// 1 at night: some of the windows in buildings are lit.
uniform float night = 0.0;

varying vec3 at;
varying vec3 facing;
varying vec3 paint;

// Whole-number arithmetic: the usual fract() trick runs out of digits far from the middle of the map and draws stripes.
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + 0.5)));
	uint h = q.x * 1597334677u ^ q.y * 3812015801u;
	h = (h ^ (h >> 15u)) * 2246822519u;
	h = h ^ (h >> 13u);
	return float(h & 16777215u) / 16777215.0;
}

// Random values at whole numbers, blended between. They sit in a small texture (view/grain.gd), so this is one lookup.
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

float layers(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 11.0) * 0.30 + noise(p * 5.1 + 5.0) * 0.15;
}

// A groove of a given width at whole numbers. `soft` is the size of a screen pixel in the same units, so
// distant grooves fade out instead of flickering.
float groove(float x, float width, float soft) {
	float d = abs(fract(x + 0.5) - 0.5);
	return (1.0 - smoothstep(width, width + soft, d)) * clamp(width / soft * 2.0, 0.0, 1.0);
}

void vertex() {
	at = VERTEX;
	facing = NORMAL;
	paint = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	vec3 n = abs(normalize(facing));
	vec2 p = n.y > 0.65 ? at.xz : (n.x > n.z ? at.zy : at.xy);
	bool upright = n.y <= 0.65;
	int kind = int(UV.x + 0.5);
	vec3 c = paint;
	float rough = 0.9;
	float metal = 0.0;
	float shine = 0.35;
	float grain = layers(p * 1.7);
	float px = length(fwidth(at)) * 0.7 + 0.0002;

	if (kind == 1) {
		// Plaster: blotchy, with rain streaks.
		c *= 0.86 + 0.24 * grain;
		c *= 1.0 - 0.13 * smoothstep(0.45, 0.8, noise(vec2(p.x * 3.0, p.y * 0.25)));
		c *= 0.97 + 0.06 * noise(p * 22.0);
	} else if (kind == 2) {
		vec2 b = p / vec2(0.62, 0.21);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		float tint = hash(floor(b));
		c *= 0.80 + 0.36 * tint;
		c = mix(c, vec3(0.42, 0.39, 0.35), 0.75 * max(groove(b.x, 0.028, px / 0.62), groove(b.y, 0.07, px / 0.21)));
		c *= 0.88 + 0.2 * grain;
	} else if (kind == 3) {
		c *= 0.84 + 0.26 * grain;
		c *= 1.0 - 0.30 * max(groove(p.x / 2.0 + 0.5, 0.008, px / 2.0), groove(p.y / 1.5, 0.011, px / 1.5));
		c *= 1.0 - (upright ? 0.20 : 0.0) * smoothstep(0.5, 0.85, noise(vec2(p.x * 2.2, p.y * 0.18)));
	} else if (kind == 4) {
		// Corrugated sheet.
		float wave = sin(p.x * 34.0);
		float near = clamp(1.0 - px * 20.0, 0.0, 1.0);
		c *= 1.0 + 0.20 * wave * near;
		c = mix(c, vec3(0.26, 0.12, 0.06), 0.55 * smoothstep(0.60, 0.82, layers(p * 0.9 + 3.0)));
		rough = 0.62;
		metal = 0.25;
	} else if (kind == 5) {
		vec2 b = vec2(p.x * 0.45, p.y / 0.19);
		c *= 0.76 + 0.40 * hash(vec2(floor(b.y), 3.0));
		c *= 0.88 + 0.22 * noise(vec2(p.x * 1.6, p.y * 26.0));
		c *= 1.0 - 0.55 * groove(b.y, 0.05, px / 0.19);
	} else if (kind == 6 || kind == 13) {
		if (kind == 13) {
			// Disruptive camouflage over the base coat.
			float blot = layers(p * 0.9 + 20.0);
			c = mix(c, c * vec3(0.52, 0.54, 0.50), smoothstep(0.515, 0.530, blot));
			c = mix(c, c * 1.42 + 0.012, 1.0 - smoothstep(0.385, 0.400, blot));
		}
		c *= 0.92 + 0.12 * grain;
		// Dust gathers low down and on top.
		float dust = (1.0 - smoothstep(0.2, 1.3, at.y)) * 0.40 * grain + (upright ? 0.0 : 0.08);
		c = mix(c, vec3(0.30, 0.25, 0.18), dust * step(0.0, UV.y));
		rough = 0.58;
		metal = 0.15;
		shine = 0.45;
	} else if (kind == 7) {
		c *= 0.84 + 0.22 * grain;
		c *= 0.93 + 0.12 * noise(p * vec2(60.0, 60.0));
	} else if (kind == 8) {
		c *= 0.72 + 0.48 * layers(p * 2.4);
		c = mix(c, c * vec3(0.80, 0.98, 0.62), 0.45 * smoothstep(0.55, 0.75, noise(at.xz * 1.6)) * smoothstep(0.3, 0.9, normalize(facing).y));
	} else if (kind == 9) {
		if (night > 0.5 && UV.y > 0.5) {
			float lit = hash(vec2(floor(p.x / 1.5), floor(p.y / 3.0))) > 0.68 ? 1.0 : 0.0;
			EMISSION = vec3(1.0, 0.66, 0.30) * lit * (0.5 + 0.4 * noise(p * 3.0));
		}
		rough = 0.08;
		shine = 0.9;
		c *= 0.8 + 0.3 * noise(p * 0.7);
	} else if (kind == 10) {
		rough = 0.95;
		c *= 0.86 + 0.2 * grain;
		if (UV.y > 0.5) {
			// Track links, driven by how far each side has run.
			float run = UV.y > 1.5 ? state.y : state.x;
			c = mix(c * 1.5 + 0.015, c * 0.35, groove((at.z * (at.y > 0.5 ? 1.0 : -1.0) + run) / 0.17, 0.20, px / 0.17));
			rough = 0.7;
			metal = 0.35;
		}
	} else if (kind == 11) {
		c *= 0.72 + 0.5 * noise(vec2(p.x * 14.0, p.y * 2.2));
	} else if (kind == 12) {
		vec2 b = vec2(p.x / 0.34, (n.y > 0.65 ? (n.x > n.z ? at.x : at.z) : at.y) / 0.30);
		if (n.x > n.z) {
			b.x = at.z / 0.34;
		} else {
			b.x = at.x / 0.34;
		}
		b.x += 0.5 * mod(floor(b.y), 2.0);
		c *= 0.76 + 0.40 * hash(floor(b));
		c *= 1.0 - 0.45 * max(groove(b.y, 0.06, px / 0.30), groove(b.x, 0.035, px / 0.34));
		rough = 0.8;
	} else {
		c *= 0.95 + 0.08 * grain;
		rough = 0.75;
	}
	if (kind >= 1 && kind <= 5 && upright && UV.y != 0.0) {
		c *= mix(0.60, 1.0, smoothstep(-0.1, 1.1, at.y - UV.y + (grain - 0.5) * 0.5));
	}
	if (state.z > 0.5) {
		c = mix(vec3(0.018, 0.016, 0.015), vec3(0.11, 0.055, 0.03), smoothstep(0.5, 0.8, grain));
		rough = 1.0;
		metal = 0.0;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = shine;
}

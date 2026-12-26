shader_type spatial;
// Animates a whole soldier on the GPU. The mesh stores a bone number in UV.x and a palette slot in UV.y, and every
// vertex is relative to its bone. All motion comes from eight numbers per soldier, so hundreds cost the CPU very little.
//
// INSTANCE_CUSTOM: x walk cycle (turns), y speed forward (m/s), z speed to the right (m/s), w stance: 0 stand, 1 kneel, 2 sit, plus 4 x a number that is that soldier's own
// COLOR:           r aim pitch (radians), g weapon: 0 carried, 1 aimed, up to 2 with recoil, b action: 0-1 reload, 1-2 throw, a knocked down, or below zero lying on the belly to shoot

uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 palette[11] : source_color;
uniform float camo = 1.0;

varying vec3 body_pos;
varying vec3 tone;
varying float slot;

const vec3 HIP = vec3(0.095, -0.02, 0.0);
const vec3 SHOULDER = vec3(0.200, 0.415, 0.005);
const float THIGH = 0.43;
const float SHIN = 0.42;
const float UPPER = 0.29;
const float FORE = 0.29;

mat3 rot_x(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
}

mat3 rot_y(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat3(vec3(c, 0.0, -s), vec3(0.0, 1.0, 0.0), vec3(s, 0.0, c));
}

mat3 rot_z(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat3(vec3(c, s, 0.0), vec3(-s, c, 0.0), vec3(0.0, 0.0, 1.0));
}

mat3 blend(mat3 a, mat3 b, float t) {
	return mat3(mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t));
}

// Axes for a limb hanging from `from` towards `to`, with its front turned towards `front`.
mat3 limb(vec3 from, vec3 to, vec3 front) {
	vec3 y = normalize(from - to);
	vec3 x = normalize(cross(y, -front) + vec3(0.00001, 0.0, 0.0));
	return mat3(x, y, cross(x, y));
}

// Middle joint of a two-part limb. `end` is pulled in if it is out of reach; the joint bends towards `pole`.
vec3 bend(vec3 root, inout vec3 end, float a, float b, vec3 pole) {
	vec3 d = end - root;
	float len = clamp(length(d), 0.12, (a + b) * 0.995);
	d = normalize(d);
	end = root + d * len;
	float along = (a * a - b * b + len * len) / (2.0 * len);
	float out_by = sqrt(max(a * a - along * along, 0.0));
	vec3 side = normalize(pole - d * dot(pole, d) + vec3(0.0, 0.0, -0.00001));
	return root + d * along + side * out_by;
}

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// Random blotches from a small texture (view/grain.gd), slanted so that all three directions matter.
float noise(vec3 p) {
	vec2 q = p.xy + p.z * vec2(0.83, 0.57);
	vec2 i = floor(q);
	vec2 f = q - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_map, (i + f + 0.5) / 256.0, 0.0).r;
}

void vertex() {
	int bone = int(UV.x + 0.5);
	slot = UV.y;
	int index = int(UV.y + 0.5);
	tone = palette[index];

	float who = floor(INSTANCE_CUSTOM.w * 0.25 + 0.01);
	float stance = INSTANCE_CUSTOM.w - who * 4.0;
	float cycle = INSTANCE_CUSTOM.x;
	vec2 going = vec2(INSTANCE_CUSTOM.z, -INSTANCE_CUSTOM.y);
	float pace = length(going);
	float kneel = clamp(stance, 0.0, 1.0);
	float sit = clamp(stance - 1.0, 0.0, 1.0);
	float pitch = COLOR.r;
	float aim = clamp(COLOR.g, 0.0, 1.0);
	float recoil = max(COLOR.g - 1.0, 0.0);
	float reload = COLOR.b <= 1.0 ? COLOR.b : 0.0;
	float throwing = COLOR.b > 1.0 ? COLOR.b - 1.0 : 0.0;
	float down = max(COLOR.a, 0.0);
	float prone = smoothstep(0.0, 1.0, clamp(-COLOR.a, 0.0, 1.0));
	float own = hash(who + 3.0);
	float clock = TIME + own * 20.0;

	float walk = smoothstep(0.25, 1.4, pace);
	float run = smoothstep(2.6, 5.2, pace);
	vec2 dir = pace > 0.05 ? going / pace : vec2(0.0, -1.0);
	// Crawling keeps the legs of the walk out of it.
	float crawl = walk * prone;
	walk *= 1.0 - prone;
	run *= 1.0 - prone;
	kneel *= (1.0 - walk * 0.45) * (1.0 - prone);
	sit *= 1.0 - prone;

	// Pelvis: bobs twice a step cycle, sways over the standing foot, drops when kneeling or sitting.
	float beat = cycle * 6.28318;
	float bob = walk * (0.022 + 0.030 * run) * cos(beat * 2.0 + 0.6);
	float breath = sin(clock * 1.7) * (1.0 - walk);
	vec3 pelvis = vec3(walk * 0.022 * sin(beat), 0.94 - 0.035 * walk - 0.03 * run + bob + breath * 0.003, 0.0);
	pelvis.x += (1.0 - walk) * 0.014 * sin(clock * 0.6);
	pelvis.y = mix(pelvis.y, 0.50 + breath * 0.004, kneel);
	pelvis = mix(pelvis, vec3(0.0, 0.50, 0.06), sit);
	pelvis = mix(pelvis, vec3(crawl * 0.03 * sin(beat), 0.13, 0.32), prone);
	float hip_turn = walk * 0.16 * sin(beat) * -dir.y;
	mat3 pelvis_rot = rot_x(-1.50 * prone) * rot_y(hip_turn) * rot_z(walk * 0.05 * sin(beat) + crawl * 0.12 * sin(beat));

	// Spine: leans into the run, twists against the hips, takes a share of the aim.
	float lean = (0.05 + 0.17 * run) * walk * -dir.y + kneel * 0.13 + (1.0 - aim) * 0.05;
	float pitch_share = pitch * mix(0.25, 0.55, aim);
	float recoil_push = recoil * 0.045;
	mat3 chest_rot = rot_y(-hip_turn * 1.2 + mix(0.0, -0.32, aim * (1.0 - sit))) * rot_x(-lean + pitch_share + recoil_push) * rot_z(-walk * dir.x * 0.09 + reload * 0.05);
	chest_rot = blend(chest_rot, rot_x(pitch_share - 0.05), sit * 0.7);
	// Up on the elbows, chest just clear of the ground.
	chest_rot = rot_x(-1.24 * prone) * chest_rot;
	vec3 chest = pelvis + pelvis_rot * vec3(0.0, 0.075, 0.0);

	// Throw: the right arm winds back and comes over while the body unwinds.
	float wind = smoothstep(0.0, 0.42, throwing) * (1.0 - smoothstep(0.42, 0.62, throwing));
	float release = smoothstep(0.42, 0.62, throwing) * (1.0 - smoothstep(0.72, 1.0, throwing));
	float throw_on = smoothstep(0.0, 0.12, throwing) * (1.0 - smoothstep(0.85, 1.0, throwing));
	chest_rot = chest_rot * rot_y(-0.65 * wind + 0.50 * release) * rot_x(0.16 * wind - 0.22 * release);

	// Head keeps looking where the weapon points; when idle it glances around.
	vec3 neck = chest + chest_rot * vec3(0.0, 0.50, 0.0);
	float glance = (1.0 - aim) * (1.0 - run) * 0.55 * sin(clock * 0.43) * smoothstep(0.1, 0.8, abs(sin(clock * 0.21 + 1.0)));
	mat3 head_rot = rot_y(glance) * rot_x(pitch * 0.85 - 0.03 - reload * (1.0 - reload) * 1.1) * rot_z(-0.13 * aim * (1.0 - sit));

	// Weapon, in chest space. Aimed: stock in the shoulder. Carried: across the body, muzzle low and left.
	mat3 to_chest = transpose(chest_rot);
	mat3 aimed_rot = to_chest * rot_x(pitch + recoil * 0.05);
	vec3 aimed_at = vec3(0.105, 0.395, 0.03) + aimed_rot * vec3(0.0, 0.015, -0.285 + recoil * 0.055);
	float swing = walk * sin(beat);
	mat3 carried_rot = rot_y(0.95 + 0.10 * swing) * rot_x(-0.42 + 0.06 * run) * rot_z(-0.35);
	vec3 carried_at = vec3(0.135 + 0.02 * swing, 0.185 + 0.02 * walk * cos(beat * 2.0), -0.215);
	float up = smoothstep(0.0, 1.0, aim) * (1.0 - sit * 0.0);
	mat3 gun_rot = blend(carried_rot, aimed_rot, up);
	vec3 gun_at = mix(carried_at, aimed_at, up);
	// Reload: tip the weapon up and inboard, then settle back.
	float busy = smoothstep(0.0, 0.12, reload) * (1.0 - smoothstep(0.86, 1.0, reload));
	gun_rot = gun_rot * rot_z(0.50 * busy) * rot_x(0.30 * busy);
	gun_at += vec3(-0.015, -0.085, 0.045) * busy;
	gun_at += vec3(-0.07, -0.16, 0.05) * throw_on;
	// Rebuild clean axes after blending.
	gun_rot[2] = normalize(gun_rot[2]);
	gun_rot[0] = normalize(cross(gun_rot[1], gun_rot[2]));
	gun_rot[1] = cross(gun_rot[2], gun_rot[0]);

	vec3 grip = gun_at + gun_rot * vec3(0.0, -0.055, 0.035);
	vec3 rest = gun_at + gun_rot * vec3(-0.012, -0.035, -0.255);
	// Left hand during a reload: magazine out, down to the pouch, back in, then the bolt.
	vec3 well = gun_at + gun_rot * vec3(0.0, -0.17, -0.075);
	vec3 pouch = vec3(-0.10, 0.06, -0.20);
	vec3 bolt = gun_at + gun_rot * vec3(-0.03, 0.02, 0.02);
	vec3 left = mix(rest, well, smoothstep(0.04, 0.16, reload));
	left = mix(left, pouch, smoothstep(0.20, 0.38, reload));
	left = mix(left, well, smoothstep(0.46, 0.62, reload));
	left = mix(left, bolt, smoothstep(0.70, 0.80, reload));
	left = mix(left, rest, smoothstep(0.88, 1.0, reload));
	vec3 cocked = vec3(0.34, 0.60, 0.26);
	vec3 thrown = vec3(0.12, 0.50, -0.52);
	vec3 right = mix(grip, mix(cocked, thrown, smoothstep(0.42, 0.60, throwing)), throw_on);

	mat3 r;
	vec3 at;
	if (bone == 0) {
		r = pelvis_rot;
		at = pelvis;
	} else if (bone == 1) {
		r = chest_rot;
		at = chest;
	} else if (bone == 2) {
		r = head_rot;
		at = neck;
	} else if (bone == 13) {
		r = chest_rot * gun_rot;
		at = chest + chest_rot * gun_at;
	} else if (bone < 7) {
		bool on_right = bone < 5;
		vec3 root = SHOULDER * vec3(on_right ? 1.0 : -1.0, 1.0, 1.0);
		vec3 hand = on_right ? right : left;
		vec3 pole = on_right ? vec3(0.75, -0.9, 0.35) : vec3(-0.55, -1.0, 0.05);
		pole = mix(pole, vec3(on_right ? 0.8 : -0.6, -0.1, -1.0), prone);
		vec3 elbow = bend(root, hand, UPPER, FORE, pole);
		if (bone == 3 || bone == 5) {
			r = chest_rot * limb(root, elbow, vec3(0.0, 0.0, -1.0));
			at = chest + chest_rot * root;
		} else {
			r = chest_rot * limb(elbow, hand, vec3(0.0, 0.3, -1.0));
			at = chest + chest_rot * elbow;
		}
	} else {
		bool on_right = bone < 10;
		float side = on_right ? 1.0 : -1.0;
		vec3 root = pelvis + pelvis_rot * (HIP * vec3(side, 1.0, 1.0));
		// Each foot is planted for part of the cycle, moving back exactly as fast as the body moves forward, then swings through.
		float part = fract(cycle + (on_right ? 0.0 : 0.5));
		float planted = mix(0.60, 0.38, run);
		float length_of_step = mix(mix(0.70, 1.25, smoothstep(0.5, 2.5, pace)), 2.70, run) * planted;
		float reach;
		float lift = 0.0;
		float roll = 0.0;
		if (part < planted) {
			float k = part / planted;
			reach = 0.5 - k;
			roll = 0.30 * (1.0 - smoothstep(0.0, 0.18, k)) - 0.75 * smoothstep(0.68, 1.0, k);
			lift = 0.09 * smoothstep(0.72, 1.0, k);
		} else {
			float k = (part - planted) / (1.0 - planted);
			reach = -0.5 + smoothstep(0.0, 1.0, k);
			lift = sin(k * 3.14159) * mix(0.09, 0.27, run) + 0.09 * (1.0 - smoothstep(0.0, 0.35, k));
			roll = mix(-0.75 - 0.35 * run, 0.30, smoothstep(0.1, 0.9, k));
		}
		vec3 stand = vec3(side * mix(0.115, 0.135, aim), 0.09, side * mix(0.02, 0.10, aim) + 0.01);
		vec3 stepping = vec3(side * mix(0.095, 0.06, run) + dir.x * reach * length_of_step, 0.09 + lift, dir.y * reach * length_of_step);
		vec3 ankle = mix(stand, stepping, walk);
		roll *= walk * (dir.y < 0.0 ? 1.0 : -0.6);
		// Kneeling: left foot flat in front, right knee on the ground with the toes tucked under.
		vec3 kneeling = on_right ? vec3(0.13, 0.13, 0.40) : vec3(-0.15, 0.09, -0.27);
		ankle = mix(ankle, kneeling, kneel * (1.0 - walk));
		roll = mix(roll, on_right ? -1.15 : 0.0, kneel * (1.0 - walk));
		ankle = mix(ankle, vec3(side * 0.14, 0.09, -0.40), sit);
		roll *= 1.0 - sit;
		vec3 flat_out = vec3(side * 0.20, 0.07, 0.32 + 0.80 - crawl * 0.16 * (0.5 + 0.5 * sin(beat + (on_right ? 0.0 : 3.14))));
		ankle = mix(ankle, flat_out, prone);
		roll = mix(roll, -1.35, prone);
		vec3 knee_way = normalize(mix(vec3(0.0), vec3(side * 1.2, 0.1, 0.2), prone) + (1.0 - prone) * vec3(side * mix(0.12, 0.35, kneel), on_right ? -0.7 * kneel * (1.0 - walk) : 0.0, -1.0));
		vec3 knee = bend(root, ankle, THIGH, SHIN, knee_way);
		if (bone == 7 || bone == 10) {
			r = limb(root, knee, vec3(0.0, 0.2, -1.0));
			at = root;
		} else if (bone == 8 || bone == 11) {
			r = limb(knee, ankle, vec3(0.0, 0.2, -1.0));
			at = knee;
		} else {
			r = rot_y(side * -0.14) * rot_x(roll);
			at = ankle;
		}
	}

	vec3 p = at + r * VERTEX;
	vec3 n = r * NORMAL;
	// Knocked down: the whole figure tips back and settles on the ground, limbs a little loose.
	if (down > 0.001) {
		mat3 fall = rot_x(1.42 * down) * rot_z(0.25 * down * (own - 0.5));
		p = fall * p + vec3(0.0, 0.17 * down, -0.55 * down);
		n = fall * n;
	}
	body_pos = VERTEX + vec3(float(bone) * 1.7, own * 9.0, 0.0);
	if (index == 4) {
		// Everyone has their own complexion.
		tone *= mix(0.42, 1.12, hash(own * 91.0 + 1.0));
	}
	VERTEX = p;
	NORMAL = n;
}

void fragment() {
	vec3 c = tone;
	float cloth = 1.0;
	if (slot < 3.5) {
		// Two-tone disruptive pattern, plus fine weave.
		float blotch = noise(body_pos * vec3(9.0, 7.0, 9.0));
		float speck = noise(body_pos * 24.0);
		c *= mix(1.0, 0.72, camo * step(0.56, blotch * 0.75 + speck * 0.25));
		c *= mix(1.0, 1.22, camo * step(0.70, noise(body_pos * vec3(11.0, 8.0, 11.0) + 7.0)));
		c *= 0.93 + 0.14 * speck;
	}
	bool lens = slot > 9.5;
	bool steel = slot > 6.5 && slot < 7.5;
	ALBEDO = c;
	ROUGHNESS = lens ? 0.12 : (steel ? 0.38 : (slot > 3.5 && slot < 4.5 ? 0.62 : 0.88));
	METALLIC = steel ? 0.55 : 0.0;
	SPECULAR = lens ? 0.8 : 0.35;
}

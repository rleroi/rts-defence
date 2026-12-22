shader_type spatial;
render_mode cull_back;
// Placeholder material for every model made by tools/make_placeholder_models.py.
// One shader for all of them, so a crowd of a kind is still one draw call.
//
//   COLOR            paint with baked shade; times the instance colour (status tint).
//                    Instance alpha below 1 is a white flash: just been hit.
//   UV               (limb, material), numbers from LIMBS and MATERIALS in tools/models/kit.py
//   UV2              where the limb turns, in Blender's axes
//   INSTANCE_CUSTOM  living things only: (stride in radians, how much it walks 0..1,
//                    strike in radians, how much it strikes 0..1)
//
// Textures are laid from three sides in the model's own space: no texture coordinates needed.

uniform sampler2D masonry_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wood_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D iron_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cloth_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leather_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaves_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D thatch_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_textures = false;
// Game time: stands still while the game is paused and runs along at 4x.
uniform float clock = 0.0;

const float SMOKE_SECONDS = 3.0;

varying vec3 model_pos;
varying vec3 model_normal;
varying flat float material_id;
// Height above the foot of a flame.
varying float heat;

vec2 turn(vec2 at, vec2 pivot, float angle) {
	vec2 d = at - pivot;
	float s = sin(angle);
	float c = cos(angle);
	return pivot + vec2(d.x * c - d.y * s, d.x * s + d.y * c);
}

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
	material_id = floor(UV.y + 0.5);
	heat = -1.0;
	int limb = int(floor(UV.x + 0.5));
	float stride = INSTANCE_CUSTOM.x;
	float walk = INSTANCE_CUSTOM.y;
	float strike = INSTANCE_CUSTOM.z;
	float hit = INSTANCE_CUSTOM.w;
	vec3 place = MODEL_MATRIX[3].xyz;
	float own = fract(dot(place.xz, vec2(0.137, 0.071))) * 6.283;
	// Raised slowly, brought down fast.
	float blow = hit * (sin(strike) + 0.35 * sin(strike * 2.0));

	// Turning about the left-right axis: arms, legs, head, cape, wheels.
	float swing = 0.0;
	bool swings = true;
	if (limb == 1) swing = sin(stride) * 0.78 * walk;
	else if (limb == 2) swing = -sin(stride) * 0.78 * walk;
	else if (limb == 3) swing = -sin(stride) * 0.6 * walk + blow * 0.35;
	else if (limb == 4) swing = sin(stride) * 0.4 * walk + blow * 1.15 + hit * 0.55;
	else if (limb == 5) swing = sin(stride * 2.0) * 0.06 * walk + blow * 0.12;
	else if (limb == 6) swing = -(0.30 + 0.10 * sin(stride * 2.0)) * walk - 0.05 * sin(clock * 2.0 + own);
	else if (limb == 11) swing = -stride;
	else swings = false;
	if (swings) {
		vec2 pivot = vec2(UV2.y, -UV2.x);
		VERTEX.yz = turn(VERTEX.yz, pivot, swing);
		NORMAL.yz = turn(NORMAL.yz, vec2(0.0), swing);
	}
	if (limb == 7 || limb == 8) {
		// Wings: down fast, up slow, the tips lagging behind.
		float side = limb == 7 ? -1.0 : 1.0;
		float out_there = abs(VERTEX.x - UV2.x);
		float beat = clock * 11.0 + own - out_there * 1.3;
		float angle = side * (sin(beat) * 0.7 + 0.12);
		VERTEX.xy = turn(VERTEX.xy, UV2, angle);
		NORMAL.xy = turn(NORMAL.xy, vec2(0.0), angle);
	} else if (limb == 9 || limb == 10) {
		// Insect legs in two sets of three: one set sweeps back while the other is lifted forward.
		float beat = stride + (limb == 9 ? 0.0 : 3.1416);
		vec2 pivot = vec2(UV2.x, -UV2.y);
		float side = sign(UV2.x);
		VERTEX.xz = turn(VERTEX.xz, pivot, side * sin(beat) * 0.42 * walk);
		VERTEX.y += max(cos(beat), 0.0) * length(VERTEX.xz - pivot) * 0.45 * walk;
	} else if (limb == 12) {
		// The ram's trunk is drawn back and driven home.
		VERTEX.z -= (blow * 0.24) + 0.03 * sin(stride) * walk;
	} else if (limb == 13) {
		float angle = sin(clock * 5.0 + own) * 0.25;
		VERTEX.xz = turn(VERTEX.xz, vec2(UV2.x, -UV2.y), angle);
	} else if (limb == 14) {
		vec3 middle = vec3(0.0, UV2.y, -UV2.x);
		VERTEX = middle + (VERTEX - middle) * (1.0 + 0.045 * sin(clock * 3.0 + own));
	} else if (limb == 15) {
		// Flags: the wave runs out from the pole and grows on the way.
		float along = VERTEX.x - UV2.x;
		VERTEX.z += sin(along * 13.0 - clock * 6.5 + own) * along * 0.22;
		VERTEX.y += sin(along * 8.0 - clock * 5.0 + own) * along * 0.07;
		NORMAL = normalize(NORMAL + vec3(cos(along * 13.0 - clock * 6.5 + own) * 0.7 * sign(NORMAL.z), 0.0, 0.0));
	} else if (limb == 16) {
		// Plants lean with the wind, the higher the further.
		float gust = sin(clock * 1.3 + place.x * 0.35 + place.z * 0.22) + 0.4 * sin(clock * 3.1 + own + VERTEX.x * 3.0);
		VERTEX.xz += vec2(0.020, 0.012) * gust * VERTEX.y * VERTEX.y;
	} else if (limb == 17) {
		// Smoke: each puff rises, swells and thins out, one after the other.
		float number = floor((UV.y - 100.0) / 10.0);
		float from_height = UV.y - 100.0 - number * 10.0;
		float life = fract(clock / SMOKE_SECONDS + number / 3.0 + own);
		vec3 start = vec3(UV2.x, from_height, -UV2.y);
		VERTEX = start + (VERTEX - start) * (0.35 + 0.9 * life) * smoothstep(1.0, 0.55, life);
		VERTEX += vec3(0.35 * life * life, 0.9 * life, 0.05 * sin(life * 9.0 + own));
		material_id = 100.0;
	} else if (limb == 18) {
		// Fire: the tips lick about. The height of its foot travels in the material number.
		float foot = UV.y - 200.0;
		float tip = max(VERTEX.y - foot, 0.0);
		material_id = 9.0;
		heat = tip;
		float rough = sin(clock * 11.0 + own + VERTEX.x * 9.0) + 0.6 * sin(clock * 17.0 + VERTEX.z * 11.0);
		VERTEX.y += tip * 0.16 * rough;
		VERTEX.x += 0.035 * sin(clock * 9.0 + tip * 9.0 + own) * min(tip * 4.0, 1.0);
		VERTEX.z += 0.035 * cos(clock * 8.0 + tip * 8.0) * min(tip * 4.0, 1.0);
	}
	// The body rides on its legs and rolls a little from foot to foot.
	if (limb == 0 || (limb >= 3 && limb <= 6)) {
		VERTEX.y += abs(cos(stride)) * 0.045 * walk;
		float roll = sin(stride) * 0.07 * walk;
		VERTEX.xy = turn(VERTEX.xy, vec2(0.0), roll);
		NORMAL.xy = turn(NORMAL.xy, vec2(0.0), roll);
		// Leaning into the blow.
		VERTEX.z -= blow * -0.10 * VERTEX.y;
	}
}

// Images stand upright on the sides: v runs down.
float laid_at(sampler2D tex, vec3 at, vec3 weight, float size) {
	const vec3 LUM = vec3(0.3, 0.55, 0.15);
	return dot(texture(tex, vec2(at.z, -at.y) / size).rgb, LUM) * weight.x
			+ dot(texture(tex, at.xz / size).rgb, LUM) * weight.y
			+ dot(texture(tex, vec2(at.x, -at.y) / size).rgb, LUM) * weight.z;
}

float laid(sampler2D tex, vec3 weight, float size) {
	return laid_at(tex, model_pos, weight, size);
}

// Tiles and thatch: the rows run level and hang down the slope.
float hung(sampler2D tex, vec3 facing, float size) {
	vec2 level_way = normalize(vec2(-facing.z, facing.x) + vec2(0.0001));
	vec2 at = vec2(dot(model_pos.xz, level_way), -model_pos.y / max(sqrt(max(1.0 - facing.y * facing.y, 0.0)), 0.3));
	return dot(texture(tex, at / size).rgb, vec3(0.3, 0.55, 0.15));
}

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.99, 78.23, 37.72))) * 43758.5);
}

float grain(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	int kind = int(material_id + 0.5);
	vec3 facing = normalize(model_normal);
	vec3 weight = pow(abs(facing), vec3(4.0));
	weight /= weight.x + weight.y + weight.z;
	float shade = 1.0;
	float rough = 0.85;
	float metal = 0.0;
	float shine = 0.35;
	float rim = 0.0;
	float bump = 0.0;
	vec3 glow = vec3(0.0);
	if (kind == 1) {
		if (has_textures) shade = mix(1.0, laid(masonry_texture, weight, 2.2) / 0.31, 0.8);
		bump = 0.02;
	} else if (kind == 2) {
		if (has_textures) shade = mix(1.0, laid(wood_texture, weight, 1.1) / 0.115, 0.7);
		bump = 0.012;
		rough = 0.78;
	} else if (kind == 13 || kind == 17 || kind == 18) {
		// The grooves run along the trunk: up, or along X or Y (Z here) when it lies down.
		if (has_textures) {
			vec3 at = kind == 13 ? model_pos : (kind == 17 ? model_pos.yxz : model_pos.xzy);
			vec3 side = kind == 13 ? weight : (kind == 17 ? weight.yxz : weight.xzy);
			shade = mix(1.0, laid_at(bark_texture, at, side, 0.55) / 0.086, 0.7);
		}
		bump = 0.015;
		rough = 0.9;
	} else if (kind == 3) {
		if (has_textures) shade = mix(1.0, laid(iron_texture, weight, 0.9) / 0.045, 0.6);
		rough = 0.45;
		metal = 0.55;
		shine = 0.5;
		bump = 0.008;
	} else if (kind == 4) {
		shade = 0.88 + 0.24 * grain(model_pos * vec3(60.0, 18.0, 60.0));
		rough = 0.28;
		metal = 0.6;
		shine = 0.6;
	} else if (kind == 5) {
		if (has_textures) shade = mix(1.0, hung(roof_texture, facing, 1.1) / 0.17, 0.75);
		bump = 0.02;
		rough = 0.7;
	} else if (kind == 6) {
		if (has_textures) shade = mix(1.0, laid(cloth_texture, weight, 0.42) / 0.251, 0.6);
		rough = 0.95;
		shine = 0.1;
		rim = 0.25;
	} else if (kind == 7) {
		shade = 0.88 + 0.24 * grain(model_pos * 24.0);
		rough = 0.6;
		rim = 0.45;
	} else if (kind == 8) {
		if (has_textures) shade = mix(1.0, laid(leaves_texture, weight, 0.8) / 0.031, 0.6);
		bump = 0.02;
		rough = 0.8;
		shine = 0.2;
		rim = 0.35;
	} else if (kind == 9) {
		shade = 0.92 + 0.16 * sin(clock * 9.0 + model_pos.y * 20.0);
		vec3 light = COLOR.rgb;
		if (heat >= 0.0) light *= mix(vec3(1.0, 2.2, 3.0), vec3(1.0, 0.55, 0.3), smoothstep(0.0, 0.3, heat));
		glow = light * 1.5 * shade;
	} else if (kind == 10) {
		// Straw roofs hang in rows; hats, ropes and sheaves just look like straw.
		if (has_textures) shade = mix(1.0, hung(thatch_texture, facing, 0.75) / 0.285, 0.75);
		rough = 0.95;
		shine = 0.1;
		bump = 0.006;
	} else if (kind == 11) {
		if (has_textures) shade = mix(1.0, laid(leather_texture, weight, 0.6) / 0.101, 0.7);
		rough = 0.65;
		rim = 0.2;
	} else if (kind == 12) {
		rough = 0.3;
		metal = 0.55;
		shine = 0.7;
	} else if (kind == 14) {
		if (has_textures) shade = mix(1.0, laid(plaster_texture, weight, 0.9) / 0.637, 0.9);
		rough = 0.95;
		shine = 0.1;
	} else if (kind == 15) {
		rough = 0.08;
		shine = 0.8;
	} else if (kind == 16) {
		if (has_textures) shade = mix(1.0, laid(rock_texture, weight, 2.4) / 0.2, 0.3);
		bump = 0.02;
	} else if (kind == 100) {
		// No discard here: one in this shader makes every model on the board cost three times as much.
		glow = vec3(0.10);
	}
	shade = clamp(shade, 0.3, 1.9);
	if (bump > 0.0) {
		// The texture's light and dark as relief.
		vec3 across = dFdx(VERTEX);
		vec3 down = dFdy(VERTEX);
		vec3 r1 = cross(down, NORMAL);
		vec3 r2 = cross(NORMAL, across);
		float det = dot(across, r1);
		vec3 slope = sign(det) * (dFdx(shade) * r1 + dFdy(shade) * r2) * bump;
		NORMAL = normalize(max(abs(det), 0.000001) * NORMAL - clamp(slope, vec3(-abs(det) * 0.8), vec3(abs(det) * 0.8)));
	}
	vec3 color = COLOR.rgb * shade;
	if (kind == 7 || kind == 6) {
		// Living colours: a little earth in them, darker toward the feet.
		color = mix(vec3(dot(color, vec3(0.3, 0.59, 0.11))) * vec3(1.06, 1.0, 0.9), color, 0.86) * 1.25;
		// White cloth in the sun must not start to glow.
		color = min(color, vec3(0.72));
	}
	float flash = clamp(1.0 - COLOR.a, 0.0, 1.0);
	ALBEDO = mix(color, vec3(1.0), flash * 0.3);
	EMISSION = glow + vec3(0.8, 0.7, 0.6) * flash * 0.18;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = shine;
	RIM = rim;
	RIM_TINT = 0.6;
}

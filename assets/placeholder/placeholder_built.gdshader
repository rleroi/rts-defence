shader_type spatial;
// Placeholder material for everything built: the model's vertex colours, with
// stonework drawn into the parts painted in stone colours (warm, pale, hardly
// any hue), and roof tiles into sloping parts painted red. The textures are laid from three sides in the model's own space, so
// the models need no texture coordinates and stay one surface each.

uniform sampler2D masonry_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// World units one copy of the texture covers, and how strongly it shows.
uniform float masonry_size = 2.2;
uniform float masonry_strength = 0.9;
// Average brightness of the texture: what counts as "no change".
uniform float masonry_level = 0.31;

// Roof tiles: rows run level, the tiles hang down the slope.
uniform sampler2D roof_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_roof = false;
uniform float roof_size = 1.3;
uniform float roof_strength = 0.9;
uniform float roof_level = 0.17;

// Planks, on parts painted in wood browns.
uniform sampler2D wood_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_wood = false;
uniform float wood_size = 1.3;
uniform float wood_strength = 0.85;
uniform float wood_level = 0.115;

// Riveted plate, on parts painted dark and nearly grey. Bright steel stays smooth but shines.
uniform sampler2D iron_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_iron = false;
uniform float iron_size = 0.9;
uniform float iron_strength = 0.85;
uniform float iron_level = 0.045;

varying vec3 model_pos;
varying vec3 model_normal;

void vertex() {
	model_pos = VERTEX;
	model_normal = NORMAL;
}

float brightness(vec2 at) {
	return dot(texture(masonry_texture, at / masonry_size).rgb, vec3(0.3, 0.55, 0.15));
}

void fragment() {
	vec3 color = COLOR.rgb;
	// Stone colours: judged as the eye sees them, not in linear light.
	vec3 seen = pow(color, vec3(1.0 / 2.2));
	float high = max(seen.r, max(seen.g, seen.b));
	float low = min(seen.r, min(seen.g, seen.b));
	float hue_strength = (high - low) / max(high, 0.001);
	float stone = (1.0 - smoothstep(0.2, 0.26, hue_strength)) * smoothstep(0.36, 0.44, high) * step(seen.b, seen.r + 0.01);
	if (stone > 0.0) {
		vec3 weight = pow(abs(normalize(model_normal)), vec3(4.0));
		weight /= weight.x + weight.y + weight.z;
		float laid = brightness(model_pos.zy) * weight.x + brightness(model_pos.xz) * weight.y + brightness(model_pos.xy) * weight.z;
		color *= mix(1.0, laid / masonry_level, stone * masonry_strength);
	}
	if (has_wood) {
		// Brown: redder than green, greener than blue, not as red as a roof, not as bright as gold cloth.
		float ratio = seen.r / max(seen.g, 0.001);
		float wood = smoothstep(1.12, 1.22, ratio) * (1.0 - smoothstep(1.6, 1.75, ratio)) * smoothstep(0.3, 0.4, hue_strength)
				* step(seen.b, seen.g) * (1.0 - smoothstep(0.74, 0.8, high));
		if (wood > 0.0) {
			vec3 weight = pow(abs(normalize(model_normal)), vec3(4.0));
			weight /= weight.x + weight.y + weight.z;
			vec3 lum = vec3(0.3, 0.55, 0.15);
			float laid = dot(texture(wood_texture, model_pos.zy / wood_size).rgb, lum) * weight.x
					+ dot(texture(wood_texture, model_pos.xz / wood_size).rgb, lum) * weight.y
					+ dot(texture(wood_texture, model_pos.xy / wood_size).rgb, lum) * weight.z;
			color *= mix(1.0, laid / wood_level, wood * wood_strength);
		}
	}
	float metal = 0.0;
	float polish = 0.0;
	if (has_iron) {
		float grey = 1.0 - smoothstep(0.2, 0.28, hue_strength);
		float iron = grey * smoothstep(0.1, 0.14, high) * (1.0 - smoothstep(0.3, 0.38, high));
		if (iron > 0.0) {
			vec3 weight = pow(abs(normalize(model_normal)), vec3(4.0));
			weight /= weight.x + weight.y + weight.z;
			vec3 lum = vec3(0.3, 0.55, 0.15);
			float laid = dot(texture(iron_texture, model_pos.zy / iron_size).rgb, lum) * weight.x
					+ dot(texture(iron_texture, model_pos.xz / iron_size).rgb, lum) * weight.y
					+ dot(texture(iron_texture, model_pos.xy / iron_size).rgb, lum) * weight.z;
			color *= mix(1.0, laid / iron_level, iron * iron_strength);
		}
		// Steel: bright, cool grey.
		polish = grey * smoothstep(0.62, 0.72, high) * step(seen.r, seen.b);
		metal = max(iron * 0.35, polish * 0.45);
	}
	if (has_roof) {
		// Red (not wood brown, not flame bright) and neither upright nor flat.
		vec3 facing = normalize(model_normal);
		float red = smoothstep(1.6, 1.75, seen.r / max(seen.g, 0.001)) * (1.0 - smoothstep(0.75, 0.85, high));
		float sloping = smoothstep(0.12, 0.25, facing.y) * (1.0 - smoothstep(0.93, 0.98, facing.y));
		float tiled = red * sloping;
		if (tiled > 0.0) {
			vec2 level_way = normalize(vec2(-facing.z, facing.x) + vec2(0.0001));
			vec2 at = vec2(dot(model_pos.xz, level_way), -model_pos.y / max(sqrt(1.0 - facing.y * facing.y), 0.2));
			float laid = dot(texture(roof_texture, at / roof_size).rgb, vec3(0.3, 0.55, 0.15));
			color *= mix(1.0, laid / roof_level, tiled * roof_strength);
		}
	}
	ALBEDO = color;
	ROUGHNESS = mix(0.85, 0.35, max(polish, metal * 0.6));
	METALLIC = metal;
}

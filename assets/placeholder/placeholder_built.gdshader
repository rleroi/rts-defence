shader_type spatial;
// Placeholder material for everything built: the model's vertex colours, with
// stonework drawn into the parts painted in stone colours (warm, pale, hardly
// any hue). The texture is laid from three sides in the model's own space, so
// the models need no texture coordinates and stay one surface each.

uniform sampler2D masonry_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// World units one copy of the texture covers, and how strongly it shows.
uniform float masonry_size = 2.2;
uniform float masonry_strength = 0.9;
// Average brightness of the texture: what counts as "no change".
uniform float masonry_level = 0.31;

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
	ALBEDO = color;
	ROUGHNESS = 0.85;
}

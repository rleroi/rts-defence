shader_type spatial;
// Placeholder rock: mottled top, layered sides. Dark and cold, so level
// terrain never looks like something the player built.

uniform vec3 color_top : source_color = vec3(0.42, 0.43, 0.44);
uniform vec3 color_top_light : source_color = vec3(0.54, 0.55, 0.55);
uniform vec3 color_side : source_color = vec3(0.24, 0.25, 0.27);
uniform vec3 color_side_light : source_color = vec3(0.34, 0.35, 0.37);
// Painted textures, when the game has them (see the ground shader).
uniform bool textured = false;
uniform sampler2D top_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D side_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 strip_cells = vec2(4.0, 20.0);

varying vec3 world_pos;
varying vec3 world_normal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec2 strip_uv(vec2 p, vec2 cells) {
	return abs(fract(p / cells * 0.5) * 2.0 - 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float blotch = noise(p * 0.3) * 0.55 + noise(p * 1.3) * 0.3 + noise(p * 5.0) * 0.15;
	vec3 top = mix(color_top, color_top_light, smoothstep(0.35, 0.7, blotch));
	// Cracks: thin dark lines where two noise fields cross their middle.
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(noise(p * 0.9 + 17.0) - 0.5));
	top *= 1.0 - crack * 0.35;
	float along = p.x * abs(world_normal.z) + p.y * abs(world_normal.x);
	float layers = noise(vec2(along * 0.6, world_pos.y * 5.0 + noise(vec2(along * 0.4, 3.0)) * 2.0));
	vec3 side = mix(color_side, color_side_light, layers);
	if (textured) {
		vec3 near = texture(top_texture, strip_uv(p, strip_cells)).rgb;
		vec3 far = texture(top_texture, strip_uv(p.yx + vec2(2.9, 0.7), strip_cells * 2.1)).rgb;
		top = mix(near, far, smoothstep(0.3, 0.7, blotch)) * mix(0.85, 1.05, blotch);
		// The cliff strip stands upright on the sides, one strip width per rock height.
		side = texture(side_texture, strip_uv(vec2(world_pos.y * 2.0, along), vec2(4.0, 12.0))).rgb * 0.8;
	}
	ALBEDO = mix(side, top, step(0.5, world_normal.y));
	ROUGHNESS = 0.9;
}

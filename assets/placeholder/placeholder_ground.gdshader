shader_type spatial;
// Placeholder ground: two greens mixed in soft patches, worn earth showing
// through here and there, a little speckle, and
// a faint dark line on every cell border so the build grid stays readable.

uniform vec3 color_a : source_color = vec3(0.25, 0.37, 0.17);
uniform vec3 color_b : source_color = vec3(0.34, 0.45, 0.2);
uniform vec3 color_earth : source_color = vec3(0.43, 0.38, 0.25);
uniform float earth_size = 11.0;
uniform float earth_amount = 0.5;
uniform float patch_size = 7.0;
uniform float speckle = 0.07;
uniform float grid_lines = 0.12;
// Painted textures, when the game has them: upright strips, laid mirrored so
// they always join up. Without them the colours above are used alone.
uniform bool textured = false;
uniform sampler2D grass_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec2 strip_cells = vec2(4.0, 20.0);
uniform vec3 tint : source_color = vec3(1.0);

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Mirrored repeat of a strip that covers `cells` board cells.
vec2 strip_uv(vec2 p, vec2 cells) {
	return abs(fract(p / cells * 0.5) * 2.0 - 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = noise(p / patch_size) * 0.6 + noise(p / (patch_size * 0.3)) * 0.3 + noise(p * 2.5) * 0.1;
	vec3 color = mix(color_a, color_b, smoothstep(0.3, 0.7, n));
	if (textured) {
		// Two layers at different sizes and turned against each other hide the repeat.
		vec3 near = texture(grass_texture, strip_uv(p, strip_cells)).rgb;
		vec3 far = texture(grass_texture, strip_uv(p.yx + vec2(3.7, 1.3), strip_cells * 2.3)).rgb;
		color = mix(near, far, smoothstep(0.25, 0.75, noise(p / 9.0 + 5.0))) * mix(0.82, 1.08, n) * tint;
	}
	float bare = noise(p / earth_size + vec2(31.0, 17.0)) * 0.7 + noise(p / (earth_size * 0.25)) * 0.3;
	vec3 earth = textured ? texture(earth_texture, strip_uv(p + vec2(1.1, 6.3), strip_cells)).rgb * tint : color_earth;
	color = mix(color, earth, smoothstep(0.62, 0.78, bare) * earth_amount);
	color *= 1.0 + (hash(floor(p * 7.0)) - 0.5) * speckle * 2.0;
	vec2 in_cell = abs(fract(p) - 0.5);
	color *= 1.0 - smoothstep(0.44, 0.5, max(in_cell.x, in_cell.y)) * grid_lines;
	ALBEDO = color;
	ROUGHNESS = 0.95;
}

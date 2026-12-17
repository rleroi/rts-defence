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
// Cells one copy of the grass image covers, and its normal map (relief in the light) when there is one.
uniform vec2 grass_cells = vec2(4.0, 20.0);
uniform vec3 grass_tint : source_color = vec3(1.0);
uniform bool grass_relief = false;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_strength = 0.8;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 road_tint : source_color = vec3(1.08, 1.0, 0.86);
// Where water, rock and roads lie (grid_view._terrain_mask): red water, green rock, blue road, each
// a distance to the edge in cells, 0.5 on the edge, more inside, +-mask_reach cells.
uniform sampler2D terrain_mask : filter_linear, repeat_disable;
uniform vec2 map_size = vec2(0.0);
uniform float mask_reach = 2.0;
uniform vec3 color_sand : source_color = vec3(0.6, 0.53, 0.36);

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

// Signed distance in cells to the water edge (x), rock edge (y) and the edge
// of the roads worn along the enemy routes (z), inside positive, with a wobble so no edge runs straight along the cells. The same
// in every terrain shader, so the materials meet without a step.
vec3 edge_distance(vec2 p) {
	if (map_size.x <= 0.0) {
		return vec3(-9.0);
	}
	vec3 mask = texture(terrain_mask, p / map_size).rgb;
	float wobble = (noise(p * 1.3 + 40.0) - 0.5) * 0.5 + (noise(p * 4.5 + 9.0) - 0.5) * 0.16;
	return (mask - 0.5) * 2.0 * mask_reach + wobble;
}

vec3 sand(vec2 p) {
	return color_sand * (0.9 + noise(p * 3.0) * 0.2);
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
		vec3 near = texture(grass_texture, strip_uv(p, grass_cells)).rgb;
		vec3 far = texture(grass_texture, strip_uv(p.yx + vec2(3.7, 1.3), grass_cells * 2.3)).rgb;
		color = mix(near, far, smoothstep(0.25, 0.75, noise(p / 9.0 + 5.0))) * mix(0.82, 1.08, n) * tint * grass_tint;
	}
	float grassy = 1.0;
	float bare = noise(p / earth_size + vec2(31.0, 17.0)) * 0.7 + noise(p / (earth_size * 0.25)) * 0.3;
	vec3 earth = textured ? texture(earth_texture, strip_uv(p + vec2(1.1, 6.3), strip_cells)).rgb * tint : color_earth;
	float worn = smoothstep(0.62, 0.78, bare) * earth_amount;
	color = mix(color, earth, worn);
	grassy *= 1.0 - worn;
	color *= 1.0 + (hash(floor(p * 7.0)) - 0.5) * speckle * 2.0;
	// Bare earth at the foot of rock, a sandy bank along water.
	vec3 edge = edge_distance(p);
	// A worn road where the enemy walks: trodden earth, grass creeping in from the sides.
	color = mix(color, earth * road_tint, smoothstep(-0.55, 0.25, edge.z + (noise(p * 2.2) - 0.5) * 0.5) * 0.9);
	color = mix(color, earth * 0.7, smoothstep(-0.75, -0.05, edge.y) * 0.85);
	color = mix(color, sand(p), smoothstep(-1.0, -0.25, edge.x));
	vec2 in_cell = abs(fract(p) - 0.5);
	color *= 1.0 - smoothstep(0.44, 0.5, max(in_cell.x, in_cell.y)) * grid_lines;
	if (textured && grass_relief) {
		// Relief from the normal map, only where grass shows. The image is laid
		// mirrored, so its slopes turn around with every other copy.
		grassy *= (1.0 - smoothstep(-0.75, -0.05, edge.y)) * (1.0 - smoothstep(-1.0, -0.25, edge.x)) * (1.0 - smoothstep(-0.55, 0.25, edge.z));
		vec2 turned = sign(fract(p / grass_cells * 0.5) * 2.0 - 1.0);
		vec3 slope = texture(grass_normal, strip_uv(p, grass_cells)).rgb * 2.0 - 1.0;
		vec3 up = normalize(vec3(slope.x * turned.x * relief_strength * grassy, 1.0, -slope.y * turned.y * relief_strength * grassy));
		NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	}
	ALBEDO = color;
	ROUGHNESS = 0.95;
}

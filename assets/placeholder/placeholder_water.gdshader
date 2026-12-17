shader_type spatial;
// Placeholder water: sandy bank, a moving foam line, pale shallows and dark
// depths by distance from the shore, slow ripples on top.

uniform vec3 color_deep : source_color = vec3(0.08, 0.27, 0.41);
uniform vec3 color_shallow : source_color = vec3(0.2, 0.5, 0.52);
uniform vec3 color_foam : source_color = vec3(0.85, 0.92, 0.9);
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	// Without a mask: open water everywhere.
	float depth = map_size.x > 0.0 ? edge_distance(p).x : 9.0;
	vec3 color = mix(color_shallow, color_deep, smoothstep(0.2, 1.6, depth));
	float ripples = noise(p * 0.9 + vec2(TIME * 0.2, TIME * 0.08)) * 0.6 + noise(p * 2.4 - vec2(TIME * 0.15, TIME * 0.22)) * 0.4;
	color *= 0.88 + smoothstep(0.35, 0.8, ripples) * 0.3;
	color += vec3(0.25) * smoothstep(0.84, 0.9, noise(p * 3.5 + vec2(TIME * 0.5, -TIME * 0.3)));
	// Foam: a line that breathes in and out along the bank, and a fainter second one.
	float tide = sin(TIME * 0.8 + noise(p * 0.6) * 6.0) * 0.06;
	float foam = 1.0 - smoothstep(0.0, 0.1, abs(depth - 0.3 - tide));
	foam += (1.0 - smoothstep(0.0, 0.07, abs(depth - 0.62 - tide * 2.0))) * 0.35 * noise(p * 5.0 + TIME * 0.3);
	color = mix(color, color_foam, clamp(foam, 0.0, 1.0) * 0.85);
	// The bank: wet sand reaching a little way into the water's cells.
	float bank = 1.0 - smoothstep(0.12, 0.26, depth);
	color = mix(color, sand(p) * mix(0.72, 1.0, 1.0 - smoothstep(-0.1, 0.2, depth)), bank);
	ALBEDO = color;
	ROUGHNESS = mix(0.12, 0.95, bank);
	METALLIC = mix(0.2, 0.0, bank);
}

shader_type spatial;
// Placeholder water: slow drifting light and dark patches with small glints.

uniform vec3 color_deep : source_color = vec3(0.1, 0.27, 0.5);
uniform vec3 color_light : source_color = vec3(0.22, 0.48, 0.72);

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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float waves = noise(p * 0.8 + vec2(TIME * 0.25, TIME * 0.1)) * 0.6 + noise(p * 2.2 - vec2(TIME * 0.2, TIME * 0.3)) * 0.4;
	vec3 color = mix(color_deep, color_light, smoothstep(0.3, 0.75, waves));
	color += vec3(0.5) * smoothstep(0.8, 0.86, noise(p * 4.0 + vec2(TIME * 0.6, -TIME * 0.4)));
	ALBEDO = color;
	ROUGHNESS = 0.15;
	METALLIC = 0.2;
}

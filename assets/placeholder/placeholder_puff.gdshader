shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
// One soft round puff per instance, turned to the camera. The instance colour
// is its colour; INSTANCE_CUSTOM.x above 0 makes it hard-edged (chips, sparks),
// .y makes it shine (fire).

varying flat vec2 look;

void vertex() {
	look = INSTANCE_CUSTOM.xy;
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mat4(vec4(1.0, 0.0, 0.0, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0));
	VERTEX *= size;
	// A little nearer than it is, so soft puffs do not show a line where they meet the ground.
	VERTEX.z += size * 0.6 * (1.0 - INSTANCE_CUSTOM.x);
}

void fragment() {
	vec2 at = UV * 2.0 - 1.0;
	float far = length(at);
	float soft = smoothstep(1.0, 0.15, far);
	float hard = step(max(abs(at.x), abs(at.y)), 0.7);
	ALBEDO = COLOR.rgb * (1.0 + look.y * 1.6);
	ALPHA = COLOR.a * mix(soft, hard, look.x);
}

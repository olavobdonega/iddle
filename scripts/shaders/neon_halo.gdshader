shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never;

uniform float blade_length;
uniform float pulse;
varying vec2 offset;
varying float half_length;

void vertex() {
	// Projeta o eixo da espada na câmera ortográfica e mantém o halo voltado à tela.
	vec3 axis = MODELVIEW_MATRIX[1].xyz;
	half_length = 0.5 * blade_length * length(axis.xy);
	vec2 along = half_length > 0.0001 ? normalize(axis.xy) : vec2(0.0, 1.0);
	vec2 across = vec2(along.y, -along.x);
	offset = VERTEX.xy * vec2(1.0, 2.0 * half_length + 1.0);
	VERTEX = MODELVIEW_MATRIX[3].xyz;
	VERTEX.xy += along * offset.y + across * offset.x;
	VERTEX.z += axis.z * clamp(offset.y / max(half_length, 0.001), -1.0, 1.0) * blade_length * 0.5;
}

void fragment() {
	vec2 d = vec2(offset.x, max(abs(offset.y) - half_length, 0.0));
	float radius = 0.16 + 0.09 * pulse;
	float glow = exp(-dot(d, d) / (radius * radius));
	ALBEDO = mix(vec3(0.0, 0.92, 1.0), vec3(0.59, 0.18, 1.0), smoothstep(-half_length, half_length + 0.001, offset.y));
	ALPHA = glow * (0.34 + 0.36 * pulse);
}

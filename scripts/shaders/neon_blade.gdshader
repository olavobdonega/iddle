shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float pulse;
uniform bool imported_blade = false;
varying float ridge;
varying float height;

void vertex() {
	// No GLB a ponta fica em V=0 e as quatro quinas são equidistantes em U.
	height = imported_blade ? 1.0 - UV.y : UV.y;
	ridge = imported_blade ? mod(round(UV.x * 3.0), 2.0) : 1.0 - abs(2.0 * UV.x - 1.0);
}

void fragment() {
	vec3 color = mix(vec3(0.01, 0.93, 1.0), vec3(0.62, 0.15, 1.0), smoothstep(0.18, 0.96, height));
	float core = smoothstep(0.38, 0.93, ridge);
	ALBEDO = mix(color * (0.74 + 0.26 * pulse), vec3(0.91, 1.0, 1.0), core);
}

shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float swing;

void fragment() {
	// U é a fase amostrada da animação. V=0 na base e V=1 na ponta.
	float age = swing - UV.x;
	float tail = 1.0 - smoothstep(0.0, 0.43, age);
	float fade = smoothstep(0.28, 0.38, UV.x) * (1.0 - smoothstep(0.6, 0.71, UV.x));
	fade *= 1.0 - smoothstep(0.71, 0.90, swing);
	float band = (UV.y - 1.0) / (0.32 + 0.68 * tail);
	float core = exp(-band * band * 600.0);
	float shine = exp(-band * band * 54.0);
	float veil = smoothstep(0.10, 1.0, UV.y) * (1.0 - smoothstep(1.0, 1.15, UV.y));
	vec3 color = mix(vec3(0.57, 0.12, 1.0), vec3(0.0, 0.89, 1.0), tail * tail);
	ALBEDO = mix(color, vec3(0.88, 1.0, 1.0), core);
	ALPHA = step(0.0, age) * fade * sqrt(tail) * min(1.0, 0.68 * core + 0.56 * shine + 0.50 * veil);
}

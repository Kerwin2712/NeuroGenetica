shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

// Charco de aceite: disco plano con borde irregular y brillo húmedo.
// Todo es procedural (sin texturas), así que se puede ajustar desde el
// inspector del material o sustituir la malla por cualquier modelo .glb.

uniform vec4 puddle_tint : source_color = vec4(0.035, 0.03, 0.02, 1.0);
uniform float puddle_radius : hint_range(0.4, 1.0) = 0.78;
uniform float edge_irregularity : hint_range(0.0, 0.5) = 0.22;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void fragment() {
	vec2 centered = UV * 2.0 - 1.0;
	float dist = length(centered);

	float wobble = value_noise(centered * 3.1) * 0.6 + value_noise(centered * 6.7) * 0.4;
	float edge = puddle_radius + (wobble - 0.5) * edge_irregularity;
	float alpha = 1.0 - smoothstep(edge - 0.12, edge, dist);

	// Brillo húmedo: zonas más claras donde el aceite refleja la luz.
	float sheen = smoothstep(0.7, 0.05, dist) * (0.35 + 0.65 * value_noise(centered * 1.9 + vec2(4.2, 7.3)));
	vec3 wet = puddle_tint.rgb + vec3(0.075, 0.07, 0.06) * sheen;

	ALBEDO = wet;
	ALPHA = clamp(alpha * puddle_tint.a, 0.0, 1.0);
	ROUGHNESS = mix(0.32, 0.08, sheen);
	METALLIC = 0.35;
	SPECULAR = 0.65;

	if (ALPHA < 0.01) {
		discard;
	}
}

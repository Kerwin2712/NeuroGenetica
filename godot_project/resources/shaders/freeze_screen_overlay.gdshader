shader_type canvas_item;

uniform vec4 freeze_color : source_color = vec4(0.58, 0.82, 1.0, 1.0);
uniform float effect_alpha : hint_range(0.0, 0.22) = 0.0;

void fragment() {
	float edge_distance = min(
		min(UV.x, 1.0 - UV.x),
		min(UV.y, 1.0 - UV.y)
	);
	float edge_gradient = 1.0 - smoothstep(0.0, 0.42, edge_distance);
	float gradient_alpha = mix(0.18, 1.0, edge_gradient);
	COLOR = vec4(freeze_color.rgb, freeze_color.a * effect_alpha * gradient_alpha);
}

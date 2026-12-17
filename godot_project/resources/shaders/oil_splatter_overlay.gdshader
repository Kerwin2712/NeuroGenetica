shader_type canvas_item;

// Intensidad del difuminado de la mancha de aceite (en texels).
// Valores entre 2.0 y 2.5 dan un desenfoque suave sin perder la forma.
uniform float blur_amount : hint_range(0.0, 5.0) = 2.2;

// El modulate del Control (incluye el alfa del desvanecimiento) se captura en
// el vertex para multiplicarlo una sola vez en el fragment.
varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE * blur_amount;

	// textureLod suaviza los bordes aprovechando los mipmaps de la textura.
	vec4 tex = textureLod(TEXTURE, UV, blur_amount) * 0.20;

	// 8 muestras vecinas para difuminar también el interior de la mancha.
	tex += textureLod(TEXTURE, UV + vec2(step_uv.x, 0.0), 0.0) * 0.12;
	tex += textureLod(TEXTURE, UV - vec2(step_uv.x, 0.0), 0.0) * 0.12;
	tex += textureLod(TEXTURE, UV + vec2(0.0, step_uv.y), 0.0) * 0.12;
	tex += textureLod(TEXTURE, UV - vec2(0.0, step_uv.y), 0.0) * 0.12;
	tex += textureLod(TEXTURE, UV + vec2(step_uv.x, step_uv.y), 0.0) * 0.08;
	tex += textureLod(TEXTURE, UV + vec2(-step_uv.x, step_uv.y), 0.0) * 0.08;
	tex += textureLod(TEXTURE, UV + vec2(step_uv.x, -step_uv.y), 0.0) * 0.08;
	tex += textureLod(TEXTURE, UV + vec2(-step_uv.x, -step_uv.y), 0.0) * 0.08;

	COLOR = tex * v_modulate;
}

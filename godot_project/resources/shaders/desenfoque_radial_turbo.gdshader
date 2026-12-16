shader_type canvas_item;

uniform sampler2D textura_pantalla : hint_screen_texture, filter_linear;
uniform float intensidad_efecto = 0.0;

void fragment() {
	vec2 direccion_radial = SCREEN_UV - vec2(0.5);
	float radio = length(direccion_radial);
	float mascara_borde = smoothstep(0.08, 0.62, radio);
	vec2 desplazamiento = direccion_radial * intensidad_efecto * 0.05 * mascara_borde;

	vec3 color = texture(textura_pantalla, SCREEN_UV - desplazamiento).rgb * 0.16;
	color += texture(textura_pantalla, SCREEN_UV - desplazamiento * 0.5).rgb * 0.22;
	color += texture(textura_pantalla, SCREEN_UV).rgb * 0.24;
	color += texture(textura_pantalla, SCREEN_UV + desplazamiento * 0.5).rgb * 0.22;
	color += texture(textura_pantalla, SCREEN_UV + desplazamiento).rgb * 0.16;

	COLOR = vec4(color, 1.0);
}

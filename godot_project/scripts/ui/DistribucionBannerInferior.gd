extends RefCounted


static func configurar(
	recuadro: PanelContainer,
	etiqueta: Label,
	mensaje: String,
	margen_izquierdo: float,
	margen_derecho: float,
	centro_preferido: float
) -> void:
	if not is_instance_valid(recuadro) or not is_instance_valid(etiqueta):
		push_error("No se pudo ajustar el aviso inferior: faltan nodos del HUD.")
		return

	var vista := recuadro.get_viewport()
	if not is_instance_valid(vista):
		push_error("No se pudo ajustar el aviso inferior: la vista no está disponible.")
		return

	var ancho_vista := vista.get_visible_rect().size.x
	var limite_izquierdo := maxf(16.0, margen_izquierdo)
	var limite_derecho := minf(ancho_vista - 16.0, margen_derecho)
	if limite_derecho <= limite_izquierdo:
		push_error("No hay espacio libre para mostrar el aviso sin solaparlo con el HUD.")
		recuadro.visible = false
		return

	var estilo := recuadro.get_theme_stylebox("panel")
	if not is_instance_valid(estilo):
		push_error("No se pudo ajustar el aviso inferior: falta su estilo compartido.")
		return

	var relleno := estilo.get_minimum_size()
	var ancho_disponible := limite_derecho - limite_izquierdo
	if ancho_disponible <= relleno.x:
		push_error("No hay espacio suficiente para mostrar el aviso sin solaparlo con el HUD.")
		recuadro.visible = false
		return

	etiqueta.text = mensaje
	etiqueta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	etiqueta.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	etiqueta.autowrap_mode = TextServer.AUTOWRAP_OFF
	etiqueta.custom_minimum_size = Vector2.ZERO

	var ancho_texto_natural := etiqueta.get_combined_minimum_size().x
	var ancho_recuadro := minf(ancho_texto_natural + relleno.x, ancho_disponible)
	var ancho_texto := maxf(1.0, ancho_recuadro - relleno.x)
	if ancho_texto_natural > ancho_texto:
		etiqueta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		etiqueta.custom_minimum_size.x = ancho_texto

	var centro_x := clampf(
		centro_preferido,
		limite_izquierdo + ancho_recuadro * 0.5,
		limite_derecho - ancho_recuadro * 0.5
	)
	var desplazamiento_centro := centro_x - ancho_vista * 0.5
	var alto_recuadro := maxf(44.0, etiqueta.get_combined_minimum_size().y + relleno.y)

	recuadro.offset_left = desplazamiento_centro - ancho_recuadro * 0.5
	recuadro.offset_right = desplazamiento_centro + ancho_recuadro * 0.5
	recuadro.offset_bottom = -22.0
	recuadro.offset_top = -22.0 - alto_recuadro
	recuadro.visible = true

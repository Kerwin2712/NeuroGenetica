extends SceneTree

# Verificación de la permanencia de 1.5 s de OilTrap con varios vehículos,
# deduplicación por ID, pantalla dividida (2P) e IA, y restauración del PNG de
# la mancha en los HUD (1P y 2P).

const SMUDGE_PNG_PATH := "res://textures/ui/Mancha de Aceite/mancha_aceite.png"
const SHADER_PATH := "res://resources/shaders/oil_splatter_overlay.gdshader"
const SPLATTER_SCENE_PATH := "res://scenes/ui/oil_splatter_overlay.tscn"
const HUD_SCENES := [
	"res://scenes/Race3D.tscn",
	"res://scenes/Highway3D.tscn",
	"res://scenes/TestWorld3D.tscn",
]

var all_ok := true


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _initialize() -> void:
	print("OIL_TRAP_MULTI_BEGIN")
	call_deferred("_run")


func _finish() -> void:
	print("OIL_TRAP_MULTI_RESULT=", all_ok)
	print("OIL_TRAP_MULTI_END")
	quit(0 if all_ok else 1)


func _make_overlay() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "OilOverlay"
	layer.set_script(load("res://scripts/ui/OilOverlay.gd"))
	layer.add_to_group("oil_overlay")
	var splatter_scene := load(SPLATTER_SCENE_PATH) as PackedScene
	var smudge := splatter_scene.instantiate() as TextureRect
	smudge.name = "Smudge"
	layer.add_child(smudge)
	root.add_child(layer)
	return layer


func _wait_until_freed(node: Node, timeout: float) -> float:
	var start := Time.get_ticks_msec()
	var deadline := start + int(timeout * 1000.0)
	while is_instance_valid(node) and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	return float(Time.get_ticks_msec() - start) / 1000.0


func _make_car(scene: PackedScene, is_player: bool, slot: int) -> Car3D:
	var car := scene.instantiate() as Car3D
	car.is_player = is_player
	car.manual_control_slot = slot if is_player else 0
	root.add_child(car)
	return car


func _make_trap(scene: PackedScene, x: float) -> Node3D:
	var trap := scene.instantiate() as Node3D
	trap.position = Vector3(x, 0.0, 0.0)
	root.add_child(trap)
	return trap


func _run() -> void:
	# ---------------------------------------------------------------
	# 1) Textura PNG real en los HUD de las tres escenas.
	# ---------------------------------------------------------------
	for scene_path in HUD_SCENES:
		var packed := load(scene_path) as PackedScene
		_check(packed != null, "Carga " + scene_path)
		if packed == null:
			continue
		var inst := packed.instantiate()
		var smudge := inst.get_node_or_null("OilOverlay/Smudge") as TextureRect
		_check(smudge != null and smudge.texture is Texture2D, scene_path + ": Smudge es TextureRect con textura")
		if smudge != null and smudge.texture != null:
			_check(smudge.texture.resource_path == SMUDGE_PNG_PATH,
				scene_path + ": Smudge usa " + SMUDGE_PNG_PATH)
			_check(smudge.scene_file_path == SPLATTER_SCENE_PATH,
				scene_path + ": Smudge es instancia de la escena reutilizable")
			_check(is_equal_approx(float(smudge.get("max_splatter_alpha")), 0.85),
				scene_path + ": opacidad manual 0.85 conservada")
		inst.free()

	var texture := load(SMUDGE_PNG_PATH) as Texture2D
	_check(texture != null, "El PNG de la mancha existe y carga")

	# ---------------------------------------------------------------
	# 2) Overlay: Smudge2 usa la misma escena y material propio.
	# ---------------------------------------------------------------
	var overlay := _make_overlay()
	var smudge1 := overlay.get_node("Smudge") as TextureRect
	await process_frame
	var smudge2 := overlay.get_node_or_null("Smudge2") as TextureRect
	_check(smudge2 != null, "Se crea Smudge2 para el Jugador 2")
	_check(smudge1.texture != null and smudge1.texture.resource_path == SMUDGE_PNG_PATH,
		"Smudge conserva el PNG tras prepararse")
	if smudge2 != null:
		_check(smudge2.texture != null and smudge2.texture.resource_path == SMUDGE_PNG_PATH,
			"Smudge2 usa el PNG real")
		_check(smudge2.expand_mode == smudge1.expand_mode, "Smudge2 conserva expand_mode")
		_check(smudge2.stretch_mode == smudge1.stretch_mode, "Smudge2 conserva stretch_mode")
		_check(smudge2.scene_file_path == SPLATTER_SCENE_PATH,
			"Smudge2 es otra instancia de la escena reutilizable")
		_check(smudge2.material != smudge1.material,
			"Cada mancha tiene su propia copia del material")
	_check(smudge1.scene_file_path == SPLATTER_SCENE_PATH,
		"Smudge es instancia de la escena reutilizable")
	_check(smudge1.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and
		smudge1.stretch_mode == TextureRect.STRETCH_SCALE,
		"Smudge respeta expand_mode y stretch_mode de la escena")
	_check(smudge1.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Smudge no bloquea clics")
	_check(smudge1.material is ShaderMaterial, "Smudge tiene ShaderMaterial")
	if smudge1.material is ShaderMaterial:
		var mat := smudge1.material as ShaderMaterial
		_check(mat.shader != null and mat.shader.resource_path == SHADER_PATH, "Shader de difuminado cargado")
		_check(mat.shader != null and mat.shader.code.contains("textureLod(TEXTURE, UV, blur_amount)"),
			"El shader usa textureLod(TEXTURE, UV, blur_amount)")
		_check(is_equal_approx(float(mat.get_shader_parameter("blur_amount")), 2.2),
			"blur_amount inicial 2.2")
	_check(is_equal_approx(float(smudge1.get("max_splatter_alpha")), 0.85),
		"max_splatter_alpha manual 0.85 en la escena reutilizable")

	# ---------------------------------------------------------------
	# 3) Pantalla dividida: J1, J2 y IA durante la permanencia.
	# ---------------------------------------------------------------
	var split_script := load("res://scripts/SplitScreenManager3D.gd")
	var split_manager := split_script.new() as Node
	split_manager.name = "SplitScreenManager3D"
	root.add_child(split_manager)

	var car_scene := load("res://scenes/Car3D.tscn") as PackedScene
	var trap_scene := load("res://scenes/Trampas/oil_trap.tscn") as PackedScene
	var p1 := _make_car(car_scene, true, 0)
	var p2 := _make_car(car_scene, true, 1)
	var ai := _make_car(car_scene, false, 0)
	await process_frame

	split_manager.call("configure", [p1, p2], root)
	await process_frame
	_check(bool(split_manager.get("enabled")), "SplitScreenManager3D activado")

	var trap := _make_trap(trap_scene, 100.0)
	_check(is_equal_approx(float(trap.get("effect_duration")), 5.0),
		"effect_duration por defecto 5.0")
	_check(is_equal_approx(float(trap.get("disappear_delay")), 1.5),
		"disappear_delay por defecto 1.5")
	_check(bool(trap.get("consume_on_trigger")), "consume_on_trigger por defecto true")
	trap.set("disappear_delay", 0.8)
	var area := trap.get_node("Area3D") as Area3D
	var visual := trap.get_node("VisualContainer") as Node3D

	# J1 pisa primero: empieza la cuenta de 0.8 s sin ocultar el charco.
	var first_hit_ms := Time.get_ticks_msec()
	trap.call("_on_body_entered", p1.ball)
	_check(p1.is_under_oil_effect() and p1.oil_controls_inverted, "J1 recibe el efecto completo")
	_check(is_equal_approx(p1.oil_effect_remaining, 5.0), "J1 tiene duración 5.0 s")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)), "Mancha visible en pantalla de J1")
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 1)), "J2 aún no ve mancha")
	_check(is_equal_approx(smudge1.anchor_left, 0.0) and is_equal_approx(smudge1.anchor_right, 0.5),
		"Smudge del Jugador 1 ocupa la mitad izquierda")
	_check(smudge2 != null and is_equal_approx(smudge2.anchor_left, 0.5) and
		is_equal_approx(smudge2.anchor_right, 1.0),
		"Smudge2 del Jugador 2 ocupa la mitad derecha")
	_check(is_instance_valid(trap) and area.monitoring and visual.visible,
		"El charco sigue visible y con Area3D activo tras el primer impacto")
	_check(is_equal_approx(smudge1.modulate.a, 0.85), "Alfa inicial de J1 = max_splatter_alpha")

	# Rebote del mismo vehículo: no reinicia su temporizador.
	await create_timer(0.12).timeout
	var remaining_before_rehit: float = p1.oil_effect_remaining
	trap.call("_on_body_entered", p1.ball)
	_check(p1.oil_effect_remaining < remaining_before_rehit + 0.01 and
		p1.oil_effect_remaining < 4.99,
		"El mismo vehículo no re-aplica ni reinicia el efecto")

	# J2 y la IA pisan dentro de la permanencia (sin reiniciar la cuenta).
	await create_timer(0.13).timeout
	trap.call("_on_body_entered", p2.ball)
	_check(p2.is_under_oil_effect() and p2.oil_controls_inverted,
		"J2 recibe el efecto completo dentro de disappear_delay")
	_check(p2.oil_effect_remaining > 4.8, "J2 arranca con sus 5.0 s propios")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"Mancha visible de forma independiente en la pantalla de J2")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"La mancha de J1 sigue visible")

	trap.call("_on_body_entered", ai.ball)
	_check(ai.is_under_oil_effect() and ai.oil_controls_inverted,
		"La IA también recibe el efecto dentro de disappear_delay")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)) and
		bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"La IA no crea ni altera manchas de los jugadores")

	# El charco debe liberarse ~0.8 s desde el PRIMER impacto (no reiniciar).
	await _wait_until_freed(trap, 2.0)
	var total_elapsed := float(Time.get_ticks_msec() - first_hit_ms) / 1000.0
	_check(not is_instance_valid(trap), "El charco se libera tras disappear_delay")
	_check(total_elapsed >= 0.75 and total_elapsed < 1.0,
		"El temporizador no se reinicia con contactos posteriores (liberado en %.2f s)" % total_elapsed)
	_check(p1.is_under_oil_effect() and p2.is_under_oil_effect(),
		"Liberar el charco no cancela los efectos de 5.0 s en curso")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)) and
		bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"Las manchas de ambos jugadores siguen visibles tras liberarse el charco")

	# Limpiar un jugador no afecta al otro.
	p1.clear_oil_effect()
	await process_frame
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"Limpiar el aceite de J1 oculta sólo su mancha")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"La mancha de J2 permanece visible")
	p2.clear_oil_effect()
	ai.clear_oil_effect()
	await process_frame

	# Desvanecimiento progresivo hasta 0.0 en los últimos fade_out_time.
	p1.apply_oil_effect(5.0)
	await process_frame
	_check(is_equal_approx(smudge1.modulate.a, 0.85), "Con tiempo total el alfa es 0.85")
	p1.oil_effect_remaining = 0.3
	p1.call("_update_oil_overlay")
	await process_frame
	_check(smudge1.modulate.a > 0.0 and smudge1.modulate.a < 0.85,
		"El alfa se desvanece progresivamente en los últimos segundos")
	p1.clear_oil_effect()
	await process_frame
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"Al agotarse el tiempo la mancha se oculta")

	# ---------------------------------------------------------------
	# 4) Orden inverso: IA primero y luego J2 dentro del margen.
	# ---------------------------------------------------------------
	var trap_ai := _make_trap(trap_scene, 120.0)
	trap_ai.set("disappear_delay", 0.5)
	trap_ai.call("_on_body_entered", ai.ball)
	_check(ai.is_under_oil_effect() and ai.oil_controls_inverted,
		"IA pisa primero y sufre el aceite")
	_check(not bool(overlay.call("is_smudge_visible")),
		"La IA primero no mancha ninguna pantalla")
	_check(is_instance_valid(trap_ai) and (trap_ai.get_node("Area3D") as Area3D).monitoring,
		"La IA inicia la cuenta de disappear_delay sin ocultar el charco")

	await create_timer(0.15).timeout
	trap_ai.call("_on_body_entered", p2.ball)
	_check(p2.is_under_oil_effect() and p2.oil_controls_inverted,
		"J2 llega después de la IA y recibe el efecto completo")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"J2 ve su mancha PNG en pantalla dividida")
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"La pantalla de J1 permanece limpia en este orden")
	await _wait_until_freed(trap_ai, 2.0)
	_check(not is_instance_valid(trap_ai), "El charco iniciado por la IA también se libera")
	_check(p2.is_under_oil_effect(), "El efecto de J2 sigue activo tras liberarse el charco")
	p2.clear_oil_effect()
	ai.clear_oil_effect()
	await process_frame

	# ---------------------------------------------------------------
	# 5) Orden inverso: J2 primero y luego J1 dentro del margen.
	# ---------------------------------------------------------------
	var trap_p2 := _make_trap(trap_scene, 140.0)
	trap_p2.set("disappear_delay", 0.4)
	trap_p2.call("_on_body_entered", p2.ball)
	_check(bool(overlay.call("is_smudge_visible_for_slot", 1)) and
		not bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"J2 pisa primero y sólo su pantalla muestra la mancha")
	await create_timer(0.1).timeout
	trap_p2.call("_on_body_entered", p1.ball)
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)) and
		bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"J1 llega después y ambos ven su mancha independiente")
	await _wait_until_freed(trap_p2, 2.0)
	_check(not is_instance_valid(trap_p2), "El charco iniciado por J2 se libera")
	p1.clear_oil_effect()
	p2.clear_oil_effect()
	await process_frame

	# ---------------------------------------------------------------
	# 6) Charco persistente: dedupe por ID y re-afectación tras body_exited.
	# ---------------------------------------------------------------
	var trap_persistent := _make_trap(trap_scene, 160.0)
	trap_persistent.set("consume_on_trigger", false)
	trap_persistent.set("effect_duration", 1.0)
	trap_persistent.call("_on_body_entered", p1.ball)
	_check(p1.is_under_oil_effect() and p1.oil_controls_inverted,
		"El charco persistente afecta al vehículo")
	p1.clear_oil_effect()
	trap_persistent.call("_on_body_entered", p1.ball)
	_check(not p1.is_under_oil_effect(),
		"El mismo vehículo no se re-aplica mientras no haya salido")
	trap_persistent.call("_on_body_exited", p1.ball)
	trap_persistent.call("_on_body_entered", p1.ball)
	_check(p1.is_under_oil_effect(),
		"Tras body_exited el charco persistente puede volver a afectarle")
	_check(is_instance_valid(trap_persistent), "El charco con consume_on_trigger=false no se elimina")
	p1.clear_oil_effect()
	await process_frame

	# ---------------------------------------------------------------
	# 7) Vuelta a 1P: sólo J1 a pantalla completa.
	# ---------------------------------------------------------------
	split_manager.call("disable")
	await process_frame
	p1.apply_oil_effect(2.0)
	await process_frame
	_check(is_equal_approx(smudge1.anchor_left, 0.0) and
		is_equal_approx(smudge1.anchor_right, 1.0),
		"En 1P la mancha de J1 ocupa toda la pantalla")
	_check(bool(overlay.call("is_smudge_visible_for_slot", 0)),
		"En 1P J1 ve su mancha PNG")
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"En 1P no hay mancha de J2")
	p2.apply_oil_effect(2.0)
	await process_frame
	_check(not bool(overlay.call("is_smudge_visible_for_slot", 1)),
		"En 1P el aceite de un segundo humano no mancha la pantalla")
	p1.clear_oil_effect()
	p2.clear_oil_effect()
	await process_frame

	_finish()

extends SceneTree

# Detección REAL de la Trampa de Aceite (OilTrap, clase C++ nativa) con el
# vehículo nuevo VehicleBody3D.
#
# A diferencia de `test_vehicle_body_effects.gd`, aquí NO se llama a
# `_on_body_entered` a mano: el vehículo se coloca sobre el charco y se deja
# que el motor de física emita `body_entered` desde el Area3D. Así se validan
# de verdad la máscara de colisión, la geometría del volumen de detección y la
# resolución del vehículo (cuerpo raíz con `apply_oil_effect`).

const VEHICLE_LAYER_BIT := 1 << 0  # Capa 1: cuerpos de vehículos.

var all_ok := true


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _initialize() -> void:
	print("OIL_TRAP_VEHICLE_BODY_BEGIN")
	call_deferred("_run")


func _finish() -> void:
	print("OIL_TRAP_VEHICLE_BODY_RESULT=", all_ok)
	print("OIL_TRAP_VEHICLE_BODY_END")
	quit(0 if all_ok else 1)


func _make_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)

	# Suelo en la capa 2 (suelo, muros y obstáculos sólidos), igual que en el
	# juego real; los vehículos están en la capa 1.
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 2
	ground.collision_mask = 1
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(80.0, 1.0, 200.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(ground_shape)
	world.add_child(ground)
	return world


func _make_overlay() -> CanvasLayer:
	var overlay := CanvasLayer.new()
	overlay.name = "OilOverlay"
	overlay.set_script(load("res://scripts/ui/OilOverlay.gd"))
	overlay.add_to_group("oil_overlay")
	var smudge := ColorRect.new()
	smudge.name = "Smudge"
	overlay.add_child(smudge)
	root.add_child(overlay)
	return overlay


func _run() -> void:
	var trap_scene := load("res://scenes/Trampas/oil_trap.tscn") as PackedScene
	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	_check(trap_scene != null, "oil_trap.tscn carga")
	_check(vehicle_scene != null, "vehicle_body_3d.tscn carga")
	if trap_scene == null or vehicle_scene == null:
		_finish()
		return

	var world := _make_world()
	var overlay := _make_overlay()

	# ---------------------------------------------------------------
	# 1) El área del charco sólo detecta vehículos y no es sólida.
	# ---------------------------------------------------------------
	var trap := trap_scene.instantiate() as Node3D
	trap.set("consume_on_trigger", true)
	trap.set("effect_duration", 5.0)
	world.add_child(trap)
	trap.global_position = Vector3.ZERO
	var area := trap.get_node("Area3D") as Area3D
	var shape_node := trap.get_node("Area3D/CollisionShape3D") as CollisionShape3D

	_check(area.collision_layer == 0, "El área del charco no es sólida (capa 0)")
	_check((area.collision_mask & VEHICLE_LAYER_BIT) != 0, "El área del charco vigila la capa de vehículos")
	_check((area.collision_mask & VEHICLE_LAYER_BIT) == area.collision_mask, "El área del charco ignora suelo y muros")
	_check(area.monitoring, "El área del charco está monitorizando")
	_check(shape_node != null and shape_node.shape is CylinderShape3D, "El volumen de detección es un cilindro")
	if shape_node != null and shape_node.shape is CylinderShape3D:
		var cylinder := shape_node.shape as CylinderShape3D
		_check(cylinder.radius >= 1.0, "El radio del charco cubre el ancho del vehículo")
		_check(cylinder.height >= 0.4, "La altura del charco alcanza el chasis del vehículo")

	# ---------------------------------------------------------------
	# 2) El VehicleBody3D dispara la detección al pisar el charco.
	# ---------------------------------------------------------------
	var vehicle := vehicle_scene.instantiate() as VehicleBody3D
	_check(vehicle != null, "Se instancia un VehicleBody3D")
	if vehicle == null:
		_finish()
		return
	vehicle.name = "VehicleBody3D_detection"
	vehicle.is_player = true
	world.add_child(vehicle)
	vehicle.global_position = Vector3(0.0, 0.4, 0.0)
	_check((vehicle.collision_layer & VEHICLE_LAYER_BIT) != 0, "El vehículo está en la capa de vehículos")

	var detected := false
	for _frame in range(120):
		await physics_frame
		if is_instance_valid(vehicle) and vehicle.is_under_oil_effect():
			detected = true
			break

	_check(detected, "El Area3D detecta el VehicleBody3D sin llamadas manuales")
	if detected:
		_check(vehicle.oil_controls_inverted, "El aceite invierte los controles del vehículo nuevo")
		_check(bool(overlay.call("is_smudge_visible")), "La mancha aparece para el jugador humano")

	# El charco consumible permanece 1.5 s y después se libera solo.
	var freed := false
	for _frame in range(180):
		await physics_frame
		if not is_instance_valid(trap):
			freed = true
			break
	_check(freed, "El charco con consume_on_trigger=true se libera tras disappear_delay")

	# ---------------------------------------------------------------
	# 3) El charco no frena al vehículo (sólo detección).
	# ---------------------------------------------------------------
	if is_instance_valid(vehicle):
		var start_z: float = vehicle.global_position.z
		vehicle.linear_velocity = Vector3(0.0, 0.0, 12.0)
		for _frame in range(30):
			await physics_frame
		var avanzado := is_instance_valid(vehicle) and (vehicle.global_position.z - start_z) > 1.0
		_check(avanzado, "El vehículo atraviesa el charco sin quedarse frenado")

	# El emisor queda protegido al soltar el charco, pero puede afectarse si
	# vuelve a pisarlo después del margen inicial.
	vehicle.clear_oil_effect()
	var emitter_trap := trap_scene.instantiate() as Node3D
	emitter_trap.set_meta("source_vehicle_id", vehicle.get_instance_id())
	world.add_child(emitter_trap)
	emitter_trap.global_position = vehicle.global_position + Vector3(20.0, 0.0, 0.0)
	await process_frame
	emitter_trap.call("_on_body_entered", vehicle)
	_check(not vehicle.is_under_oil_effect(), "El emisor conserva inmunidad durante el margen inicial.")
	await create_timer(0.8).timeout
	emitter_trap.call("_on_body_entered", vehicle)
	_check(vehicle.is_under_oil_effect(), "El emisor puede recibir el efecto al volver tras la inmunidad.")

	# ---------------------------------------------------------------
	# 4) Un cuerpo ajeno en la capa de vehículos no rompe el charco.
	# ---------------------------------------------------------------
	var other_trap := trap_scene.instantiate() as Node3D
	other_trap.set("consume_on_trigger", true)
	world.add_child(other_trap)
	other_trap.global_position = Vector3(20.0, 0.0, 0.0)

	var impostor := StaticBody3D.new()
	impostor.collision_layer = VEHICLE_LAYER_BIT
	impostor.collision_mask = 2
	var impostor_shape := CollisionShape3D.new()
	var impostor_box := BoxShape3D.new()
	impostor_box.size = Vector3(1.0, 1.0, 1.0)
	impostor_shape.shape = impostor_box
	impostor.add_child(impostor_shape)
	world.add_child(impostor)
	impostor.global_position = Vector3(20.0, 0.4, 0.0)

	for _frame in range(30):
		await physics_frame
	_check(is_instance_valid(other_trap), "Un cuerpo sin apply_oil_effect no consume el charco")

	_finish()

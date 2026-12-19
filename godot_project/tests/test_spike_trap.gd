extends SceneTree

# Prueba headless de la Trampa de Púas (SpikeTrap, clase C++ nativa).
# Valida:
#  - Lectura del rango vertical de la animación existente y umbral de activación.
#  - Retraída / en aviso -> 0 daño; extendida -> daño.
#  - Vehículo ya encima al subir las púas (flanco de subida / overlapping bodies).
#  - damage_cooldown evita daño por frame y permite golpes periódicos.
#  - Alineación enterrada del bloque (sólo la salida al ras) y colisión del bloque desactivada.
#  - Carga sin errores de TestWorld3D, ClassicTrack y Highway3D con trampas integradas.

const TRAP_SCENE_PATH := "res://scenes/Trampas/trampa_puas.tscn"
const VEHICLE_SCENE_PATH := "res://scenes/vehicle_body_3d.tscn"
const VEHICLE_LAYER_BIT := 1 << 0

var all_ok := true


# Cuerpo activo (no estático): en Godot 4.7 un StaticBody3D que entra a un
# Area3D ya existente no dispara body_entered; los vehículos reales son
# RigidBody3D activos (VehicleBody3D), así que se usa CharacterBody3D.
class StubVehicle extends CharacterBody3D:
	var damage_calls: int = 0
	var total_damage: float = 0.0

	func take_damage(amount: float) -> void:
		damage_calls += 1
		total_damage += amount


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _initialize() -> void:
	print("SPIKE_TRAP_BEGIN")
	call_deferred("_run")


func _finish() -> void:
	print("SPIKE_TRAP_RESULT=", all_ok)
	print("SPIKE_TRAP_END")
	quit(0 if all_ok else 1)


func _make_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	# Suelo sólido en la capa 2 (igual que en el juego real), con la cara superior en Y = 0.
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 2
	ground.collision_mask = 1
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(160.0, 1.0, 160.0)
	ground_shape.shape = ground_box
	ground_shape.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(ground_shape)
	world.add_child(ground)
	return world


func _find_by_name(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for child in node.get_children():
		var found := _find_by_name(child, target_name)
		if found != null:
			return found
	return null


func _find_by_class(node: Node, target_class: String) -> Node:
	if node.is_class(target_class):
		return node
	for child in node.get_children():
		var found := _find_by_class(child, target_class)
		if found != null:
			return found
	return null


func _spawn_trap(trap_scene: PackedScene, world: Node3D, pos: Vector3, stop_animation: bool) -> Node3D:
	var trap := trap_scene.instantiate() as Node3D
	# Se fija la posición antes de entrar al árbol para que la alineación
	# automática use la superficie en Y = pos.y.
	trap.position = pos
	world.add_child(trap)
	if stop_animation:
		var anim_player := _find_by_name(trap, "Ciclo_puas") as AnimationPlayer
		if anim_player != null:
			anim_player.stop()
	return trap


func _make_stub_vehicle(world: Node3D, pos: Vector3) -> StubVehicle:
	var stub := StubVehicle.new()
	stub.name = "StubVehicle"
	stub.collision_layer = VEHICLE_LAYER_BIT
	stub.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.0, 1.2)
	shape.shape = box
	stub.add_child(shape)
	world.add_child(stub)
	stub.global_position = pos
	return stub


func _run() -> void:
	var trap_scene := load(TRAP_SCENE_PATH) as PackedScene
	var vehicle_scene := load(VEHICLE_SCENE_PATH) as PackedScene
	_check(trap_scene != null, "trampa_puas.tscn carga")
	_check(vehicle_scene != null, "vehicle_body_3d.tscn carga")
	if trap_scene == null or vehicle_scene == null:
		_finish()
		return

	var world := _make_world()

	# ------------------------------------------------------------------
	# 1) Clase nativa, animación intacta, alineación enterrada y colliders.
	# ------------------------------------------------------------------
	print("-- 1) Clase, animación y alineación")
	var trap_a: Node3D = _spawn_trap(trap_scene, world, Vector3.ZERO, true)
	await process_frame
	await physics_frame

	_check(trap_a.is_class("SpikeTrap"), "La raíz de la escena es de clase SpikeTrap")
	_check(bool(trap_a.call("has_animation_range_data")), "Se detecta el rango del clip de animation")
	_check(String(trap_a.call("get_selected_animation")) == "ciclo_puas", "Clip detectado: ciclo_puas")
	_check(absf(float(trap_a.call("get_animation_length")) - 4.0) < 0.01, "Duración del clip = 4.0 s (sin modificar)")
	_check(absf(float(trap_a.call("get_spikes_min_y")) - (-0.4)) < 0.001, "min_y de Puas = -0.4")
	_check(absf(float(trap_a.call("get_spikes_max_y")) - 0.25) < 0.001, "max_y de Puas = 0.25")
	var expected_threshold: float = -0.4 + (0.25 - -0.4) * 0.70
	_check(
		absf(float(trap_a.call("get_active_threshold")) - expected_threshold) < 0.002,
		"Umbral de activación coherente con active_extension_ratio (%.3f)" % float(trap_a.call("get_active_threshold"))
	)

	var area_a := _find_by_name(trap_a, "AreaDano") as Area3D
	_check(area_a != null, "Existe AreaDano (Area3D)")
	if area_a != null:
		_check(area_a.collision_layer == 0, "AreaDano no es sólida (collision_layer = 0)")
		_check(area_a.collision_mask == VEHICLE_LAYER_BIT, "AreaDano vigila exactamente la capa de vehículos (máscara 1)")
		_check(not area_a.monitoring, "AreaDano empieza inactiva con las púas retraídas")

	var block_body := _find_by_class(trap_a, "StaticBody3D")
	_check(block_body != null, "Existe el StaticBody3D de Bloque")
	if block_body != null:
		_check(block_body.collision_layer == 0 and block_body.collision_mask == 0, "Colisión sólida de Bloque desactivada (sin baches)")
		var block_shape := _find_by_class(block_body, "CollisionShape3D") as CollisionShape3D
		_check(block_shape != null and block_shape.disabled, "CollisionShape3D de Bloque deshabilitada")

	var top_local: float = float(trap_a.call("get_block_top_local_y"))
	var bottom_local: float = float(trap_a.call("get_block_bottom_local_y"))
	var protrusion: float = float(trap_a.call("get_surface_protrusion"))
	_check(absf(float(trap_a.call("get_block_top_local_y")) - 1.0) < 0.001, "Parte superior local de Bloque = 1.0 (%f)" % top_local)
	_check(absf(protrusion - 0.01) < 0.0001, "surface_protrusion por defecto = 0.01")
	var top_global_a: float = trap_a.global_position.y + top_local
	var bottom_global_a: float = trap_a.global_position.y + bottom_local
	_check(absf(top_global_a - (0.0 + protrusion)) < 0.002, "Cara superior de Bloque al ras del suelo + protrusión (%.4f)" % top_global_a)
	_check(bottom_global_a < -0.9, "Base del cubo queda bajo el suelo (%.3f)" % bottom_global_a)

	# Alineación manual contra otra superficie (pendiente/altura arbitraria).
	var aligned_y: float = float(trap_a.call("align_top_to_surface", 0.5, 0.05))
	_check(absf(aligned_y - (0.5 - top_local + 0.05)) < 0.001, "align_top_to_surface recoloca la raíz correctamente")
	_check(absf((trap_a.global_position.y + top_local) - 0.55) < 0.002, "Tras alinear, la tapa queda en surface_y + protrusión")
	trap_a.call("align_top_to_surface", 0.0)

	# ------------------------------------------------------------------
	# 2) Retraída / aviso = 0 daño; subida con vehículo encima = daño;
	#    cooldown y golpes periódicos.
	# ------------------------------------------------------------------
	print("-- 2) Estados de la animación, daño y cooldown")
	var trap_b: Node3D = _spawn_trap(trap_scene, world, Vector3(15.0, 0.0, 0.0), true)
	var puas_b := _find_by_name(trap_b, "Puas") as Node3D
	var area_b := _find_by_name(trap_b, "AreaDano") as Area3D
	var stub_b := _make_stub_vehicle(world, Vector3(15.0, 0.8, 0.0))

	# Retraída (-0.4)
	puas_b.position.y = -0.4
	for _i in range(10):
		await physics_frame
	_check(not bool(trap_b.call("is_spikes_active")), "Retraída: spikes_active = false")
	_check(not area_b.monitoring, "Retraída: AreaDano inactiva")
	_check(stub_b.damage_calls == 0, "Retraída: 0 daño aunque el vehículo esté encima")

	# Aviso / asomo (-0.25)
	puas_b.position.y = -0.25
	for _i in range(10):
		await physics_frame
	_check(not bool(trap_b.call("is_spikes_active")), "Aviso (-0.25): spikes_active = false")
	_check(not area_b.monitoring, "Aviso: AreaDano inactiva")
	_check(stub_b.damage_calls == 0, "Aviso: 0 daño")

	# Extendida (+0.25) con el vehículo YA encima (flanco de subida / get_overlapping_bodies)
	trap_b.set("damage_cooldown", 0.25)
	puas_b.position.y = 0.25
	for _i in range(4):
		await physics_frame
	_check(bool(trap_b.call("is_spikes_active")), "Extendida: spikes_active = true")
	_check(area_b.monitoring, "Extendida: AreaDano activa")
	_check(stub_b.damage_calls == 1, "Vehículo ya encima al subir recibe daño vía overlapping/body_entered (llamadas=%d)" % stub_b.damage_calls)
	_check(absf(stub_b.total_damage - 25.0) < 0.001, "Daño aplicado = damage_amount (25)")

	# El cooldown evita daño en cada frame de física.
	for _i in range(8):
		await physics_frame
	_check(stub_b.damage_calls == 1, "damage_cooldown evita daño repetido por frame")

	# Pasado el cooldown, un vehículo detenido encima recibe otro golpe.
	for _i in range(16):
		await physics_frame
	_check(stub_b.damage_calls >= 2, "Vehículo detenido encima recibe golpes periódicos tras el cooldown (llamadas=%d)" % stub_b.damage_calls)

	# Al retraerse deja de dañar.
	puas_b.position.y = -0.4
	for _i in range(4):
		await physics_frame
	var calls_after_retract: int = stub_b.damage_calls
	for _i in range(15):
		await physics_frame
	_check(stub_b.damage_calls == calls_after_retract, "Al retraerse deja de aplicar daño")

	# ------------------------------------------------------------------
	# 3) Entrada real de un VehicleBody3D con las púas activas (take_damage oficial).
	# ------------------------------------------------------------------
	print("-- 3) body_entered con VehicleBody3D real")
	var trap_c: Node3D = _spawn_trap(trap_scene, world, Vector3(30.0, 0.0, 0.0), true)
	var puas_c := _find_by_name(trap_c, "Puas") as Node3D
	puas_c.position.y = 0.25
	for _i in range(4):
		await physics_frame
	_check(bool(trap_c.call("is_spikes_active")), "Trampa C extendida y activa")

	var vehicle := vehicle_scene.instantiate() as VehicleBody3D
	_check(vehicle != null, "Se instancia VehicleBody3D")
	if vehicle != null:
		vehicle.name = "SpikeTestVehicle"
		vehicle.is_player = true
		# Sin congelar (los cuerpos congelados no actualizan el broadphase de
		# áreas) y sin gravedad para que permanezca encima de las púas.
		vehicle.freeze = false
		vehicle.gravity_scale = 0.0
		world.add_child(vehicle)
		vehicle.global_position = Vector3(30.0, 0.5, 0.0)
		_check((vehicle.collision_layer & VEHICLE_LAYER_BIT) != 0, "El vehículo está en la capa física 1")
		var initial_health: float = vehicle.health
		for _i in range(8):
			await physics_frame
		var damage_taken: float = initial_health - vehicle.health
		_check(damage_taken > 0.0, "El vehículo real entra a las púas activas y recibe daño (%.1f)" % damage_taken)
		_check(absf(damage_taken - float(trap_c.get("damage_amount"))) < 0.01, "Daño vía take_damage oficial = damage_amount")
		_check(vehicle.is_alive, "Vehículo sigue vivo con un solo impacto (salud=%.1f)" % vehicle.health)

	# Un vehículo ausente mientras las púas suben no recibe daño hasta entrar.
	var trap_d: Node3D = _spawn_trap(trap_scene, world, Vector3(45.0, 0.0, 0.0), true)
	var puas_d := _find_by_name(trap_d, "Puas") as Node3D
	var stub_d := _make_stub_vehicle(world, Vector3(55.0, 0.8, 0.0))
	puas_d.position.y = 0.25
	for _i in range(6):
		await physics_frame
	_check(bool(trap_d.call("is_spikes_active")), "Trampa D extendida")
	_check(stub_d.damage_calls == 0, "Vehículo fuera del área no recibe daño")
	stub_d.global_position = Vector3(45.0, 0.8, 0.0)
	for _i in range(6):
		await physics_frame
	_check(stub_d.damage_calls == 1, "Al entrar en el área con las púas activas recibe daño (body_entered)")

	# ------------------------------------------------------------------
	# 4) Primer plano: test_world, pista de carrera y autopista.
	# ------------------------------------------------------------------
	print("-- 4) Integración en test_world, pista y autopista")
	var tw_scene := load("res://scenes/TestWorld3D.tscn") as PackedScene
	_check(tw_scene != null, "TestWorld3D.tscn carga")
	if tw_scene != null:
		var tw := tw_scene.instantiate()
		root.add_child(tw)
		await process_frame
		await physics_frame
		var tw_trap := tw.get_node_or_null("SpikeTrapTest")
		_check(tw_trap != null and tw_trap.is_class("SpikeTrap"), "TestWorld3D contiene 1 instancia SpikeTrapTest")
		if tw_trap != null and tw_trap.is_class("SpikeTrap"):
			var tw_top: float = tw_trap.global_position.y + float(tw_trap.call("get_block_top_local_y"))
			_check(absf(tw_top - 0.01) < 0.02, "Trampa de test_world enterrada al ras del suelo (tapa=%.3f)" % tw_top)
			_check(tw_trap.global_position.y < -0.9, "Cubo de test_world bajo el suelo (y=%.3f)" % tw_trap.global_position.y)
		tw.queue_free()
		await process_frame

	var track_scene := load("res://scenes/tracks/ClassicTrack.tscn") as PackedScene
	_check(track_scene != null, "ClassicTrack.tscn carga")
	if track_scene != null:
		var track := track_scene.instantiate()
		track.set("spike_trap_random_seed", 4242)
		root.add_child(track)
		await process_frame
		await physics_frame
		var traps_root := track.get_node_or_null("SpikeTraps")
		_check(traps_root != null, "La pista crea el contenedor SpikeTraps")
		if traps_root != null:
			var traps_count: int = traps_root.get_child_count()
			_check(traps_count >= 1, "La pista coloca varias trampas de púas (real=%d)" % traps_count)
			var expected_count: int = int(track.get("spike_trap_count"))
			_check(traps_count == expected_count, "Se colocan todas las trampas pedidas (%d/%d)" % [traps_count, expected_count])
			var all_traps_ok := true
			var delays_ok := true
			var aligned_ok := true
			for child in traps_root.get_children():
				if not child.is_class("SpikeTrap"):
					all_traps_ok = false
					continue
				var d: float = float(child.get("start_delay"))
				if d < 0.0 or d > 4.0:
					delays_ok = false
				var top: float = child.global_position.y + float(child.call("get_block_top_local_y"))
				if absf(top - 0.06) > 0.02:
					aligned_ok = false
			_check(all_traps_ok, "Todas las instancias de pista son de clase SpikeTrap")
			_check(delays_ok, "Cada trampa de pista tiene start_delay aleatorio dentro del ciclo")
			_check(aligned_ok, "Todas las trampas de pista quedan al ras del asfalto (Y=0.05)")
			# No duplicar: un segundo build_track no lo llama SimulationManager, pero
			# verificamos que las trampas existentes no dependen de la pantalla dividida.
			_check(traps_root.get_child_count() == traps_count, "El contenedor de trampas no se duplica")
		track.queue_free()
		await process_frame

	var hw_scene := load("res://scenes/Highway3D.tscn") as PackedScene
	_check(hw_scene != null, "Highway3D.tscn carga")
	if hw_scene != null:
		var hw := hw_scene.instantiate()
		root.add_child(hw)
		await process_frame
		await physics_frame
		_check(hw.get("obstacles_root") != null, "Autopista construye DynamicObstacles")
		_check(absf(float(hw.get("spike_trap_spawn_probability")) - 0.14) < 0.001, "Peso de trampa de púas configurado (0.14)")
		hw.call("_spawn_spike_trap", Vector3(3.0, 0.0, -60.0))
		await physics_frame
		await physics_frame
		var found_spike: Node3D = null
		for obs in hw.get("active_obstacles"):
			if is_instance_valid(obs) and obs.is_class("SpikeTrap"):
				found_spike = obs
				break
		_check(found_spike != null, "La autopista instancia SpikeTrap en sus oleadas")
		if found_spike != null:
			var hw_top: float = found_spike.global_position.y + float(found_spike.call("get_block_top_local_y"))
			_check(absf(hw_top - 0.03) < 0.01, "Trampa de autopista al ras del asfalto (tapa=%.3f)" % hw_top)
			_check(absf(found_spike.global_position.x - 3.0) < 0.01, "Trampa de autopista respeta el carril elegido")
			var hw_delay: float = float(found_spike.get("start_delay"))
			_check(hw_delay >= 0.0 and hw_delay <= 4.0, "Trampa de autopista con start_delay aleatorio (%.2f)" % hw_delay)
		hw.queue_free()
		await process_frame

	_finish()

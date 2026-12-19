extends SceneTree

# Verifica la colocación aleatoria de obstáculos existentes en la recta inicial/meta.

var all_ok := true


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  [OK] ", label)
	else:
		all_ok = false
		print("  [FAIL] ", label)


func _run() -> void:
	await process_frame
	print("TRACK_START_OBSTACLES_BEGIN")

	var track_a := await _spawn_track(777)
	_check(track_a != null, "ClassicTrack carga")
	if track_a == null:
		_finish()
		return

	var root_obstacles := track_a.get_node_or_null("StartStraightObstacles") as Node3D
	_check(root_obstacles != null, "La pista crea el contenedor StartStraightObstacles")
	var expected_count: int = int(track_a.get("start_straight_obstacle_count"))
	var real_count: int = root_obstacles.get_child_count() if root_obstacles != null else -1
	_check(real_count == expected_count, "Se colocan todos los obstáculos pedidos (%d/%d)" % [real_count, expected_count])

	var obstacles: Array[Node3D] = []
	if root_obstacles != null:
		for child in root_obstacles.get_children():
			if child is Node3D:
				obstacles.append(child as Node3D)

	var kinds_validas := {"barrera": true, "reductor": true, "turbo": true, "puas": true}
	var all_known_kinds := true
	var all_have_body := true
	var all_in_zone := true
	var all_on_track := true
	var grid_safe := true
	var fractions_ok := true
	var fractions: Array[float] = []
	var grid_transforms := track_a.get_starting_grid_transforms(10)
	var min_frac: float = float(track_a.get("start_straight_min_fraction"))
	var max_frac: float = float(track_a.get("start_straight_max_fraction"))
	for obstacle in obstacles:
		var kind: String = str(obstacle.get_meta("obstacle_kind", ""))
		if not kinds_validas.has(kind):
			all_known_kinds = false
		match kind:
			"barrera":
				if not (obstacle is StaticBody3D):
					all_have_body = false
			"reductor":
				if obstacle.get_node_or_null("Detector") == null:
					all_have_body = false
			"turbo":
				if obstacle.get_node_or_null("Area3D") == null or obstacle.get_node_or_null("VisualIntact") == null:
					all_have_body = false
			"puas":
				if not obstacle.has_method("is_spikes_active"):
					all_have_body = false
			_:
				all_have_body = false
		var frac: float = float(obstacle.get_meta("track_fraction", -1.0))
		if frac < min_frac - 0.001 or frac > max_frac + 0.001 or frac <= 0.0 or frac >= 1.0:
			all_in_zone = false
		if frac > 0.0:
			fractions.append(frac)
		else:
			fractions_ok = false
		var min_dist := INF
		for point in track_a.centerline_points:
			min_dist = minf(min_dist, Vector2(point.x - obstacle.position.x, point.z - obstacle.position.z).length())
		if min_dist > track_a.track_width * 0.5:
			all_on_track = false
		for grid_xf in grid_transforms:
			if Vector2(grid_xf.origin.x - obstacle.position.x, grid_xf.origin.z - obstacle.position.z).length() < 25.0:
				grid_safe = false
	_check(all_known_kinds, "Los obstáculos usan tipos existentes (barrera, reductor, turbo o púas)")
	_check(all_have_body, "Cada obstáculo conserva su cuerpo o área física original")
	_check(all_in_zone, "Todos los obstáculos quedan dentro de la recta inicial/meta configurada")
	_check(all_on_track, "Todos los obstáculos quedan dentro del ancho de pista")
	_check(fractions_ok, "Cada obstáculo guarda su fracción de pista")
	_check(grid_safe, "Los obstáculos no invaden la parrilla de salida")

	var avoid_ok := true
	var clearance: float = float(track_a.get("start_straight_obstacle_clearance")) - 0.02
	var avoid_positions: Array[Vector3] = []
	avoid_positions.append_array(_reserved_power_base_positions(track_a))
	for child in track_a.get_children():
		if child is Node3D and str(child.name).begins_with("TrackSpeedReducer"):
			avoid_positions.append((child as Node3D).position)
		if child is Node3D and child.name == "SpikeTraps":
			for trap in child.get_children():
				if trap is Node3D:
					avoid_positions.append((trap as Node3D).position)
	for obstacle in obstacles:
		for other in avoid_positions:
			if _horizontal_distance(obstacle.position, other) < clearance:
				avoid_ok = false
	for i in range(obstacles.size()):
		for j in range(i + 1, obstacles.size()):
			if _horizontal_distance(obstacles[i].position, obstacles[j].position) < clearance:
				avoid_ok = false
	_check(avoid_ok, "Los obstáculos evitan reductores, trampas, bases y solaparse entre sí")

	var track_b := await _spawn_track(777)
	_check(track_b != null, "Segunda pista con la misma semilla carga")
	if track_b != null:
		var root_b := track_b.get_node_or_null("StartStraightObstacles")
		var same := root_b != null and root_b.get_child_count() == obstacles.size()
		if same:
			for i in range(obstacles.size()):
				var other := root_b.get_child(i) as Node3D
				if other.position.distance_to(obstacles[i].position) > 0.001:
					same = false
				if str(other.get_meta("obstacle_kind", "")) != str(obstacles[i].get_meta("obstacle_kind", "")):
					same = false
		_check(same, "La semilla fija reproduce la misma colocación y tipos de obstáculos")
		track_b.queue_free()
		await process_frame

	var track_c := await _spawn_track(2026)
	_check(track_c != null, "Tercera pista con semilla distinta carga")
	if track_c != null:
		var root_c := track_c.get_node_or_null("StartStraightObstacles")
		var different := root_c != null and root_c.get_child_count() == obstacles.size()
		if different:
			var same_c := true
			for i in range(obstacles.size()):
				var other := root_c.get_child(i) as Node3D
				if other.position.distance_to(obstacles[i].position) > 0.001:
					same_c = false
			different = not same_c
		_check(different, "Una semilla distinta produce otra colocación aleatoria")
		track_c.queue_free()
		await process_frame

	var track_zero := await _spawn_track(777, 0)
	if track_zero != null:
		var root_zero := track_zero.get_node_or_null("StartStraightObstacles")
		_check(root_zero == null or root_zero.get_child_count() == 0, "start_straight_obstacle_count = 0 no genera obstáculos")
		track_zero.queue_free()
		await process_frame

	track_a.queue_free()
	await process_frame
	_finish()


func _spawn_track(seed_value: int, obstacle_count: int = -1) -> Track3D:
	var packed := load("res://scenes/tracks/ClassicTrack.tscn") as PackedScene
	var track := packed.instantiate() as Track3D
	track.set("spike_trap_random_seed", 4242)
	track.set("turbo_box_random_seed", 1357)
	track.set("start_straight_random_seed", seed_value)
	if obstacle_count >= 0:
		track.set("start_straight_obstacle_count", obstacle_count)
	root.add_child(track)
	await process_frame
	await physics_frame
	return track


func _reserved_power_base_positions(track: Track3D) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var total := track.centerline_points.size()
	if total < 20:
		return result
	for placement in Track3D.POWER_BASE_AVOID_PLACEMENTS:
		var idx := int(total * float(placement["frac"])) % total
		var curr: Vector3 = track.centerline_points[idx]
		var nxt: Vector3 = track.centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()
		result.append(curr + norm * float(placement["lane_offset"]))
	return result


func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _finish() -> void:
	print("TRACK_START_OBSTACLES_RESULT=", all_ok)
	print("TRACK_START_OBSTACLES_END")
	quit(0 if all_ok else 1)

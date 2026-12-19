extends SceneTree

# Verifica la colocación aleatoria de cajas de recarga de turbo en la pista de Copa.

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
	print("TRACK_TURBO_BOXES_BEGIN")

	var track_a := await _spawn_track(2468)
	_check(track_a != null, "ClassicTrack carga")
	if track_a == null:
		_finish()
		return

	var root_boxes := track_a.get_node_or_null("TurboBoxes") as Node3D
	_check(root_boxes != null, "La pista crea el contenedor TurboBoxes")
	var expected_count: int = int(track_a.get("turbo_box_count"))
	_check(root_boxes != null and root_boxes.get_child_count() == expected_count, "Se colocan todas las cajas pedidas (%d/%d)" % [root_boxes.get_child_count() if root_boxes != null else -1, expected_count])

	var boxes: Array[Node3D] = []
	if root_boxes != null:
		for child in root_boxes.get_children():
			if child is Node3D:
				boxes.append(child as Node3D)

	var all_valid_obstacles := true
	var all_on_track := true
	var all_grounded := true
	var fractions_ok := true
	var fractions: Array[float] = []
	for box in boxes:
		if box.get_node_or_null("Area3D") == null or box.get_node_or_null("VisualIntact") == null:
			all_valid_obstacles = false
		var min_dist := INF
		for point in track_a.centerline_points:
			min_dist = minf(min_dist, Vector2(point.x - box.position.x, point.z - box.position.z).length())
		if min_dist > track_a.track_width * 0.5:
			all_on_track = false
		if absf(box.position.y - 0.05) > 0.2:
			all_grounded = false
		var frac: float = float(box.get_meta("track_fraction", -1.0))
		if frac <= 0.0 or frac >= 1.0:
			fractions_ok = false
		fractions.append(frac)
	_check(all_valid_obstacles, "Cada caja de turbo es un obstáculo completo (Area3D y VisualIntact)")
	_check(all_on_track, "Todas las cajas quedan dentro del ancho de pista")
	_check(all_grounded, "Todas las cajas quedan apoyadas sobre el asfalto")
	_check(fractions_ok, "Cada caja guarda su fracción de pista")

	var separation_ok := true
	for i in range(fractions.size()):
		for j in range(i + 1, fractions.size()):
			var d: float = absf(fractions[i] - fractions[j]) * track_a.track_length
			if minf(d, track_a.track_length - d) < float(track_a.get("turbo_box_min_distance")) - 0.5:
				separation_ok = false
	_check(separation_ok, "Las cajas de turbo respetan la distancia mínima entre sí")

	var avoid_ok := true
	var clearance: float = float(track_a.get("turbo_box_obstacle_clearance")) - 0.02
	var obstacles: Array[Vector3] = []
	for child in track_a.get_children():
		if child is Node3D and str(child.name).begins_with("TrackSpeedReducer"):
			obstacles.append((child as Node3D).position)
		if child is Node3D and str(child.name).begins_with("OilPowerPickup"):
			obstacles.append((child as Node3D).position)
		if child is Node3D and child.name == "SpikeTraps":
			for trap in child.get_children():
				if trap is Node3D:
					obstacles.append((trap as Node3D).position)
		if child is Node3D and child.name == "StartStraightObstacles":
			for extra in child.get_children():
				if extra is Node3D:
					obstacles.append((extra as Node3D).position)
	for point in _reserved_power_base_positions(track_a):
		obstacles.append(point)
	for box in boxes:
		for other in obstacles:
			if _horizontal_distance(box.position, other) < clearance:
				avoid_ok = false
	for i in range(boxes.size()):
		for j in range(i + 1, boxes.size()):
			if _horizontal_distance(boxes[i].position, boxes[j].position) < clearance:
				avoid_ok = false
	_check(avoid_ok, "Las cajas de turbo evitan reductores, trampas, recogibles y bases de poderes")

	var track_b := await _spawn_track(2468)
	_check(track_b != null, "Segunda pista con la misma semilla carga")
	if track_b != null:
		var boxes_b := track_b.get_node_or_null("TurboBoxes")
		var same := boxes_b != null and boxes_b.get_child_count() == boxes.size()
		if same:
			for i in range(boxes.size()):
				var other := boxes_b.get_child(i) as Node3D
				if other.position.distance_to(boxes[i].position) > 0.001:
					same = false
		_check(same, "La semilla fija reproduce exactamente la misma colocación")
		track_b.queue_free()
		await process_frame

	var track_c := await _spawn_track(13579)
	_check(track_c != null, "Tercera pista con semilla distinta carga")
	if track_c != null:
		var boxes_c := track_c.get_node_or_null("TurboBoxes")
		var different := boxes_c != null and boxes_c.get_child_count() == boxes.size()
		if different:
			var same_c := true
			for i in range(boxes.size()):
				var other := boxes_c.get_child(i) as Node3D
				if other.position.distance_to(boxes[i].position) > 0.001:
					same_c = false
			different = not same_c
		_check(different, "Una semilla distinta produce otra colocación aleatoria")
		track_c.queue_free()
		await process_frame

	var track_zero := await _spawn_track(2468, 0)
	if track_zero != null:
		var root_zero := track_zero.get_node_or_null("TurboBoxes")
		_check(root_zero == null or root_zero.get_child_count() == 0, "turbo_box_count = 0 no genera cajas")
		track_zero.queue_free()
		await process_frame

	track_a.queue_free()
	await process_frame
	_finish()


func _spawn_track(seed_value: int, box_count: int = -1) -> Track3D:
	var packed := load("res://scenes/tracks/ClassicTrack.tscn") as PackedScene
	var track := packed.instantiate() as Track3D
	track.set("spike_trap_random_seed", 4242)
	track.set("start_straight_random_seed", 777)
	track.set("turbo_box_random_seed", seed_value)
	if box_count >= 0:
		track.set("turbo_box_count", box_count)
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
	print("TRACK_TURBO_BOXES_RESULT=", all_ok)
	print("TRACK_TURBO_BOXES_END")
	quit(0 if all_ok else 1)

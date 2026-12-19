extends SceneTree

# Verificación temporal del obstáculo destructible de turbo (TurboObstacle).

var stage := 0
var t := 0.0
var all_ok := true
var obstacle: Node
var car: RaceVehicle3D
var area: Area3D
var intact: Node3D
var destroyed: Node3D

func _check(cond: bool, label: String) -> void:
	if cond:
		print("  [OK] ", label)
	else:
		all_ok = false
		print("  [FAIL] ", label)

func _finish() -> void:
	print("TURBO_OBSTACLE_RESULT=", all_ok)
	print("TURBO_OBSTACLE_END")
	quit(0 if all_ok else 1)


func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, out)


func _mesh_bounds(root_node: Node3D) -> AABB:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	var has_point := false
	var min_v := Vector3.ZERO
	var max_v := Vector3.ZERO
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		var aabb := mesh_instance.mesh.get_aabb()
		if mesh_instance.mesh is BoxMesh:
			aabb = AABB(-aabb.size * 0.5, aabb.size)
		var relative := _relative_transform(mesh_instance, root_node)
		for i in range(8):
			var local_point: Vector3 = aabb.get_endpoint(i)
			var point: Vector3 = relative * local_point
			if not has_point:
				min_v = point
				max_v = point
				has_point = true
			else:
				min_v = min_v.min(point)
				max_v = max_v.max(point)
	return AABB(min_v, max_v - min_v) if has_point else AABB()


func _relative_transform(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != ancestor:
		if current is Node3D:
			xf = (current as Node3D).transform * xf
		current = current.get_parent()
	return xf


func _first_mesh_material(root_node: Node3D) -> StandardMaterial3D:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	for mesh_instance in meshes:
		if mesh_instance.mesh == null:
			continue
		for surface in range(mesh_instance.mesh.get_surface_count()):
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D:
				return material as StandardMaterial3D
	return null


func _color_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()

func _initialize() -> void:
	print("TURBO_OBSTACLE_BEGIN")

	var packed: PackedScene = load("res://scenes/obstacles/turbo_obstacle.tscn")
	_check(packed != null, "Escena turbo_obstacle.tscn carga")
	if packed == null:
		_finish()
		return

	obstacle = packed.instantiate()
	root.add_child(obstacle)
	_check(obstacle.get_script() != null, "Obstáculo con script GDScript asignado")
	_check(obstacle.has_method("_on_body_entered"), "Método _on_body_entered disponible")

	area = obstacle.get_node_or_null("Area3D") as Area3D
	intact = obstacle.get_node_or_null("VisualIntact") as Node3D
	destroyed = obstacle.get_node_or_null("VisualDestroyed") as Node3D
	_check(area != null, "Area3D presente")
	_check(intact != null and destroyed != null, "Visuales presentes")
	_check(intact.visible, "VisualIntact visible al iniciar")
	_check(not destroyed.visible, "VisualDestroyed oculto al iniciar")
	var intact_bounds := _mesh_bounds(intact)
	var destroyed_bounds := _mesh_bounds(destroyed)
	var intact_size: Vector3 = intact_bounds.size
	var destroyed_size: Vector3 = destroyed_bounds.size
	_check(intact_size.length() > 0.1, "La caja intacta tiene geometría medible")
	_check(destroyed_size.length() > 0.1, "La caja destruida tiene geometría medible")
	_check(
		absf(destroyed_size.x - intact_size.x) < 0.3
			and absf(destroyed_size.z - intact_size.z) < 0.3
			and absf(destroyed_size.y - intact_size.y) < 0.3,
		"La caja destruida conserva un tamaño similar a la intacta"
	)
	_check(
		destroyed_bounds.position.y > -0.05 and destroyed_bounds.end.y <= intact_bounds.end.y + 0.2,
		"La caja destruida se apoya sobre el suelo sin elevarse en exceso"
	)
	var intact_material := _first_mesh_material(intact)
	var destroyed_material := _first_mesh_material(destroyed)
	_check(intact_material != null and destroyed_material != null, "Ambas cajas tienen material visible")
	if intact_material != null and destroyed_material != null:
		_check(
			intact_material.albedo_texture != null
				and intact_material.albedo_texture == destroyed_material.albedo_texture,
			"La caja destruida usa la misma textura de madera que la intacta"
		)
		_check(
			_color_distance(intact_material.albedo_color, destroyed_material.albedo_color) < 0.15,
			"La caja destruida conserva el color de la madera intacta"
		)
	_check(is_equal_approx(float(obstacle.get("turbo_recharge_percent")), 25.0), "turbo_recharge_percent por defecto 25")
	_check(is_equal_approx(float(obstacle.get("destroy_disappear_delay")), 3.0), "destroy_disappear_delay por defecto 3")

	obstacle.set("turbo_recharge_percent", 40.0)
	obstacle.set("destroy_disappear_delay", 0.2)
	_check(is_equal_approx(float(obstacle.get("turbo_recharge_percent")), 40.0), "Propiedad turbo_recharge_percent editable")

	var car_packed: PackedScene = load("res://scenes/vehicle_body_3d.tscn")
	_check(car_packed != null, "vehicle_body_3d.tscn carga")
	if car_packed == null:
		_finish()
		return

	car = car_packed.instantiate() as RaceVehicle3D
	car.position = Vector3(50.0, 0.0, 0.0)
	root.add_child(car)
	car.is_player = true
	stage = 1

func _process(delta: float) -> bool:
	t += delta

	if stage == 1 and t > 0.1:
		stage = 2
		car.turbo = 30.0
		_check(car.has_method("recharge_turbo"), "El vehículo expone recharge_turbo para el choque")
		obstacle.call("_on_body_entered", car)
		_check(is_equal_approx(car.turbo, 70.0), "Turbo recargado +40 (30 -> 70)")
		_check(not intact.visible, "VisualIntact oculto tras choque")
		_check(destroyed.visible, "VisualDestroyed visible tras choque")

	elif stage == 2 and t > 0.2:
		stage = 3
		_check(not area.monitoring, "Detección desactivada tras choque")
		# Evitar doble activación.
		obstacle.call("_on_body_entered", car)
		_check(is_equal_approx(car.turbo, 70.0), "No se recarga dos veces")

	elif stage == 3 and t > 0.5:
		stage = 4
		_check(not is_instance_valid(obstacle), "Obstáculo desaparece tras el delay")
		_finish()

	return false

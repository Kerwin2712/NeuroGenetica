extends Node3D
class_name Track3D

@export var track_width: float = 22.0  # Ancho de pista para 4-5 carriles
@export var barrier_height: float = 2.2

# Trampas de púas: pool de escenas reutilizable (basta añadir aquí la variante
# de piedra u otra para que entren en el sorteo aleatorio sin tocar código).
const SPIKE_TRAP_SCENE_PATHS: Array[String] = [
	"res://scenes/Trampas/trampa_puas.tscn"
]
# Duración del ciclo de las púas (sólo para repartir el desfase inicial).
const SPIKE_TRAP_CYCLE_LENGTH: float = 4.0
# Fracciones de la pista ocupadas por reductores, bases de poderes y recogibles:
# las trampas de púas evitan acercarse para no solaparse.
const SPIKE_TRAP_AVOID_FRACTIONS: Array[float] = [
	0.12, 0.22, 0.30, 0.46, 0.49, 0.54, 0.68, 0.80, 0.86
]
@export_range(0, 20, 1) var spike_trap_count: int = 6
@export_range(10.0, 300.0, 1.0) var spike_trap_min_distance: float = 55.0
@export_range(0.0, 8.0, 0.1) var spike_trap_lateral_margin: float = 2.5
@export_range(0.0, 0.4, 0.01) var spike_trap_safe_zone_fraction: float = 0.08
@export_range(5.0, 100.0, 1.0) var spike_trap_obstacle_clearance: float = 16.0
@export var spike_trap_random_seed: int = 0 # 0 = semilla aleatoria en cada carrera

# Cajas de recarga de turbo: se reparten al azar por la pista de Copa.
const TURBO_BOX_SCENE_PATH: String = "res://scenes/obstacles/turbo_obstacle.tscn"
@export_range(0, 20, 1) var turbo_box_count: int = 4
@export_range(10.0, 300.0, 1.0) var turbo_box_min_distance: float = 55.0
@export_range(0.0, 8.0, 0.1) var turbo_box_lateral_margin: float = 2.5
@export_range(0.0, 0.4, 0.01) var turbo_box_safe_zone_fraction: float = 0.08
@export_range(5.0, 100.0, 1.0) var turbo_box_obstacle_clearance: float = 16.0
@export var turbo_box_random_seed: int = 0 # 0 = semilla aleatoria en cada carrera

# Obstáculos aleatorios en la recta inicial/meta: reutiliza obstáculos ya
# existentes en el juego. El nombre de metadata "obstacle_kind" los identifica.
const START_STRAIGHT_OBSTACLE_SCENE_PATHS: Array[String] = [
	"res://scenes/obstacles/barrera_concreto.tscn",
	"res://scenes/obstacles/reductor_velocidad.tscn",
	"res://scenes/obstacles/turbo_obstacle.tscn",
	"res://scenes/Trampas/trampa_puas.tscn"
]
@export_range(0, 20, 1) var start_straight_obstacle_count: int = 5
@export_range(0.01, 0.4, 0.01) var start_straight_min_fraction: float = 0.04
@export_range(0.05, 0.6, 0.01) var start_straight_max_fraction: float = 0.19
@export_range(0.0, 8.0, 0.1) var start_straight_lateral_margin: float = 2.5
@export_range(5.0, 100.0, 1.0) var start_straight_obstacle_clearance: float = 14.0
@export var start_straight_random_seed: int = 0 # 0 = semilla aleatoria en cada carrera

## Copia de los puntos donde SimulationManager3D coloca las bases de poderes.
## Se usan sólo para que los obstáculos aleatorios no se superpongan con ellas.
const POWER_BASE_AVOID_PLACEMENTS: Array[Dictionary] = [
	{"frac": 0.12, "lane_offset": -4.5},
	{"frac": 0.30, "lane_offset": 4.5},
	{"frac": 0.49, "lane_offset": -3.0},
	{"frac": 0.68, "lane_offset": 3.0},
	{"frac": 0.86, "lane_offset": -5.0}
]

const PROGRESO_POR_VUELTA: float = 8000.0
const MARGEN_LATERAL_PUERTA: float = 1.0

var centerline_points: Array[Vector3] = []
var checkpoints: Array[Vector3] = []
## Dirección de avance de la pista en cada checkpoint (horizontal y normalizada).
var checkpoint_tangents: Array[Vector3] = []
## Longitud horizontal aproximada de la línea central, usada para convertir progreso en metros.
var track_length: float = 0.0
var road_mesh_instance: MeshInstance3D
var barrier_inner_instance: MeshInstance3D
var barrier_outer_instance: MeshInstance3D
var static_body_walls: StaticBody3D

# Estructura de Datos Avanzada: Árbol de Partición Espacial 3D (SpatialTree3D)
# Optimiza la localización en pista y consultas espaciales en O(log N)
var spatial_tree: SpatialTree3D = null
var debug_tree_mesh_instance: MeshInstance3D = null
var spike_traps_root: Node3D = null
var turbo_boxes_root: Node3D = null
var turbo_box_fractions: Array[float] = []
var start_straight_obstacles_root: Node3D = null
var start_straight_obstacle_fractions: Array[float] = []
var _obstacle_positions: Array[Vector3] = []

func _ready():
	build_track()

func build_track():
	var raw_2d = [
		Vector2(240, 465), Vector2(380, 465), Vector2(520, 465), Vector2(660, 465),
		Vector2(780, 450), Vector2(860, 400), Vector2(890, 310), Vector2(860, 210),
		Vector2(790, 140), Vector2(700, 100), Vector2(610, 110), Vector2(540, 160),
		Vector2(470, 190), Vector2(400, 160), Vector2(340, 110), Vector2(260, 80),
		Vector2(170, 80),  Vector2(100, 130), Vector2(85, 210),  Vector2(110, 280),
		Vector2(140, 340), Vector2(155, 405), Vector2(195, 455)
	]

	# Escalar y centrar a coordenadas 3D
	var base_3d: Array[Vector3] = []
	var scale_factor = 0.65
	for p in raw_2d:
		var x = (p.x - 480.0) * scale_factor
		var z = (p.y - 270.0) * scale_factor
		base_3d.append(Vector3(x, 0.05, z))

	# Suavizado Catmull-Rom para obtener un trazado continuo
	centerline_points.clear()
	var n = base_3d.size()
	var subdivisions = 6

	for i in range(n):
		var p0 = base_3d[(i + n - 1) % n]
		var p1 = base_3d[i]
		var p2 = base_3d[(i + 1) % n]
		var p3 = base_3d[(i + 2) % n]

		for s in range(subdivisions):
			var t = float(s) / float(subdivisions)
			centerline_points.append(catmull_rom_3d(p0, p1, p2, p3, t))

	# Guardar checkpoints: uno por cada punto de control (cada 6 puntos suavizados)
	checkpoints.clear()
	checkpoint_tangents.clear()
	var total_puntos := centerline_points.size()
	for i in range(0, total_puntos, 6):
		checkpoints.append(centerline_points[i])
		var previo := centerline_points[(i - 1 + total_puntos) % total_puntos]
		var siguiente := centerline_points[(i + 1) % total_puntos]
		var tangente := siguiente - previo
		tangente.y = 0.0
		if tangente.length_squared() < 0.000001:
			tangente = centerline_points[(i + 1) % total_puntos] - centerline_points[i]
			tangente.y = 0.0
		checkpoint_tangents.append(tangente.normalized() if tangente.length_squared() > 0.000001 else Vector3.FORWARD)

	# Longitud horizontal de la línea central (distancia acumulada por segmentos)
	track_length = 0.0
	for i in range(total_puntos):
		var actual := centerline_points[i]
		var siguiente := centerline_points[(i + 1) % total_puntos]
		track_length += Vector2(siguiente.x - actual.x, siguiente.z - actual.z).length()

	# Construir mallas 3D
	generate_road_mesh()
	generate_barriers_and_collisions()
	generate_lane_markings()
	generate_start_finish_line()
	_obstacle_positions.clear()
	place_track_obstacles()
	place_spike_traps()
	place_start_straight_obstacles()
	place_turbo_boxes()

	# Construir Árbol de Partición Espacial 3D (SpatialTree3D) para consultas O(log N)
	build_spatial_tree()

func place_track_obstacles():
	# Colocar reductores de velocidad de Rafael alineados exactamente sobre el asfalto
	var reducer_scene: PackedScene = load("res://scenes/obstacles/reductor_velocidad.tscn")
	if reducer_scene == null or centerline_points.size() < 20:
		return

	# 3 reductores en tramos estratégicos (recta derecha, zona superior y recta izquierda)
	var placements := [
		{"frac": 0.22, "lane_offset": -3.5},
		{"frac": 0.54, "lane_offset": 3.5},
		{"frac": 0.80, "lane_offset": -2.5}
	]
	var total := centerline_points.size()
	for i in range(placements.size()):
		var idx := int(total * float(placements[i]["frac"])) % total
		var curr := centerline_points[idx]
		var nxt := centerline_points[(idx + 1) % total]
		var dir := (nxt - curr).normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()

		var reducer := reducer_scene.instantiate() as Node3D
		reducer.name = "TrackSpeedReducer_%d" % (i + 1)
		add_child(reducer)
		reducer.position = curr + norm * float(placements[i]["lane_offset"]) + Vector3(0.0, 0.08, 0.0)
		reducer.basis = Basis(norm, Vector3.UP, -dir)
		reducer.scale = Vector3(2.4, 1.0, 1.4)
		_obstacle_positions.append(reducer.position)

## Coloca varias trampas de púas aleatorias a lo largo de la pista, respetando
## el ancho útil, la zona segura de salida/meta, la distancia mínima entre
## trampas y la separación respecto a reductores, bases y recogibles.
func place_spike_traps() -> void:
	if centerline_points.size() < 20 or spike_trap_count <= 0:
		return

	var scenes: Array[PackedScene] = []
	for path in SPIKE_TRAP_SCENE_PATHS:
		var scene := load(path) as PackedScene
		if scene != null:
			scenes.append(scene)
	if scenes.is_empty():
		push_error("Track3D: no se pudo cargar ninguna escena de trampa de púas.")
		return

	spike_traps_root = Node3D.new()
	spike_traps_root.name = "SpikeTraps"
	add_child(spike_traps_root)

	var rng := RandomNumberGenerator.new()
	if spike_trap_random_seed != 0:
		rng.seed = spike_trap_random_seed
	else:
		rng.randomize()

	var total := centerline_points.size()
	# Longitud acumulada por punto para muestrear por distancia real de pista.
	var cumulative: Array[float] = []
	var acc := 0.0
	for i in range(total):
		var a: Vector3 = centerline_points[i]
		var b: Vector3 = centerline_points[(i + 1) % total]
		acc += Vector2(b.x - a.x, b.z - a.z).length()
		cumulative.append(acc)
	var total_len := acc
	if total_len < 1.0:
		return

	var safe := clampf(spike_trap_safe_zone_fraction, 0.0, 0.4)
	var max_offset := maxf(track_width * 0.5 - spike_trap_lateral_margin - 1.0, 0.0)
	var placed_fractions: Array[float] = []
	var attempts := 0
	var max_attempts := spike_trap_count * 80

	while placed_fractions.size() < spike_trap_count and attempts < max_attempts:
		attempts += 1
		var frac := rng.randf_range(safe, 1.0 - safe)
		if not _spike_trap_frac_is_valid(frac, placed_fractions, total_len):
			continue

		var target_len := frac * total_len
		var idx := 0
		for i in range(total):
			if cumulative[i] >= target_len:
				idx = i
				break
		var curr: Vector3 = centerline_points[idx]
		var nxt: Vector3 = centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()
		var offset := rng.randf_range(-max_offset, max_offset)

		var scene := scenes[rng.randi_range(0, scenes.size() - 1)]
		var trap := scene.instantiate() as Node3D
		if trap == null:
			continue
		trap.name = "SpikeTrap_%d" % (placed_fractions.size() + 1)
		# Desfase aleatorio dentro del ciclo para que no salgan todas a la vez.
		trap.set("start_delay", rng.randf_range(0.0, SPIKE_TRAP_CYCLE_LENGTH))
		var surface_y := curr.y
		var pos := Vector3(curr.x + norm.x * offset, surface_y, curr.z + norm.z * offset)
		# Se orienta como la pista antes de entrar al árbol para que la
		# alineación automática use la Y real del asfalto del tramo.
		trap.transform = Transform3D(Basis(norm, Vector3.UP, -dir), pos)
		spike_traps_root.add_child(trap)
		if trap.has_method("align_top_to_surface"):
			trap.call("align_top_to_surface", surface_y)
		placed_fractions.append(frac)
		_obstacle_positions.append(pos)

## Reparte obstáculos ya existentes (barreras, reductores, cajas de turbo y
## trampas de púas) de forma aleatoria en la recta inicial/meta, sin invadir
## la parrilla de salida ni solaparse con el resto de elementos de la pista.
func place_start_straight_obstacles() -> void:
	start_straight_obstacle_fractions.clear()
	if centerline_points.size() < 20 or start_straight_obstacle_count <= 0:
		return

	var scenes: Array[PackedScene] = []
	var scene_paths: Array[String] = []
	for path in START_STRAIGHT_OBSTACLE_SCENE_PATHS:
		var scene := load(path) as PackedScene
		if scene != null:
			scenes.append(scene)
			scene_paths.append(path)
	if scenes.is_empty():
		push_error("Track3D: no se pudo cargar ninguna escena para la recta inicial.")
		return

	start_straight_obstacles_root = Node3D.new()
	start_straight_obstacles_root.name = "StartStraightObstacles"
	add_child(start_straight_obstacles_root)

	var rng := RandomNumberGenerator.new()
	if start_straight_random_seed != 0:
		rng.seed = start_straight_random_seed
	else:
		rng.randomize()

	var total := centerline_points.size()
	var cumulative: Array[float] = []
	var acc := 0.0
	for i in range(total):
		var a: Vector3 = centerline_points[i]
		var b: Vector3 = centerline_points[(i + 1) % total]
		acc += Vector2(b.x - a.x, b.z - a.z).length()
		cumulative.append(acc)
	var total_len := acc
	if total_len < 1.0:
		return

	var min_frac := clampf(minf(start_straight_min_fraction, start_straight_max_fraction), 0.0, 1.0)
	var max_frac := clampf(maxf(start_straight_min_fraction, start_straight_max_fraction), 0.0, 1.0)
	var max_offset := maxf(track_width * 0.5 - start_straight_lateral_margin - 1.0, 0.0)
	var avoid_positions := _get_power_base_reserved_positions()
	var placed_positions: Array[Vector3] = []
	var attempts := 0
	var max_attempts := start_straight_obstacle_count * 100

	while start_straight_obstacle_fractions.size() < start_straight_obstacle_count and attempts < max_attempts:
		attempts += 1
		var frac := rng.randf_range(min_frac, max_frac)
		var target_len := frac * total_len
		var idx := 0
		for i in range(total):
			if cumulative[i] >= target_len:
				idx = i
				break
		var curr: Vector3 = centerline_points[idx]
		var nxt: Vector3 = centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()
		var offset := rng.randf_range(-max_offset, max_offset)
		var pos := Vector3(curr.x + norm.x * offset, curr.y, curr.z + norm.z * offset)

		if not _is_position_clear(pos, start_straight_obstacle_clearance, avoid_positions):
			continue
		var too_close := false
		for placed_pos in placed_positions:
			if _horizontal_distance(pos, placed_pos) < start_straight_obstacle_clearance:
				too_close = true
				break
		if too_close:
			continue

		var pick := rng.randi_range(0, scenes.size() - 1)
		var scene_path := scene_paths[pick]
		var obstacle := scenes[pick].instantiate() as Node3D
		if obstacle == null:
			continue
		obstacle.name = "StartObstacle_%d" % (start_straight_obstacle_fractions.size() + 1)
		obstacle.set_meta("track_fraction", frac)
		var kind := "barrera"
		if scene_path.contains("reductor_velocidad"):
			kind = "reductor"
			obstacle.position = pos + Vector3(0.0, 0.08, 0.0)
			obstacle.basis = Basis(norm, Vector3.UP, -dir)
			obstacle.scale = Vector3(2.4, 1.0, 1.4)
		elif scene_path.contains("turbo_obstacle"):
			kind = "turbo"
			obstacle.transform = Transform3D(Basis(norm, Vector3.UP, -dir), pos)
		elif scene_path.contains("trampa_puas"):
			kind = "puas"
			obstacle.transform = Transform3D(Basis(norm, Vector3.UP, -dir), pos)
			obstacle.set("start_delay", rng.randf_range(0.0, SPIKE_TRAP_CYCLE_LENGTH))
		else:
			obstacle.transform = Transform3D(Basis(norm, Vector3.UP, -dir), pos)
		obstacle.set_meta("obstacle_kind", kind)
		start_straight_obstacles_root.add_child(obstacle)
		if kind == "puas" and obstacle.has_method("align_top_to_surface"):
			obstacle.call("align_top_to_surface", curr.y)
		start_straight_obstacle_fractions.append(frac)
		placed_positions.append(pos)
		_obstacle_positions.append(pos)

## Coloca cajas de recarga de turbo aleatorias a lo largo de la pista,
## respetando el ancho útil, la zona segura de salida/meta, la distancia
## mínima entre cajas y la separación respecto al resto de obstáculos y bases.
func place_turbo_boxes() -> void:
	turbo_box_fractions.clear()
	if centerline_points.size() < 20 or turbo_box_count <= 0:
		return

	var scene := load(TURBO_BOX_SCENE_PATH) as PackedScene
	if scene == null:
		push_error("Track3D: no se pudo cargar la escena de caja de turbo: " + TURBO_BOX_SCENE_PATH)
		return

	turbo_boxes_root = Node3D.new()
	turbo_boxes_root.name = "TurboBoxes"
	add_child(turbo_boxes_root)

	var rng := RandomNumberGenerator.new()
	if turbo_box_random_seed != 0:
		rng.seed = turbo_box_random_seed
	else:
		rng.randomize()

	var total := centerline_points.size()
	var cumulative: Array[float] = []
	var acc := 0.0
	for i in range(total):
		var a: Vector3 = centerline_points[i]
		var b: Vector3 = centerline_points[(i + 1) % total]
		acc += Vector2(b.x - a.x, b.z - a.z).length()
		cumulative.append(acc)
	var total_len := acc
	if total_len < 1.0:
		return

	var safe := clampf(turbo_box_safe_zone_fraction, 0.0, 0.4)
	var max_offset := maxf(track_width * 0.5 - turbo_box_lateral_margin - 1.0, 0.0)
	var avoid_positions := _get_power_base_reserved_positions()
	var placed_positions: Array[Vector3] = []
	var attempts := 0
	var max_attempts := turbo_box_count * 80

	while turbo_box_fractions.size() < turbo_box_count and attempts < max_attempts:
		attempts += 1
		var frac := rng.randf_range(safe, 1.0 - safe)
		if not _turbo_box_frac_is_valid(frac, total_len):
			continue

		var target_len := frac * total_len
		var idx := 0
		for i in range(total):
			if cumulative[i] >= target_len:
				idx = i
				break
		var curr: Vector3 = centerline_points[idx]
		var nxt: Vector3 = centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()
		var offset := rng.randf_range(-max_offset, max_offset)
		var pos := Vector3(curr.x + norm.x * offset, curr.y, curr.z + norm.z * offset)

		if not _is_position_clear(pos, turbo_box_obstacle_clearance, avoid_positions):
			continue
		var too_close := false
		for placed_pos in placed_positions:
			if _horizontal_distance(pos, placed_pos) < turbo_box_obstacle_clearance:
				too_close = true
				break
		if too_close:
			continue

		var box := scene.instantiate() as Node3D
		if box == null:
			continue
		box.name = "TurboBox_%d" % (turbo_box_fractions.size() + 1)
		box.set_meta("track_fraction", frac)
		box.transform = Transform3D(Basis(norm, Vector3.UP, -dir), pos)
		turbo_boxes_root.add_child(box)
		turbo_box_fractions.append(frac)
		placed_positions.append(pos)
		_obstacle_positions.append(pos)

func _turbo_box_frac_is_valid(frac: float, total_len: float) -> bool:
	for other in turbo_box_fractions:
		var d := absf(frac - other) * total_len
		if minf(d, total_len - d) < turbo_box_min_distance:
			return false
	return true

func _get_power_base_reserved_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	var total := centerline_points.size()
	if total < 20:
		return positions
	for placement in POWER_BASE_AVOID_PLACEMENTS:
		var idx := int(total * float(placement["frac"])) % total
		var curr: Vector3 = centerline_points[idx]
		var nxt: Vector3 = centerline_points[(idx + 1) % total]
		var dir := nxt - curr
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			continue
		dir = dir.normalized()
		var norm := Vector3(-dir.z, 0.0, dir.x).normalized()
		positions.append(curr + norm * float(placement["lane_offset"]))
	return positions

func _is_position_clear(pos: Vector3, clearance: float, extra_positions: Array[Vector3] = []) -> bool:
	for other in _obstacle_positions:
		if _horizontal_distance(pos, other) < clearance:
			return false
	for other in extra_positions:
		if _horizontal_distance(pos, other) < clearance:
			return false
	return true

func _horizontal_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _spike_trap_frac_is_valid(frac: float, placed: Array[float], total_len: float) -> bool:
	for other in placed:
		var d := absf(frac - other) * total_len
		if minf(d, total_len - d) < spike_trap_min_distance:
			return false
	for avoid_frac in SPIKE_TRAP_AVOID_FRACTIONS:
		var d := absf(frac - avoid_frac) * total_len
		if minf(d, total_len - d) < spike_trap_obstacle_clearance:
			return false
	return true

func build_spatial_tree():
	var min_v = Vector3(INF, -5, INF)
	var max_v = Vector3(-INF, 20, -INF)
	for p in centerline_points:
		min_v.x = min(min_v.x, p.x - track_width)
		min_v.z = min(min_v.z, p.z - track_width)
		max_v.x = max(max_v.x, p.x + track_width)
		max_v.z = max(max_v.z, p.z + track_width)

	var size = max_v - min_v
	var bounds = AABB(min_v, size)
	spatial_tree = SpatialTree3D.new(bounds, 4, 6)
	for pt in centerline_points:
		spatial_tree.insert(pt)

	# Generar visualización 3D de las divisiones de la pista (SpatialTree3D)
	var debug_mesh = spatial_tree.generate_debug_wireframe_mesh()
	debug_tree_mesh_instance = MeshInstance3D.new()
	debug_tree_mesh_instance.mesh = debug_mesh
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	debug_tree_mesh_instance.material_override = mat
	debug_tree_mesh_instance.visible = false
	add_child(debug_tree_mesh_instance)

func toggle_spatial_tree_debug() -> bool:
	if debug_tree_mesh_instance:
		debug_tree_mesh_instance.visible = not debug_tree_mesh_instance.visible
		return debug_tree_mesh_instance.visible
	return false

func generate_road_mesh():
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var half_w = track_width * 0.5
	var total = centerline_points.size()

	var asphalt_mat = StandardMaterial3D.new()
	asphalt_mat.albedo_color = Color(0.18, 0.19, 0.22)
	asphalt_mat.roughness = 0.85
	asphalt_mat.metallic = 0.1

	for i in range(total):
		var curr = centerline_points[i]
		var nxt = centerline_points[(i + 1) % total]
		var dir = (nxt - curr).normalized()
		var norm = Vector3(-dir.z, 0, dir.x).normalized()

		var curr_left = curr - norm * half_w
		var curr_right = curr + norm * half_w

		var next_curr = centerline_points[(i + 1) % total]
		var next_nxt = centerline_points[(i + 2) % total]
		var next_dir = (next_nxt - next_curr).normalized()
		var next_norm = Vector3(-next_dir.z, 0, next_dir.x).normalized()

		var nxt_left = next_curr - next_norm * half_w
		var nxt_right = next_curr + next_norm * half_w

		# Triángulo 1
		st.set_normal(Vector3.UP)
		st.add_vertex(curr_left)
		st.set_normal(Vector3.UP)
		st.add_vertex(nxt_left)
		st.set_normal(Vector3.UP)
		st.add_vertex(curr_right)

		# Triángulo 2
		st.set_normal(Vector3.UP)
		st.add_vertex(curr_right)
		st.set_normal(Vector3.UP)
		st.add_vertex(nxt_left)
		st.set_normal(Vector3.UP)
		st.add_vertex(nxt_right)

	var road_mesh = st.commit()
	road_mesh_instance = MeshInstance3D.new()
	road_mesh_instance.mesh = road_mesh
	road_mesh_instance.material_override = asphalt_mat
	road_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road_mesh_instance)

func generate_barriers_and_collisions():
	static_body_walls = StaticBody3D.new()
	static_body_walls.collision_layer = 2 # Capa 2: Muros / Límites
	static_body_walls.collision_mask = 1  # Colisiona con autos
	add_child(static_body_walls)

	# Suelo físico continuo sólido a Y=0 para evitar caídas bajo la pista
	var floor_col = CollisionShape3D.new()
	var floor_box = BoxShape3D.new()
	floor_box.size = Vector3(1800.0, 1.0, 1600.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0, -0.5, 0)
	static_body_walls.add_child(floor_col)


	var half_w = track_width * 0.5
	var total = centerline_points.size()

	var curb_mat = StandardMaterial3D.new()
	curb_mat.albedo_color = Color(0.85, 0.2, 0.2)
	curb_mat.roughness = 0.5
	# Las barreras se recorren desde ambos lados de la pista. Godot descarta
	# por defecto la cara trasera según el sentido de los triángulos, por lo que
	# puede hacer desaparecer la cara interior cuando cambia el punto de vista.
	curb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	# Muros interiores y exteriores
	for is_outer in [false, true]:
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		for i in range(total):
			var curr = centerline_points[i]
			var nxt = centerline_points[(i + 1) % total]
			var dir = (nxt - curr).normalized()
			var norm = Vector3(-dir.z, 0, dir.x).normalized()
			var offset = (half_w) * (1.0 if is_outer else -1.0)

			var p1 = curr + norm * offset
			var p2 = nxt + norm * offset
			var p1_top = p1 + Vector3(0, barrier_height, 0)
			var p2_top = p2 + Vector3(0, barrier_height, 0)

			# Cara vertical del muro
			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p1)
			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p1_top)
			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p2)

			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p2)
			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p1_top)
			st.set_normal(-norm if is_outer else norm)
			st.add_vertex(p2_top)

			# Crear colisión física directa reforzada para cada segmento
			var col_shape = CollisionShape3D.new()
			var box = BoxShape3D.new()
			var seg_len = (p2 - p1).length()
			box.size = Vector3(1.2, barrier_height, seg_len * 1.08)
			col_shape.shape = box
			static_body_walls.add_child(col_shape)
			col_shape.global_position = (p1 + p2) * 0.5 + Vector3(0, barrier_height * 0.5, 0)
			if seg_len > 0.01:
				col_shape.look_at(col_shape.global_position + dir, Vector3.UP)



		var barrier_mesh = st.commit()
		var mesh_inst = MeshInstance3D.new()
		mesh_inst.mesh = barrier_mesh
		mesh_inst.material_override = curb_mat
		add_child(mesh_inst)

func generate_lane_markings():
	# Generar líneas divisorias discontinuas para 4 carriles (3 líneas interiores)
	var lane_offsets = [-5.5, 0.0, 5.5]
	var stripe_mat = StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.8)
	stripe_mat.roughness = 0.4

	var total = centerline_points.size()

	for offset in lane_offsets:
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

		for i in range(0, total, 2): # Discontinua (1 tramo sí, 1 no)
			var curr = centerline_points[i]
			var nxt = centerline_points[(i + 1) % total]
			var dir = (nxt - curr).normalized()
			var norm = Vector3(-dir.z, 0, dir.x).normalized()

			var p1 = curr + norm * offset + Vector3(0, 0.08, 0)
			var p2 = nxt + norm * offset + Vector3(0, 0.08, 0)
			var w = 0.18

			st.set_normal(Vector3.UP)
			st.add_vertex(p1 - norm * w)
			st.set_normal(Vector3.UP)
			st.add_vertex(p2 - norm * w)
			st.set_normal(Vector3.UP)
			st.add_vertex(p1 + norm * w)

			st.set_normal(Vector3.UP)
			st.add_vertex(p1 + norm * w)
			st.set_normal(Vector3.UP)
			st.add_vertex(p2 - norm * w)
			st.set_normal(Vector3.UP)
			st.add_vertex(p2 + norm * w)

		var stripes_mesh = st.commit()
		var inst = MeshInstance3D.new()
		inst.mesh = stripes_mesh
		inst.material_override = stripe_mat
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inst)

func generate_start_finish_line():
	# Línea de meta a cuadros
	var start_idx = 0
	var curr = centerline_points[start_idx]
	var nxt = centerline_points[(start_idx + 1) % centerline_points.size()]
	var dir = (nxt - curr).normalized()
	var norm = Vector3(-dir.z, 0, dir.x).normalized()

	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var start_mat = StandardMaterial3D.new()
	start_mat.albedo_color = Color(1.0, 0.85, 0.2)
	start_mat.emission_enabled = true
	start_mat.emission = Color(1.0, 0.85, 0.2)
	start_mat.emission_energy_multiplier = 0.6

	var p1 = curr - norm * (track_width * 0.5) + Vector3(0, 0.1, 0)
	var p2 = curr + norm * (track_width * 0.5) + Vector3(0, 0.1, 0)
	var line_thickness = 1.6

	st.set_normal(Vector3.UP)
	st.add_vertex(p1)
	st.set_normal(Vector3.UP)
	st.add_vertex(p1 + dir * line_thickness)
	st.set_normal(Vector3.UP)
	st.add_vertex(p2)

	st.set_normal(Vector3.UP)
	st.add_vertex(p2)
	st.set_normal(Vector3.UP)
	st.add_vertex(p1 + dir * line_thickness)
	st.set_normal(Vector3.UP)
	st.add_vertex(p2 + dir * line_thickness)

	var finish_mesh = st.commit()
	var inst = MeshInstance3D.new()
	inst.mesh = finish_mesh
	inst.material_override = start_mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)

# Obtener posiciones de la parrilla de salida en 4 carriles (Grid de largada)
func get_starting_grid_transforms(car_count: int) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	var start_idx = 0
	var curr = centerline_points[start_idx]
	var nxt = centerline_points[(start_idx + 1) % centerline_points.size()]
	var forward_dir = (nxt - curr).normalized()
	var normal = Vector3(-forward_dir.z, 0, forward_dir.x).normalized()

	# 4 carriles distribuidos en la pista
	var lane_offsets = [-7.5, -2.5, 2.5, 7.5]
	var row_spacing = 7.5 # Distancia entre filas hacia atrás

	for i in range(car_count):
		var lane_idx = i % 4
		var row_idx := i >> 2

		var lane_offset = lane_offsets[lane_idx]
		# Escalonamiento estilo F1 para mayor realismo
		var stagger = (lane_idx % 2) * 2.0
		var pos = curr + (normal * lane_offset) - (forward_dir * (row_idx * row_spacing + stagger))
		pos.y = 0.25

		var t = Transform3D()
		# Orientar auto hacia adelante de la pista
		var basis_z = -forward_dir
		var basis_x = normal
		var basis_y = Vector3.UP
		t.basis = Basis(basis_x, basis_y, basis_z)
		t.origin = pos
		transforms.append(t)

	return transforms

# Comprueba si el segmento desde→hasta cruza la puerta del checkpoint en sentido
# de avance de la pista y dentro del ancho de la calzada.
func checkpoint_crossed(desde: Vector3, hasta: Vector3, idx: int) -> bool:
	if idx < 0 or idx >= checkpoints.size() or idx >= checkpoint_tangents.size():
		return false

	var cp: Vector3 = checkpoints[idx]
	var tangente: Vector3 = checkpoint_tangents[idx]
	var normal := Vector3(-tangente.z, 0.0, tangente.x)

	# Distancia firmada al plano de la puerta.
	var d0 := (desde - cp).dot(tangente)
	var d1 := (hasta - cp).dot(tangente)

	# Sólo cuenta el cruce de atrás hacia adelante.
	if d0 >= 0.0 or d1 < 0.0:
		return false

	var t := d0 / (d0 - d1)
	var cruce := desde.lerp(hasta, t)
	var lateral := absf((cruce - cp).dot(normal))
	return lateral <= track_width * 0.5 + MARGEN_LATERAL_PUERTA


# Fracción 0..1 recorrida entre el checkpoint indicado y el siguiente.
func get_checkpoint_fraction(pos: Vector3, checkpoint_idx: int) -> float:
	if checkpoint_idx < 0 or checkpoint_idx >= checkpoints.size():
		return 0.0
	var actual: Vector3 = checkpoints[checkpoint_idx]
	var siguiente: Vector3 = checkpoints[(checkpoint_idx + 1) % checkpoints.size()]
	var dx := siguiente.x - actual.x
	var dz := siguiente.z - actual.z
	var longitud_sq := dx * dx + dz * dz
	if longitud_sq < 0.000001:
		return 0.0
	return clampf(((pos.x - actual.x) * dx + (pos.z - actual.z) * dz) / longitud_sq, 0.0, 1.0)


# Puntuación compartida de progreso para fitness de copa y entrenamiento.
static func puntuacion_progreso(progreso: float) -> float:
	return maxf(progreso, 0.0) * PROGRESO_POR_VUELTA


# Comprobar si una posición 3D está dentro del asfalto de la pista
# Optimizado con Árbol de Partición Espacial 3D (SpatialTree3D) en O(log N)
func is_on_track(pos: Vector3) -> bool:
	if spatial_tree != null:
		return spatial_tree.is_within_track(pos, track_width * 0.5)

	# Fallback a fuerza bruta O(N) si el árbol no estuviera instanciado
	var min_dist_sq = 999999.0
	for cp in centerline_points:
		var dx = pos.x - cp.x
		var dz = pos.z - cp.z
		var d2 = dx * dx + dz * dz
		if d2 < min_dist_sq:
			min_dist_sq = d2
	var half_w = track_width * 0.5
	return min_dist_sq <= (half_w * half_w)


func catmull_rom_3d(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 = t * t
	var t3 = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

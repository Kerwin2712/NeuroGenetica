extends SceneTree

# ==============================================================================
# Entrenador Evolutivo Headless en Tráfico Real (NeuroGenetica 3D)
# ==============================================================================
# Entrena las 4 dificultades directamente en la parrilla real de 10 autos CON
# colisiones físicas entre vehículos, para que las redes neuronales (GodotBrain
# C++17) aprendan no solo a trazar la pista sino también a evitar choques y
# adelantar rivales.
#
# Uso:
#   godot --headless --path godot_project --script tools/train_teams.gd

const POP_SIZE := 10
const SIM_TIME_SCALE := 10.0
const PHYSICS_STEPS_PER_FRAME := 32

const DRIVER_NAMES := [
	"Rayo Alfa",
	"Furia Roja",
	"Cometa Azul",
	"Trueno Verde",
	"Águila Dorada",
	"Sombra Púrpura",
	"Tifón Cian",
	"Relámpago Blanco",
	"Fénix Carmesí",
	"Vértigo Apex"
]

# 4 dificultades estrictamente escalonadas en ritmo real de carrera
var training_tiers := [
	{
		"id": "novatos",
		"team_name": "🔰 Fácil — Escudería Novatos",
		"file": "res://saved_teams/Escuderia_Novatos.json",
		"generations": 12,
		"eval_duration": 62.0,
		"min_kmh": 62.0,
		"target_kmh": 76.0,
		"max_kmh": 88.0,
		"seed_throttle_bias": -0.35,
		"seed_speed_weight": -2.4,
		"seed_speed_bias": 1.15,
		"training_level_base": 2,
		"mutation_rate": 0.16,
		"mutation_mag": 0.20,
		"collision_weight": 320.0
	},
	{
		"id": "gt_pro",
		"team_name": "🏎️ Media — Escudería GT Pro",
		"file": "res://saved_teams/Escuderia_GT_Pro.json",
		"generations": 14,
		"eval_duration": 58.0,
		"min_kmh": 92.0,
		"target_kmh": 104.0,
		"max_kmh": 114.0,
		"seed_throttle_bias": -0.05,
		"seed_speed_weight": -2.6,
		"seed_speed_bias": 1.95,
		"training_level_base": 5,
		"mutation_rate": 0.15,
		"mutation_mag": 0.18,
		"collision_weight": 350.0
	},
	{
		"id": "elite",
		"team_name": "👑 Difícil — Escudería Élite",
		"file": "res://saved_teams/Escuderia_Elite_Leyendas.json",
		"generations": 18,
		"eval_duration": 55.0,
		"min_kmh": 112.0,
		"target_kmh": 122.0,
		"max_kmh": 130.0,
		"seed_throttle_bias": 0.25,
		"seed_speed_weight": -2.4,
		"seed_speed_bias": 2.35,
		"training_level_base": 8,
		"mutation_rate": 0.14,
		"mutation_mag": 0.16,
		"collision_weight": 380.0
	},
	{
		"id": "maestros",
		"team_name": "🔥 Extremo — Escudería Maestros IA",
		"file": "res://saved_teams/Escuderia_Maestros_IA.json",
		"generations": 24,
		"eval_duration": 78.0,
		"min_kmh": 124.0,
		"target_kmh": 140.0,
		"max_kmh": 999.0,
		"seed_throttle_bias": 0.85,
		"seed_speed_weight": -0.8,
		"seed_speed_bias": 2.4,
		"training_level_base": 10,
		"mutation_rate": 0.13,
		"mutation_mag": 0.15,
		"collision_weight": 420.0
	}
]

enum Mode { INIT, TRAIN, BENCHMARK, DONE }
var mode: Mode = Mode.INIT

var arena: Node3D = null
var track: Track3D = null
var car_scene: PackedScene = null
var cars: Array[RaceVehicle3D] = []
var car_speed_accum: Array[float] = []
var car_speed_samples: Array[int] = []

var tier_idx: int = 0
var gen_idx: int = 0
var sim_elapsed: float = 0.0

# Mejor parrilla completa (los 10 autos juntos que mejor rindieron en tráfico real)
var best_grid_score: float = -INF
var best_grid_weights: Array[PackedFloat32Array] = []
var best_grid_stats: Array[Dictionary] = []
var saved_team_weights: Dictionary = {}
var only_extreme: bool = false

# Benchmark final de verificación
var bench_idx: int = 0
var bench_duration: float = 82.0
var bench_summary: Array[String] = []

func _initialize() -> void:
	randomize()
	Engine.time_scale = SIM_TIME_SCALE
	Engine.max_physics_steps_per_frame = PHYSICS_STEPS_PER_FRAME
	only_extreme = "--only-extreme" in OS.get_cmdline_user_args() or "--only-extreme" in OS.get_cmdline_args()

	print("====================================================================")
	print("  NeuroGenetica 3D — Entrenador en Tráfico Real (10 Autos + Colisiones)")
	print("====================================================================")

	arena = Node3D.new()
	arena.name = "TrainingArena"
	root.add_child(arena)

	var track_packed: PackedScene = load("res://scenes/tracks/ClassicTrack.tscn")
	track = track_packed.instantiate() as Track3D
	arena.add_child(track)

	car_scene = load("res://scenes/vehicle_body_3d.tscn") as PackedScene

func _load_weights_from_json(path: String) -> Array[PackedFloat32Array]:
	var out: Array[PackedFloat32Array] = []
	if not FileAccess.file_exists(path):
		return out
	var f := FileAccess.open(path, FileAccess.READ)
	var data = JSON.parse_string(f.get_as_text())
	f.close()
	if data and data.has("cars"):
		for c_data in data["cars"]:
			var pw := PackedFloat32Array()
			for v in c_data.get("weights", []):
				pw.append(float(v))
			out.append(pw)
	return out

func _build_seed(cfg: Dictionary, steer_gain: float, brake_gain: float, jitter: float) -> PackedFloat32Array:
	# 6 -> 8 -> 2 (74 pesos) alineados con RaceVehicle3D (vehicle_body_3d.gd):
	# Entradas: [0:left_far, 1:left, 2:front, 3:right, 4:right_far, 5:speed_norm]
	# Salidas:  [0:steer (+ izq / - der), 1:throttle]
	var w := PackedFloat32Array()
	w.resize(74)
	for i in range(74):
		w[i] = 0.0

	# h0 (0..6): Balance lateral (esquivar muros y autos)
	w[0] = 1.15 * steer_gain
	w[1] = 2.35 * steer_gain
	w[3] = -2.35 * steer_gain
	w[4] = -1.15 * steer_gain

	# h1 (7..13): Frenado preventivo ante obstáculo frontal (muro o rival delante)
	w[9] = -2.8
	w[13] = 1.35

	# h2 (14..20): Regulador de velocidad crucero por dificultad (usa input 5 = speed_norm)
	w[19] = float(cfg["seed_speed_weight"])
	w[20] = float(cfg["seed_speed_bias"])

	# h3 (21..27): Evasión en diagonal cuando el frente está obstruido
	w[21] = 1.6 * steer_gain
	w[22] = 0.9 * steer_gain
	w[23] = -0.8
	w[24] = -0.9 * steer_gain
	w[25] = -1.6 * steer_gain

	# h4 (28..34): Estabilidad de carril
	w[29] = 1.0 * steer_gain
	w[31] = -1.0 * steer_gain

	# Salida 0 (steer): 56..64
	w[56] = 1.80
	w[59] = 0.85
	w[60] = 0.40

	# Salida 1 (throttle): 65..73
	w[66] = -brake_gain
	w[67] = 1.55
	w[73] = float(cfg["seed_throttle_bias"])

	if jitter > 0.0:
		for i in range(74):
			if randf() < 0.45:
				w[i] = clamp(w[i] + randfn(0.0, jitter), -3.0, 3.0)
	return w

func _spawn_grid_10() -> void:
	for c in cars:
		if is_instance_valid(c):
			c.queue_free()
	cars.clear()
	car_speed_accum.clear()
	car_speed_samples.clear()

	var transforms := track.get_starting_grid_transforms(POP_SIZE)
	for i in range(POP_SIZE):
		var car := car_scene.instantiate() as RaceVehicle3D
		arena.add_child(car)
		car.track_ref = track
		car.car_id = i + 1
		car.car_name = DRIVER_NAMES[i]
		car.is_player = false
		car.brain = GodotBrain.new()
		car.reset_car(_body_spawn_transform(transforms[i]))
		car.is_frozen = false
		cars.append(car)
		car_speed_accum.append(0.0)
		car_speed_samples.append(0)


## RaceVehicle3D tiene el frente en +Z; la parrilla de Track3D apunta a -Z.
func _body_spawn_transform(car_transform: Transform3D) -> Transform3D:
	var body_transform := car_transform
	body_transform.basis = Basis(Vector3.UP, PI) * body_transform.basis
	return body_transform

func _start_tier(idx: int) -> void:
	tier_idx = idx
	gen_idx = 1
	best_grid_score = -INF
	best_grid_weights.clear()
	best_grid_stats.clear()

	var cfg: Dictionary = training_tiers[tier_idx]
	print("\n--------------------------------------------------------------------")
	print("▶ FASE %d/%d: %s | Banda objetivo: %.0f-%.0f km/h (%d gens)" % [
		tier_idx + 1, training_tiers.size(), cfg["team_name"],
		cfg["min_kmh"], minf(float(cfg["max_kmh"]), 145.0), cfg["generations"]
	])
	print("--------------------------------------------------------------------")

	_spawn_grid_10()

	var elite_base: Array[PackedFloat32Array] = []
	if cfg["id"] == "maestros":
		elite_base = _load_weights_from_json("res://saved_teams/Escuderia_Elite_Leyendas.json")

	for i in range(POP_SIZE):
		if elite_base.size() == POP_SIZE:
			var b := GodotBrain.new()
			b.set_weights(elite_base[i])
			# Empujar suavemente el acelerador base hacia máximo rendimiento manteniendo la trazada limpia
			var w := b.get_weights()
			w[73] = clamp(w[73] + randf_range(0.15, 0.45), -3.0, 3.0)
			b.set_weights(w)
			if i >= 2:
				b.mutate(0.10, 0.12)
			cars[i].brain.set_weights(b.get_weights())
		else:
			var steer_g := randf_range(0.85, 1.35)
			var brake_g := randf_range(1.1, 2.0)
			var jit := 0.08 if i < 3 else randf_range(0.14, 0.28)
			cars[i].brain.set_weights(_build_seed(cfg, steer_g, brake_g, jit))

	_reset_grid()

func _reset_grid() -> void:
	sim_elapsed = 0.0
	var transforms := track.get_starting_grid_transforms(POP_SIZE)
	for i in range(POP_SIZE):
		cars[i].reset_car(_body_spawn_transform(transforms[i]))
		cars[i].is_frozen = false
		car_speed_accum[i] = 0.0
		car_speed_samples[i] = 0

func _compute_car_fitness(i: int, cfg: Dictionary) -> float:
	var c: RaceVehicle3D = cars[i]
	var avg_kmh: float = (car_speed_accum[i] / float(maxi(1, car_speed_samples[i]))) * 3.6
	var min_kmh: float = cfg["min_kmh"]
	var target_kmh: float = cfg["target_kmh"]
	var max_kmh: float = cfg["max_kmh"]
	var col_w: float = cfg["collision_weight"]

	# Misma base de progreso que la copa (Track3D.puntuacion_progreso):
	# premia avance real en pista, no vueltas en círculo ni marcha atrás.
	var progress: float = Track3D.puntuacion_progreso(c.race_progress)
	var health_score: float = c.health * 8.0
	var survival: float = 1200.0 if c.is_alive else -1800.0
	var col_penalty: float = c.total_collisions * col_w

	# Calibración estricta de la banda de velocidad de cada dificultad
	var speed_score: float = 0.0
	if max_kmh > 500.0:
		# Extremo: premiar velocidad real y vueltas récord sin sacrificar supervivencia
		speed_score = avg_kmh * 22.0
		if c.best_lap_time < 900.0:
			speed_score += maxf(0.0, (48.0 - c.best_lap_time) * 180.0)
	else:
		var dist_to_target: float = abs(avg_kmh - target_kmh)
		if avg_kmh >= min_kmh and avg_kmh <= max_kmh:
			speed_score = 1800.0 - dist_to_target * 35.0
		elif avg_kmh > max_kmh:
			# Penalización dura si excede la velocidad de su categoría
			speed_score = -260.0 * (avg_kmh - max_kmh)
			progress *= 0.45
		else:
			speed_score = -120.0 * (min_kmh - avg_kmh)

	return progress + health_score + survival + speed_score - col_penalty

func _physics_process(delta: float) -> bool:
	if mode == Mode.DONE:
		return true

	if mode == Mode.INIT:
		if track == null or track.centerline_points.is_empty():
			return false
		mode = Mode.TRAIN
		if only_extreme:
			# Cargar los 3 primeros tiers ya calibrados y entrenar solo Extremo (12 gens)
			for t_i in range(3):
				var t_cfg: Dictionary = training_tiers[t_i]
				saved_team_weights[t_cfg["id"]] = _load_weights_from_json(t_cfg["file"])
			training_tiers[3]["generations"] = 14
			_start_tier(3)
		else:
			_start_tier(0)
		return false

	sim_elapsed += delta

	if mode == Mode.TRAIN:
		var cfg: Dictionary = training_tiers[tier_idx]
		var alive := 0
		var finished_2 := 0
		for i in range(cars.size()):
			var c: RaceVehicle3D = cars[i]
			if c.is_alive:
				alive += 1
				car_speed_accum[i] += maxf(0.0, c.speed)
				car_speed_samples[i] += 1
				if c.current_lap >= 2:
					finished_2 += 1

		if alive == 0 or sim_elapsed >= float(cfg["eval_duration"]) or finished_2 >= 6:
			_finish_generation()

	elif mode == Mode.BENCHMARK:
		var alive := 0
		var finished_2 := 0
		for i in range(cars.size()):
			var c: RaceVehicle3D = cars[i]
			if c.is_alive:
				alive += 1
				car_speed_accum[i] += maxf(0.0, c.speed)
				car_speed_samples[i] += 1
				if c.current_lap >= 2:
					finished_2 += 1

		if alive == 0 or sim_elapsed >= bench_duration or finished_2 >= 5:
			_finish_benchmark_tier()

	return false

func _finish_generation() -> void:
	var cfg: Dictionary = training_tiers[tier_idx]
	var heap = MaxHeap.new()

	var alive_count := 0
	var total_cols := 0
	var sum_score := 0.0
	var sum_avg_kmh := 0.0
	var sum_hp := 0.0
	var best_lap := 999.0
	var total_laps := 0
	var current_weights: Array[PackedFloat32Array] = []
	var current_stats: Array[Dictionary] = []

	for i in range(POP_SIZE):
		var c: RaceVehicle3D = cars[i]
		var avg_kmh: float = (car_speed_accum[i] / float(maxi(1, car_speed_samples[i]))) * 3.6
		var score: float = _compute_car_fitness(i, cfg)
		var w_copy := c.brain.get_weights().duplicate()

		if c.is_alive:
			alive_count += 1
		total_cols += c.total_collisions
		sum_score += score
		sum_avg_kmh += avg_kmh
		sum_hp += c.health
		total_laps += c.current_lap
		if c.best_lap_time < best_lap:
			best_lap = c.best_lap_time

		var st := {
			"score": score,
			"weights": w_copy,
			"laps": c.current_lap,
			"cps": c.checkpoints_passed,
			"best_lap": c.best_lap_time,
			"top_speed": c.top_speed_kmh,
			"avg_kmh": avg_kmh,
			"health": c.health,
			"collisions": c.total_collisions
		}
		current_weights.append(w_copy)
		current_stats.append(st)
		heap.push(st, score)

	# Puntuación global de la parrilla entera (premia que TODOS corran bien juntos)
	var grid_score: float = (sum_score / float(POP_SIZE)) + (alive_count * 450.0) - (total_cols * 90.0)
	if grid_score > best_grid_score:
		best_grid_score = grid_score
		best_grid_weights = current_weights.duplicate(true)
		best_grid_stats = current_stats.duplicate(true)

	var top_k: Array = heap.get_top_k(POP_SIZE)

	if gen_idx == 1 or gen_idx % 3 == 0 or gen_idx == int(cfg["generations"]):
		var lap_str := ("%.2fs" % best_lap) if best_lap < 900.0 else "--"
		print("  Gen %2d/%2d | GridScore: %7.1f | Vivos: %2d/10 | VueltasTot: %2d | MejorVuelta: %6s | Avg: %5.1f km/h | HP: %4.1f%% | Choques: %2d" % [
			gen_idx, cfg["generations"], grid_score, alive_count, total_laps,
			lap_str, sum_avg_kmh / float(POP_SIZE), sum_hp / float(POP_SIZE), total_cols
		])

	if gen_idx >= int(cfg["generations"]):
		_save_best_grid(cfg)
		if tier_idx + 1 < training_tiers.size():
			_start_tier(tier_idx + 1)
		else:
			_start_benchmarks()
		return

	# Evolución con MaxHeap: conservar top 4 + cruzar/mutar el resto con mutación decreciente
	var num_elites := 4
	var progress := float(gen_idx) / float(cfg["generations"])
	var mut_rate: float = float(cfg["mutation_rate"]) * (1.0 - 0.4 * progress)
	var mut_mag: float = float(cfg["mutation_mag"]) * (1.0 - 0.5 * progress)

	var next_weights: Array[PackedFloat32Array] = []
	for e in range(num_elites):
		next_weights.append(top_k[e]["weights"].duplicate())

	# Si la generación actual empeoró frente a la mejor parrilla histórica, rescatar 2 élites históricos
	if grid_score < best_grid_score and best_grid_weights.size() == POP_SIZE:
		for h in range(2):
			next_weights.append(best_grid_weights[h].duplicate())

	while next_weights.size() < POP_SIZE - 1:
		var pa := GodotBrain.new()
		var pb := GodotBrain.new()
		pa.set_weights(top_k[randi() % num_elites]["weights"])
		pb.set_weights(top_k[randi() % mini(6, top_k.size())]["weights"])
		var child: GodotBrain = pa.crossover(pb)
		child.mutate(mut_rate, mut_mag)
		next_weights.append(child.get_weights())

	# 1 variante fresca alrededor del mejor con ligera perturbación
	var b_top := GodotBrain.new()
	b_top.set_weights(top_k[0]["weights"])
	b_top.mutate(mut_rate * 0.6, mut_mag * 0.5)
	next_weights.append(b_top.get_weights())

	# Barajar posiciones de salida para que los genomas no dependan de un carril fijo
	next_weights.shuffle()
	for i in range(POP_SIZE):
		cars[i].brain.set_weights(next_weights[i])

	gen_idx += 1
	_reset_grid()

func _save_best_grid(cfg: Dictionary) -> void:
	# Conservamos el orden EXACTO de parrilla con el que los 10 autos lograron el mejor GridScore
	var team_weights: Array[PackedFloat32Array] = []
	var team_cars_json: Array = []
	var lvl_base: int = cfg["training_level_base"]

	for i in range(POP_SIZE):
		var st: Dictionary = best_grid_stats[i]
		var w: PackedFloat32Array = best_grid_weights[i]
		team_weights.append(w)

		var w_arr := []
		for val in w:
			w_arr.append(snappedf(val, 0.00001))

		team_cars_json.append({
			"car_id": i + 1,
			"name": DRIVER_NAMES[i],
			"training_level": clamp(lvl_base - (i / 4), 1, 10),
			"top_speed": snappedf(float(st["top_speed"]), 0.1),
			"best_lap": snappedf(float(st["best_lap"]), 0.01) if float(st["best_lap"]) < 900.0 else 999.0,
			"avg_speed_kmh": snappedf(float(st["avg_kmh"]), 0.1),
			"weights": w_arr
		})

	saved_team_weights[cfg["id"]] = team_weights

	var payload := {
		"team_name": cfg["team_name"],
		"difficulty": cfg["id"],
		"car_count": 10,
		"trained_generations": cfg["generations"],
		"trained_in_traffic": true,
		"trained_date": Time.get_datetime_string_from_system(),
		"cars": team_cars_json
	}

	var file := FileAccess.open(cfg["file"], FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(payload, "\t"))
		file.close()
		print("💾 Guardado exitosamente: %s (GridScore=%.1f)" % [cfg["file"], best_grid_score])
	else:
		push_error("No se pudo escribir %s" % cfg["file"])

func _start_benchmarks() -> void:
	mode = Mode.BENCHMARK
	bench_idx = 0
	print("\n====================================================================")
	print("  VALIDACIÓN FINAL: Carrera Real de 10 Autos (82s, CON Colisiones)")
	print("====================================================================")
	_run_benchmark_tier(0)

func _run_benchmark_tier(idx: int) -> void:
	bench_idx = idx
	var cfg: Dictionary = training_tiers[bench_idx]
	_spawn_grid_10()
	var team_w: Array[PackedFloat32Array] = saved_team_weights[cfg["id"]]
	for i in range(POP_SIZE):
		cars[i].brain.set_weights(team_w[i])
	_reset_grid()

func _finish_benchmark_tier() -> void:
	var cfg: Dictionary = training_tiers[bench_idx]
	var alive := 0
	var max_laps := 0
	var total_laps := 0
	var best_lap := 999.0
	var sum_avg_kmh := 0.0
	var sum_top_kmh := 0.0
	var sum_hp := 0.0
	var total_cols := 0

	for i in range(POP_SIZE):
		var c: RaceVehicle3D = cars[i]
		if c.is_alive:
			alive += 1
		if c.current_lap > max_laps:
			max_laps = c.current_lap
		total_laps += c.current_lap
		if c.best_lap_time < best_lap:
			best_lap = c.best_lap_time
		sum_avg_kmh += (car_speed_accum[i] / float(maxi(1, car_speed_samples[i]))) * 3.6
		sum_top_kmh += c.top_speed_kmh
		sum_hp += c.health
		total_cols += c.total_collisions

	var lap_str := ("%.2fs" % best_lap) if best_lap < 900.0 else "--"
	var line := "%-35s | Vivos: %2d/10 | Vueltas: max=%d (tot=%2d) | MejorVuelta: %6s | Avg: %5.1f km/h | Top: %5.1f km/h | HP: %4.1f%% | Choques: %2d" % [
		cfg["team_name"], alive, max_laps, total_laps, lap_str,
		sum_avg_kmh / 10.0, sum_top_kmh / 10.0, sum_hp / 10.0, total_cols
	]
	bench_summary.append(line)
	print("  " + line)

	if bench_idx + 1 < training_tiers.size():
		_run_benchmark_tier(bench_idx + 1)
	else:
		print("\n====================================================================")
		print("  RESUMEN COMPARATIVO VERIFICADO (4 DIFICULTADES EN CARRERA REAL)")
		print("====================================================================")
		for s in bench_summary:
			print("  " + s)
		print("====================================================================")
		mode = Mode.DONE
		Engine.time_scale = 1.0
		quit(0)

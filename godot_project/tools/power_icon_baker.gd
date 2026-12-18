extends Control

@export var model_scene: PackedScene = preload(
	"res://scenes/Poderes/Bidon/oil_pickup_visual.tscn"
)
@export_dir var output_dir: String = "res://textures/ui/Iconos de Poderes"
@export var output_filename: String = "oil_trap_icon.png"
@export_range(16, 1024, 16) var icon_size: int = 256
@export var model_rotation_deg: Vector3 = Vector3(0.0, -25.0, 0.0)
@export_range(1.0, 4.0, 0.05) var camera_distance_multiplier: float = 1.35
@export_range(-45.0, 60.0, 1.0) var camera_pitch_deg: float = 18.0
@export_range(1.0, 1.5, 0.01) var padding: float = 1.08

@onready var viewport: SubViewport = $SubViewport
@onready var modelo_raiz: Node3D = $SubViewport/Modelo
@onready var camara: Camera3D = $SubViewport/Camera3D
@onready var vista_previa: TextureRect = $VistaPrevia/Preview


func _ready() -> void:
	viewport.size = Vector2i(icon_size, icon_size)
	vista_previa.texture = viewport.get_texture()
	_configurar_entorno()

	if model_scene == null:
		push_error("Asigna una escena de modelo 3D en model_scene.")
		return

	var modelo := model_scene.instantiate()
	if modelo == null:
		push_error("No se pudo instanciar model_scene.")
		return
	modelo_raiz.add_child(modelo)
	modelo_raiz.rotation_degrees = model_rotation_deg

	await get_tree().process_frame
	if not _encuadrar_modelo():
		push_error("El modelo no contiene mallas visibles para calcular el encuadre.")
		return

	print("Captura preparada. Ejecuta esta escena con F6; para cerrar, pulsa ESC.")
	if DisplayServer.get_name() == "headless":
		print("Renderizado headless detectado: se omite la exportación PNG.")
		return

	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_guardar_icono()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _configurar_entorno() -> void:
	var entorno := Environment.new()
	entorno.background_mode = 0
	entorno.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	entorno.ambient_light_color = Color(0.72, 0.76, 0.84)
	entorno.ambient_light_energy = 0.55

	var mundo := viewport.world_3d
	if mundo == null:
		mundo = World3D.new()
		viewport.world_3d = mundo
	mundo.environment = entorno

	camara.fov = 35.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _encuadrar_modelo() -> bool:
	var bounds := AABB()
	var found_mesh := false
	for node in modelo_raiz.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance == null or mesh_instance.mesh == null:
			continue
		var mesh_bounds: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
		bounds = mesh_bounds if not found_mesh else bounds.merge(mesh_bounds)
		found_mesh = true

	if not found_mesh or bounds.size.length_squared() <= 0.000001:
		return false

	modelo_raiz.position -= bounds.get_center()
	var aspect := float(viewport.size.x) / maxf(float(viewport.size.y), 1.0)
	var half_fov_tangent := tan(deg_to_rad(camara.fov * 0.5))
	var vertical_distance := bounds.size.y * 0.5 / half_fov_tangent
	var horizontal_distance := bounds.size.x * 0.5 / (half_fov_tangent * aspect)
	var distance := maxf(vertical_distance, horizontal_distance)
	distance = (distance + bounds.size.z * 0.5) * camera_distance_multiplier * padding

	var pitch := deg_to_rad(camera_pitch_deg)
	camara.position = Vector3(0.0, sin(pitch) * distance, cos(pitch) * distance)
	camara.look_at(Vector3.ZERO, Vector3.UP)
	return true


func _guardar_icono() -> void:
	var carpeta_absoluta := ProjectSettings.globalize_path(output_dir)
	var error := DirAccess.make_dir_recursive_absolute(carpeta_absoluta)
	if error != OK and not DirAccess.dir_exists_absolute(carpeta_absoluta):
		push_error("No se pudo crear la carpeta de íconos: " + carpeta_absoluta)
		return

	var nombre := output_filename.strip_edges()
	if nombre.is_empty():
		push_error("output_filename no puede estar vacío.")
		return
	if not nombre.to_lower().ends_with(".png"):
		nombre += ".png"

	var imagen := viewport.get_texture().get_image()
	if imagen == null or imagen.is_empty():
		push_error("El SubViewport no produjo una imagen.")
		return
	if not _tiene_alfa_visible(imagen):
		push_warning("La captura quedó completamente transparente; no se guardó ningún archivo.")
		return

	var ruta := carpeta_absoluta.path_join(nombre)
	error = imagen.save_png(ruta)
	if error != OK:
		push_error("No se pudo guardar el PNG (código %d): %s" % [error, ruta])
		return
	print("Ícono guardado en: ", ruta)


func _tiene_alfa_visible(imagen: Image) -> bool:
	for y in range(imagen.get_height()):
		for x in range(imagen.get_width()):
			if imagen.get_pixel(x, y).a > 0.01:
				return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_tree().quit()

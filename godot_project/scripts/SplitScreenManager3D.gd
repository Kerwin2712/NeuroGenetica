extends CanvasLayer
class_name SplitScreenManager3D

const CAMERA_SCRIPT: Script = preload("res://scripts/CameraRig3D.gd")

var _containers: Array[SubViewportContainer] = []
var _viewports: Array[SubViewport] = []
var _cameras: Array[CameraRig3D] = []
var _cars: Array[Node3D] = []
var _huds: Array[HudCarrera3D] = []
var _hud_layer: CanvasLayer = null
var enabled: bool = false


func configure(cars: Array, source_viewport: Viewport) -> void:
	_clear()
	_cars.clear()

	for car in cars:
		if is_instance_valid(car):
			_cars.append(car)

	if _cars.size() < 2:
		enabled = false
		layer = 1
		return

	layer = -1
	enabled = true
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "HUDJugadores"
	_hud_layer.layer = 1
	get_parent().add_child(_hud_layer)

	for i in range(2):
		var container := SubViewportContainer.new()
		container.name = "VistaJugador%d" % (i + 1)
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if i == 0:
			container.anchor_right = 0.5
		else:
			container.anchor_left = 0.5
		add_child(container)

		var viewport := SubViewport.new()
		viewport.name = "ViewportJugador%d" % (i + 1)
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		viewport.world_3d = source_viewport.world_3d
		viewport.transparent_bg = false
		container.add_child(viewport)

		var camera := Camera3D.new()
		camera.name = "CamaraJugador%d" % (i + 1)
		camera.set_script(CAMERA_SCRIPT)
		camera.current_mode = CameraRig3D.CameraMode.CHASE_CAM
		camera.target_car = _cars[i]
		camera.is_player_driving = true
		camera.fov = 65.0
		viewport.add_child(camera)
		camera.make_current()
		camera.focus_on_car(_cars[i], true)

		var hud := preload("res://scenes/ui/hud_carrera_3d.tscn").instantiate() as HudCarrera3D
		hud.name = "HudJugador%d" % (i + 1)
		hud.anchor_left = 0.0 if i == 0 else 0.5
		hud.anchor_right = 0.5 if i == 0 else 1.0
		hud.anchor_top = 0.0
		hud.anchor_bottom = 1.0
		hud.offset_left = 0.0
		hud.offset_right = 0.0
		hud.offset_top = 0.0
		hud.offset_bottom = 0.0
		_hud_layer.add_child(hud)

		_containers.append(container)
		_viewports.append(viewport)
		_cameras.append(camera)
		_huds.append(hud)

	_set_primary_camera_visibility(false)


func disable() -> void:
	_clear()
	enabled = false
	layer = 1
	_set_primary_camera_visibility(true)


func update_targets(cars: Array) -> void:
	if not enabled:
		return
	_cars.clear()
	for car in cars:
		if is_instance_valid(car):
			_cars.append(car)
	for i in range(mini(_cameras.size(), _cars.size())):
		_cameras[i].target_car = _cars[i]


func actualizar_huds(vueltas_totales: int, nombre_equipo: String, clasificacion: Array[String]) -> void:
	if not enabled:
		return
	for i in range(mini(_huds.size(), _cars.size())):
		if is_instance_valid(_huds[i]) and is_instance_valid(_cars[i]):
			_huds[i].actualizar_datos(
				_cars[i] as RaceVehicle3D,
				vueltas_totales,
				nombre_equipo,
				clasificacion
			)


func alternar_leyendas() -> void:
	for hud in _huds:
		if is_instance_valid(hud):
			hud.alternar_leyenda()


func _clear() -> void:
	for container in _containers:
		if is_instance_valid(container):
			container.queue_free()
	if is_instance_valid(_hud_layer):
		_hud_layer.queue_free()
	_containers.clear()
	_viewports.clear()
	_cameras.clear()
	_huds.clear()
	_hud_layer = null


func _set_primary_camera_visibility(show_camera: bool) -> void:
	var scene_root := get_parent()
	if scene_root == null:
		return
	var camera := scene_root.get_node_or_null("CameraRig3D")
	if camera is Camera3D:
		camera.visible = show_camera
		if show_camera:
			camera.make_current()

extends Node3D

## Obstáculo destructible que recarga el turbo del vehículo al chocar.
##
## Implementación en GDScript que replica el comportamiento de la clase C++
## TurboObstacle. Se usa esta versión para poder ejecutar el proyecto con el
## DLL de GDExtension existente, ya que Windows Smart App Control puede
## bloquear los DLL recién compilados (Error 4551) en algunos equipos.
##
## La lógica no depende de mallas ni tamaños concretos: sólo localiza los nodos
## VisualIntact y VisualDestroyed y alterna su visibilidad, de modo que los
## prototipos visuales se pueden sustituir por modelos .glb sin tocar el código.

## Porcentaje de turbo (puntos porcentuales) que recarga al ser destruido.
@export_range(0.0, 100.0, 1.0) var turbo_recharge_percent: float = 25.0
## Tiempo (segundos) que permanece visible la versión destruida antes de liberarse.
@export_range(0.0, 10.0, 0.1) var destroy_disappear_delay: float = 3.0

var _destroyed: bool = false
var _area: Area3D = null
var _visual_intact: Node3D = null
var _visual_destroyed: Node3D = null
var _disappear_timer: Timer = null

func _ready() -> void:
	_area = get_node_or_null("Area3D") as Area3D
	_visual_intact = get_node_or_null("VisualIntact") as Node3D
	_visual_destroyed = get_node_or_null("VisualDestroyed") as Node3D

	if _area == null:
		push_error("TurboObstacle requiere un nodo hijo Area3D.")
		return
	if _visual_intact == null:
		push_error("TurboObstacle requiere un nodo hijo VisualIntact.")
		return
	if _visual_destroyed == null:
		push_error("TurboObstacle requiere un nodo hijo VisualDestroyed.")
		return

	# Estado inicial: versión sana visible y versión destruida oculta.
	_visual_intact.visible = true
	_visual_destroyed.visible = false

	# Área sólo de detección (no frena físicamente al coche).
	# Capa 1 = cuerpos de vehículos (RigidBody3D "Ball").
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitoring = true
	_area.monitorable = true
	_area.body_entered.connect(_on_body_entered)

	# Temporizador interno para retirar el obstáculo tras destruirse.
	_disappear_timer = Timer.new()
	_disappear_timer.one_shot = true
	_disappear_timer.wait_time = maxf(destroy_disappear_delay, 0.01)
	add_child(_disappear_timer)
	_disappear_timer.timeout.connect(_on_disappear_timeout)

func _find_car(body: Node) -> Node:
	# Sin acoplarse a la clase Car3D: se acepta cualquier nodo con recharge_turbo.
	var node := body
	while node != null:
		if node.has_method("recharge_turbo"):
			return node
		node = node.get_parent()
	return null

func _on_body_entered(body: Node3D) -> void:
	if _destroyed:
		return

	var car := _find_car(body)
	if car == null:
		return

	_destroyed = true

	# Evitar que el mismo obstáculo se active varias veces. El cambio se difiere
	# porque este callback se ejecuta durante el flush de señales de física.
	if _area != null:
		_area.set_deferred("monitoring", false)
		_area.set_deferred("monitorable", false)

	# Recargar el turbo del vehículo que realizó el choque.
	car.call("recharge_turbo", turbo_recharge_percent)

	# Cambiar el estado visual prototipo.
	if _visual_intact != null:
		_visual_intact.visible = false
	if _visual_destroyed != null:
		_visual_destroyed.visible = true

	# Programar la desaparición del obstáculo.
	if _disappear_timer != null:
		_disappear_timer.wait_time = maxf(destroy_disappear_delay, 0.01)
		_disappear_timer.start()

func _on_disappear_timeout() -> void:
	queue_free()

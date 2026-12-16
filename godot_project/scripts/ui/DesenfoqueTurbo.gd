extends CanvasLayer
class_name DesenfoqueTurbo

const SHADER_DESENFOQUE: Shader = preload("res://resources/shaders/desenfoque_radial_turbo.gdshader")
const GRUPO_CONDUCTORES: StringName = &"conductores_turbo"

var _rectangulo: ColorRect
var _material_desenfoque: ShaderMaterial
var _intensidad: float = 0.0


func _ready() -> void:
	layer = 0
	_rectangulo = ColorRect.new()
	_rectangulo.name = "Desenfoque"
	_rectangulo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rectangulo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_material_desenfoque = ShaderMaterial.new()
	_material_desenfoque.shader = SHADER_DESENFOQUE
	_rectangulo.material = _material_desenfoque
	_rectangulo.visible = false
	add_child(_rectangulo)


func _process(delta: float) -> void:
	var objetivo := 1.0 if _hay_jugador_con_turbo() else 0.0
	var velocidad_fundido := 5.0 if objetivo > _intensidad else 3.0
	_intensidad = move_toward(_intensidad, objetivo, velocidad_fundido * delta)
	_material_desenfoque.set_shader_parameter("intensidad_efecto", _intensidad)
	_rectangulo.visible = _intensidad > 0.001


func _hay_jugador_con_turbo() -> bool:
	for conductor in get_tree().get_nodes_in_group(GRUPO_CONDUCTORES):
		if conductor.get("is_player") == true and conductor.get("turbo_active") == true:
			return true
	return false

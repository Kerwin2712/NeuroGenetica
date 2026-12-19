extends CanvasLayer

const FREEZE_SHADER: Shader = preload("res://resources/shaders/freeze_screen_overlay.gdshader")
const MAX_OVERLAY_ALPHA: float = 0.20
const FADE_OUT_TIME: float = 0.45
const SPLIT_MANAGER_NAME: String = "SplitScreenManager3D"

var _rects: Array[ColorRect] = []
var _materials: Array[ShaderMaterial] = []
var _is_split_screen: bool = false
var _split_manager: Node = null


func _ready() -> void:
	add_to_group("freeze_overlay")
	for slot in range(2):
		var rect := ColorRect.new()
		rect.name = "FreezeEffectPlayer%d" % (slot + 1)
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var material := ShaderMaterial.new()
		material.shader = FREEZE_SHADER
		rect.material = material
		rect.visible = false
		add_child(rect)
		_rects.append(rect)
		_materials.append(material)
	_apply_layout()


func set_freeze_progress_for_slot(slot: int, remaining: float, total: float) -> void:
	var index := 1 if slot >= 1 else 0
	_is_split_screen = _read_split_screen()
	_apply_layout()
	if index == 1 and not _is_split_screen:
		hide_freeze_for_slot(index)
		return
	if remaining <= 0.0 or total <= 0.0:
		hide_freeze_for_slot(index)
		return

	var fade_duration := minf(FADE_OUT_TIME, total)
	var fade := 1.0 if remaining >= fade_duration else remaining / maxf(fade_duration, 0.001)
	_materials[index].set_shader_parameter("effect_alpha", MAX_OVERLAY_ALPHA * fade)
	_rects[index].visible = true


func hide_freeze_for_slot(slot: int) -> void:
	var index := 1 if slot >= 1 else 0
	if index >= _materials.size():
		return
	_materials[index].set_shader_parameter("effect_alpha", 0.0)
	_rects[index].visible = false


func is_freeze_visible_for_slot(slot: int) -> bool:
	var index := 1 if slot >= 1 else 0
	return index < _rects.size() and _rects[index].visible


func get_freeze_alpha_for_slot(slot: int) -> float:
	var index := 1 if slot >= 1 else 0
	if index >= _materials.size():
		return 0.0
	return float(_materials[index].get_shader_parameter("effect_alpha"))


func _apply_layout() -> void:
	for index in range(_rects.size()):
		var rect := _rects[index]
		rect.anchor_left = 0.5 if _is_split_screen and index == 1 else 0.0
		rect.anchor_right = 0.5 if _is_split_screen and index == 0 else 1.0
		rect.anchor_top = 0.0
		rect.anchor_bottom = 1.0
		rect.offset_left = 0.0
		rect.offset_right = 0.0
		rect.offset_top = 0.0
		rect.offset_bottom = 0.0
		if index == 1 and not _is_split_screen:
			hide_freeze_for_slot(index)


func _read_split_screen() -> bool:
	if not is_instance_valid(_split_manager):
		var tree := get_tree()
		if tree == null:
			return false
		_split_manager = tree.root.find_child(SPLIT_MANAGER_NAME, true, false)
	if not is_instance_valid(_split_manager):
		return false
	return bool(_split_manager.get("enabled"))

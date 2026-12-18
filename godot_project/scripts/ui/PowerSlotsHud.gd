extends Control
class_name PowerSlotsHud

@onready var slot_1: PanelContainer = $Contenedor/Slot1
@onready var slot_2: PanelContainer = $Contenedor/Slot2
@onready var icono_1: TextureRect = $Contenedor/Slot1/Icono
@onready var icono_2: TextureRect = $Contenedor/Slot2/Icono

var sistema_poderes: Node = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vincular_sistema(null)
	_actualizar()


func vincular_sistema(sistema: Node) -> void:
	_vincular_sistema(sistema)


func _vincular_sistema(sistema: Node) -> void:
	if is_instance_valid(sistema_poderes) and sistema_poderes.powers_changed.is_connected(_actualizar):
		sistema_poderes.powers_changed.disconnect(_actualizar)
	sistema_poderes = sistema
	if is_instance_valid(sistema_poderes):
		if not sistema_poderes.powers_changed.is_connected(_actualizar):
			sistema_poderes.powers_changed.connect(_actualizar)
	_actualizar()


func _actualizar(_value = null) -> void:
	_colocar_icono(slot_1, icono_1, 0)
	_colocar_icono(slot_2, icono_2, 1)


func _colocar_icono(_panel: PanelContainer, icono: TextureRect, indice: int) -> void:
	icono.texture = null
	if not is_instance_valid(sistema_poderes):
		return
	if not sistema_poderes.has_method("get_power_in_slot"):
		return
	var poder = sistema_poderes.call("get_power_in_slot", indice)
	if poder != null and is_instance_valid(poder):
		if poder.has_method("get_hud_icon"):
			icono.texture = poder.call("get_hud_icon")

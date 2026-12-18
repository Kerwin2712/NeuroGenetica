extends Control
class_name PowerSlotsHud

@onready var slot_1: PanelContainer = $Contenedor/Slot1
@onready var slot_2: PanelContainer = $Contenedor/Slot2
@onready var icono_1: TextureRect = $Contenedor/Slot1/Icono
@onready var icono_2: TextureRect = $Contenedor/Slot2/Icono
@onready var estado_label: Label = $EstadoLabel

var sistema_poderes: Node = null
var jugador_slot: int = -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vincular_sistema(null)
	_actualizar()


## Vincula el HUD al inventario de poderes del vehículo. `slot` permite mostrar
## la tecla correcta (0 = J1, 1 = J2); si se omite, se infiere del vehículo.
func vincular_sistema(sistema: Node, slot: int = -1) -> void:
	var nuevo_slot := slot if slot >= 0 else _inferir_slot(sistema)
	if sistema == sistema_poderes and nuevo_slot == jugador_slot:
		_actualizar()
		return
	jugador_slot = nuevo_slot
	_vincular_sistema(sistema)


func _inferir_slot(sistema: Node) -> int:
	if not is_instance_valid(sistema):
		return -1
	var candidato := sistema
	while candidato != null:
		var valor = candidato.get("manual_control_slot")
		if valor != null and (valor is int or valor is float):
			return int(valor)
		var padre := candidato.get_parent()
		if padre == null or padre == candidato:
			break
		candidato = padre
	return -1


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
	_actualizar_estado()


func _colocar_icono(panel: PanelContainer, icono: TextureRect, indice: int) -> void:
	icono.texture = null
	var tiene_poder := false
	if is_instance_valid(sistema_poderes) and sistema_poderes.has_method("get_power_in_slot"):
		var poder = sistema_poderes.call("get_power_in_slot", indice)
		if poder != null and is_instance_valid(poder):
			tiene_poder = true
			if poder.has_method("get_hud_icon"):
				icono.texture = poder.call("get_hud_icon")
	if is_instance_valid(panel):
		panel.modulate = Color(1.0, 1.0, 1.0, 1.0) if tiene_poder else Color(0.72, 0.76, 0.82, 0.55)


func _actualizar_estado() -> void:
	if not is_instance_valid(estado_label):
		return
	var cantidad := 0
	if is_instance_valid(sistema_poderes) and sistema_poderes.has_method("get_power_count"):
		cantidad = int(sistema_poderes.call("get_power_count"))
	if cantidad > 0:
		var tecla := "Ctrl / Q" if jugador_slot == 1 else "Espacio / E"
		estado_label.text = "🛢️ Bidón listo [%s] x%d" % [tecla, cantidad]
		estado_label.modulate = Color(1.0, 0.86, 0.3)
	else:
		estado_label.text = "🛢️ Sin bidón"
		estado_label.modulate = Color(0.72, 0.76, 0.82)

class_name VehicleCatalog

# Catálogo de vehículos.
# Actualmente existe un único modelo y todos los coches comparten la misma
# física. El catálogo queda preparado para añadir escenas/atributos en el
# futuro, pero no se declaran diferencias que aún no existen.

const VEHICLES := [
	{
		"id": "gt_standard",
		"name": "GT Estándar",
		"description": "Modelo base actual. Todos los vehículos comparten física, sensores y red neuronal.",
		"scene": "res://scenes/Car3D.tscn"
	}
]

static func all() -> Array:
	return VEHICLES.duplicate(true)

static func find_vehicle(id: String) -> Dictionary:
	for vehicle in VEHICLES:
		if String(vehicle["id"]) == id:
			return vehicle.duplicate(true)
	return {}

static func exists(id: String) -> bool:
	return not find_vehicle(id).is_empty()

static func get_scene_path(id: String) -> String:
	var vehicle := find_vehicle(id)
	if vehicle.is_empty():
		return ""
	return String(vehicle.get("scene", ""))

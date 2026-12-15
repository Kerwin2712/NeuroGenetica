class_name VehicleCatalog

# Catálogo de vehículos.
# Todos los modos activos usan VehicleBody3D; Car3D se conserva para comparar
# el comportamiento en TestWorld3D.

const VEHICLES := [
	{
		"id": "gt_standard",
		"name": "GT Estándar",
		"description": "Vehículo 3D con física, sensores y control neuronal.",
		"scene": "res://scenes/vehicle_body_3d.tscn"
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

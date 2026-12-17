extends SceneTree


func _initialize() -> void:
	call_deferred("_ejecutar")


func _ejecutar() -> void:
	var passed := true

	var definition = load("res://resources/powers/oil_trap_power.tres")
	passed = passed and definition != null

	var vehicle_scene := load("res://scenes/vehicle_body_3d.tscn") as PackedScene
	var vehicle = vehicle_scene.instantiate() if vehicle_scene != null else null
	passed = passed and is_instance_valid(vehicle)
	if is_instance_valid(vehicle):
		vehicle.manual_control_slot = 0
		root.add_child(vehicle)
		await process_frame

		passed = passed and vehicle.has_method("try_add_power")
		passed = passed and vehicle.try_add_power("oil_trap")
		passed = passed and vehicle.try_add_power(definition)
		passed = passed and not vehicle.try_add_power("oil_trap")

		var power_system := vehicle.get_node_or_null("VehiclePowerSystem")
		passed = passed and power_system != null
		if power_system != null:
			passed = passed and power_system.get_power_count() == 2
			passed = passed and power_system.has_free_slot() == false

			passed = passed and power_system.try_use_power()
			passed = passed and power_system.get_power_count() == 1
			passed = passed and power_system.try_use_power()
			passed = passed and power_system.get_power_count() == 0

	var pickup_scene := load("res://scenes/power_pickup_base.tscn") as PackedScene
	var pickup = pickup_scene.instantiate() if pickup_scene != null else null
	passed = passed and is_instance_valid(pickup)
	if is_instance_valid(pickup):
		root.add_child(pickup)
		await process_frame
		passed = passed and pickup.get_pickup_logic_enabled() == false

	print("POWER_SYSTEM_TEST_RESULT=%s" % ("PASS" if passed else "FAIL"))
	quit(0 if passed else 1)

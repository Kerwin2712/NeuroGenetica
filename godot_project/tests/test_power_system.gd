extends SceneTree

var all_ok := true


func _initialize() -> void:
	call_deferred("_ejecutar")


func _check(condition: bool, description: String) -> void:
	if condition:
		print("  [OK] ", description)
	else:
		all_ok = false
		push_error("  [FAIL] " + description)


func _ejecutar() -> void:
	var definition = load("res://resources/powers/oil_trap_power.tres")
	_check(definition != null, "El recurso de poder del aceite carga.")

	var carrier := Node3D.new()
	carrier.name = "VehiculoPrueba"
	root.add_child(carrier)
	await process_frame
	var power_system := VehiclePowerSystem.new()
	carrier.add_child(power_system)
	await process_frame

	_check(power_system.try_add_power("oil_trap"), "Se añade un poder identificado por ID.")
	_check(power_system.try_add_power(definition), "Se añade un segundo poder.")
	_check(not power_system.try_add_power("oil_trap"), "El inventario lleno rechaza poderes sin sobrescribir.")
	_check(power_system.get_power_count() == 2, "La capacidad máxima es de dos poderes.")
	_check(not power_system.has_free_slot(), "El inventario lleno no informa espacio libre.")
	_check(power_system.try_use_power(), "El primer poder se ejecuta.")
	_check(power_system.get_power_count() == 1, "El segundo poder permanece en la cola.")
	_check(power_system.try_use_power(), "El segundo poder se ejecuta desde el primer espacio.")
	_check(power_system.get_power_count() == 0, "La cola queda vacía después de usar ambos poderes.")

	var pickup_scene := load(
		"res://scenes/Poderes/Base para poderes/power_pickup_base.tscn"
	) as PackedScene
	_check(pickup_scene != null, "La escena manual de la base universal carga.")
	if pickup_scene != null:
		var pickup = pickup_scene.instantiate()
		root.add_child(pickup)
		await process_frame
		_check(not pickup.get_pickup_logic_enabled(), "La lógica de recogida sigue inactiva.")
		_check(
			pickup.get_node("BaseVisualContainer").get_child_count() == 1,
			"Se conserva el modelo real de la base y no se añade un cilindro."
		)
		_check(
			pickup.get_node("PickupAnchor").get_child_count() == 0,
			"No se genera una esfera temporal sin modelo asignado."
		)

		var pickup_with_model = pickup_scene.instantiate()
		pickup_with_model.set_power_definition(definition)
		root.add_child(pickup_with_model)
		await process_frame
		var anchor := pickup_with_model.get_node("PickupAnchor")
		_check(anchor.get_child_count() == 1, "La escena de bidón se instancia desde PowerDefinition.")
		if anchor.get_child_count() == 1:
			var visual := anchor.get_child(0) as Node3D
			_check(visual != null, "El envoltorio visual es un Node3D.")
			if visual != null:
				_check(visual.scale.is_equal_approx(Vector3.ONE), "La raíz visual conserva escala unitaria.")
				var bidon := visual.get_node_or_null("Bidon") as Node3D
				_check(bidon != null, "La escena visual contiene el GLB del bidón.")
				if bidon != null:
					_check(
						bidon.scale.is_equal_approx(Vector3(0.2, 0.2, 0.2)),
						"El bidón usa escala uniforme 0.2."
					)

	print("POWER_SYSTEM_TEST_RESULT=%s" % ("PASS" if all_ok else "FAIL"))
	quit(0 if all_ok else 1)

extends StaticBody3D
class_name ConcreteBarrier

@export var interaction_profile: Resource

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	if interaction_profile == null:
		var profile_resource := load("res://resources/VehicleInteractionProfiles/concrete_barrier.tres") as Resource
		interaction_profile = profile_resource.duplicate() if profile_resource else null

func get_vehicle_interaction_profile() -> Resource:
	return interaction_profile

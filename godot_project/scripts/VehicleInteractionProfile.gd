extends Resource
class_name VehicleInteractionProfile

@export var damage_enabled: bool = true
@export_range(0.0, 40.0, 0.5) var minimum_speed: float = 6.0
@export_range(0.0, 100.0, 0.5) var damage_base: float = 8.0
@export_range(0.0, 20.0, 0.1) var damage_per_mps: float = 1.2
@export_range(0.0, 100.0, 1.0) var damage_maximum: float = 50.0
@export_range(0.1, 5.0, 0.05) var damage_cooldown: float = 0.75

func calculate_damage(relative_speed: float) -> float:
	if not damage_enabled:
		return 0.0

	var excess: float = max(0.0, relative_speed - minimum_speed)
	var damage: float = damage_base + excess * damage_per_mps
	return min(damage_maximum, damage) if excess > 0.0 else 0.0

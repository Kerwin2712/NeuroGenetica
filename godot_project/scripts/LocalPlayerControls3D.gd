extends RefCounted
class_name LocalPlayerControls3D

enum PlayerSlot {
	JUGADOR_1,
	JUGADOR_2,
}

static func get_move_input(slot: int) -> Dictionary:
	var steer: float = 0.0
	var throttle: float = 0.0

	if slot == PlayerSlot.JUGADOR_1:
		if Input.is_physical_key_pressed(KEY_A):
			steer += 1.0
		if Input.is_physical_key_pressed(KEY_D):
			steer -= 1.0
		if Input.is_physical_key_pressed(KEY_W):
			throttle += 1.0
		if Input.is_physical_key_pressed(KEY_S):
			throttle -= 1.0
	else:
		if Input.is_physical_key_pressed(KEY_LEFT):
			steer += 1.0
		if Input.is_physical_key_pressed(KEY_RIGHT):
			steer -= 1.0
		if Input.is_physical_key_pressed(KEY_UP):
			throttle += 1.0
		if Input.is_physical_key_pressed(KEY_DOWN):
			throttle -= 1.0

	return {
		"steer": steer,
		"throttle": throttle,
	}


static func is_turbo_pressed(slot: int) -> bool:
	if slot == PlayerSlot.JUGADOR_1:
		return Input.is_physical_key_pressed(KEY_SHIFT)
	return Input.is_physical_key_pressed(KEY_M)


static func is_power_pressed(slot: int) -> bool:
	if slot == PlayerSlot.JUGADOR_1:
		return Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_E)
	return Input.is_physical_key_pressed(KEY_CTRL) or Input.is_physical_key_pressed(KEY_Q)


## Tecla de reaparición manual: [R] para el Jugador 1 y [P] para el Jugador 2.
## El Jugador 1 ignora Shift+R para no chocar con el atajo de reinicio.
static func is_respawn_pressed(slot: int) -> bool:
	if slot == PlayerSlot.JUGADOR_1:
		return Input.is_physical_key_pressed(KEY_R) and not Input.is_physical_key_pressed(KEY_SHIFT)
	return Input.is_physical_key_pressed(KEY_P)

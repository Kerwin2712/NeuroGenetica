extends Node3D
class_name AudioVehiculo3D

## Sonido de un vehículo de carreras.
##
## Hereda de `Node3D` para que el `AudioStreamPlayer3D` del impacto herede la
## transformación del vehículo y suene en su posición real.
##
## - Bucle de motor no posicional (`AudioStreamPlayer`) para el jugador, con
##   `pitch_scale` y volumen dinámicos según aceleración, velocidad y turbo.
## - Impacto metálico 3D posicional (`AudioStreamPlayer3D`) para todos los
##   vehículos; se dispara en cada colisión física que causa daño.

const RUTA_MOTOR: String = "res://assets/audio/motor_loop.wav"
const RUTA_IMPACTO: String = "res://assets/audio/sfx_crash_impact.wav"

@export_group("Motor")
@export_range(0.1, 1.0, 0.01) var pitch_motor_min: float = 0.62
@export_range(1.0, 3.0, 0.01) var pitch_motor_max: float = 1.75
@export_range(0.0, 1.0, 0.01) var pitch_extra_turbo: float = 0.25
@export_range(0.0, 0.4, 0.01) var pitch_extra_aceleracion: float = 0.18
@export_range(-60.0, 6.0, 0.5) var volumen_motor_max_db: float = -5.0
@export_range(-60.0, 0.0, 0.5) var volumen_motor_min_db: float = -26.0
@export_range(0.5, 30.0, 0.5) var suavizado_motor: float = 9.0
@export_group("Impacto")
@export_range(-30.0, 6.0, 0.5) var volumen_impacto_db: float = 0.0
@export_range(0.1, 50.0, 0.1) var unidad_impacto: float = 8.0
@export_range(1.0, 500.0, 1.0) var distancia_maxima_impacto: float = 140.0
@export_range(1, 16, 1) var polifonia_impacto: int = 4

var reproductor_motor: AudioStreamPlayer = null
var reproductor_impacto: AudioStreamPlayer3D = null
var _motor_listo: bool = false
var _impacto_listo: bool = false


func _ready() -> void:
	_preparar_motor()
	_preparar_impacto()


func _preparar_motor() -> void:
	var stream_original := load(RUTA_MOTOR) as AudioStreamWAV
	if stream_original == null:
		push_warning("AudioVehiculo3D: no se pudo cargar %s" % RUTA_MOTOR)
		return
	var stream_motor := stream_original.duplicate() as AudioStreamWAV
	stream_motor.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream_motor.loop_begin = 0
	stream_motor.loop_end = int(round(stream_motor.get_length() * float(stream_motor.mix_rate)))
	reproductor_motor = AudioStreamPlayer.new()
	reproductor_motor.name = "MotorLoop"
	reproductor_motor.stream = stream_motor
	reproductor_motor.bus = &"Master"
	reproductor_motor.pitch_scale = pitch_motor_min
	reproductor_motor.volume_db = -80.0
	add_child(reproductor_motor)
	_motor_listo = true


func _preparar_impacto() -> void:
	var stream_impacto := load(RUTA_IMPACTO) as AudioStream
	if stream_impacto == null:
		push_warning("AudioVehiculo3D: no se pudo cargar %s" % RUTA_IMPACTO)
		return
	reproductor_impacto = AudioStreamPlayer3D.new()
	reproductor_impacto.name = "ImpactoMetal3D"
	reproductor_impacto.stream = stream_impacto
	reproductor_impacto.bus = &"Master"
	reproductor_impacto.position = Vector3(0.0, 0.6, 0.0)
	reproductor_impacto.unit_size = unidad_impacto
	reproductor_impacto.max_distance = distancia_maxima_impacto
	reproductor_impacto.max_polyphony = polifonia_impacto
	reproductor_impacto.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	reproductor_impacto.panning_strength = 1.0
	add_child(reproductor_impacto)
	_impacto_listo = true


## Actualiza el bucle de motor. Sólo suena para el jugador mientras está vivo;
## el resto de vehículos conserva su impacto 3D posicional.
## - `velocidad_normalizada`: 0..1 respecto a la velocidad máxima efectiva.
## - `aceleracion`: 0..1 carga de acelerador/empuje del motor.
func actualizar_motor(
	delta: float,
	es_jugador: bool,
	esta_vivo: bool,
	congelado: bool,
	velocidad_normalizada: float,
	aceleracion: float,
	turbo_activo: bool
) -> void:
	if not _motor_listo or reproductor_motor == null:
		return
	if not es_jugador or not esta_vivo:
		detener_motor()
		return
	if not reproductor_motor.playing:
		reproductor_motor.pitch_scale = pitch_motor_min
		reproductor_motor.volume_db = -60.0
		reproductor_motor.play()

	var velocidad := clampf(velocidad_normalizada, 0.0, 1.0)
	var carga := clampf(aceleracion, 0.0, 1.0)
	if congelado:
		velocidad = 0.0
		carga = 0.0
		turbo_activo = false

	var pitch_objetivo := lerpf(pitch_motor_min, pitch_motor_max, velocidad)
	pitch_objetivo += carga * pitch_extra_aceleracion
	if turbo_activo:
		pitch_objetivo += pitch_extra_turbo

	var volumen_objetivo := lerpf(
		volumen_motor_min_db,
		volumen_motor_max_db,
		clampf(velocidad * 0.72 + carga * 0.55, 0.0, 1.0)
	)
	if turbo_activo:
		volumen_objetivo += 3.5
	if congelado:
		velocidad = 0.0
		pitch_objetivo = pitch_motor_min
		volumen_objetivo = volumen_motor_min_db - 4.0

	pitch_objetivo = clampf(pitch_objetivo, 0.35, 2.5)
	volumen_objetivo = clampf(volumen_objetivo, -60.0, 3.0)
	var factor := 1.0 - exp(-suavizado_motor * maxf(delta, 0.0))
	reproductor_motor.pitch_scale = lerpf(reproductor_motor.pitch_scale, pitch_objetivo, factor)
	reproductor_motor.volume_db = lerpf(reproductor_motor.volume_db, volumen_objetivo, factor)


## Detiene el bucle de motor y lo deja en reposo para el siguiente arranque.
func detener_motor() -> void:
	if reproductor_motor == null:
		return
	if reproductor_motor.playing:
		reproductor_motor.stop()
	reproductor_motor.pitch_scale = pitch_motor_min
	reproductor_motor.volume_db = -80.0


## Dispara el impacto metálico 3D. `intensidad` (0..1) modula volumen y tono.
func reproducir_impacto(intensidad: float = 0.5) -> void:
	if not _impacto_listo or reproductor_impacto == null:
		return
	var fuerza := clampf(intensidad, 0.0, 1.0)
	reproductor_impacto.volume_db = lerpf(volumen_impacto_db - 10.0, volumen_impacto_db, fuerza)
	reproductor_impacto.pitch_scale = randf_range(0.88, 1.08) * lerpf(0.94, 1.0, fuerza)
	reproductor_impacto.play()


func motor_sonando() -> bool:
	return reproductor_motor != null and reproductor_motor.playing

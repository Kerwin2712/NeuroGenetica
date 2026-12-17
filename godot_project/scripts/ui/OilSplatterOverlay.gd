extends TextureRect

## Mancha de aceite reutilizable para el HUD.
##
## Esta escena concentra los parámetros visuales de la mancha (textura,
## difuminado y opacidad máxima). Los HUD de las pistas la instancian una vez y
## `OilOverlay.gd` crea una segunda copia independiente para el Jugador 2 en
## pantalla dividida.
##
## El desvanecimiento NO se anima desde el shader: cada instancia usa su propio
## `modulate.a`, de modo que la mancha de un jugador nunca interfiere con la del
## otro. El material del shader se marca como `resource_local_to_scene` para que
## cada instancia tenga su propia copia y pueda ajustar `blur_amount` sin afectar
## a las demás.

## Opacidad máxima de la mancha (0.0 transparente, 1.0 opaco).
@export_range(0.0, 1.0, 0.01) var max_splatter_alpha: float = 0.85

## Intensidad del difuminado aplicada al uniforme `blur_amount` del shader.
@export_range(0.0, 5.0, 0.1) var blur_amount: float = 2.2


func _ready() -> void:
	apply_visual_settings()


## Aplica el difuminado configurado a la copia local del material.
## La llama `OilOverlay.gd` al preparar cada mancha y tras duplicar el material.
func apply_visual_settings() -> void:
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter("blur_amount", blur_amount)

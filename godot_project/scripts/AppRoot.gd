extends Node

# Raíz persistente de la aplicación. Contiene las dos capas de contenido y
# registra el router. No instancia pistas ni vehículos.

@onready var menu_layer: Node = $MenuLayer
@onready var race_layer: Node = $RaceLayer

func _ready() -> void:
	SceneRouter.register_layers(menu_layer, race_layer)
	SceneRouter.show_menu()

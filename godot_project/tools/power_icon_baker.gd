extends Node

@onready var viewport: SubViewport = $SubViewport
@onready var modelo_raiz: Node3D = $SubViewport/Modelo


func generar_icono(ruta_modelo: String, ruta_salida: String) -> bool:
	for hijo in modelo_raiz.get_children():
		hijo.queue_free()

	var recurso = load(ruta_modelo)
	if recurso == null:
		push_error("No se pudo cargar el modelo: " + ruta_modelo)
		return false

	var modelo: Node
	if recurso is PackedScene:
		modelo = (recurso as PackedScene).instantiate()
	elif recurso is Mesh:
		var instancia := MeshInstance3D.new()
		instancia.mesh = recurso
		modelo = instancia
	else:
		push_error("El recurso debe ser PackedScene o Mesh.")
		return false

	modelo_raiz.add_child(modelo)
	await get_tree().process_frame
	await get_tree().process_frame

	var imagen := viewport.get_texture().get_image()
	if imagen == null:
		return false
	var directorio := ruta_salida.get_base_dir()
	if not DirAccess.dir_exists_absolute(directorio):
		DirAccess.make_dir_recursive_absolute(directorio)
	return imagen.save_png(ruta_salida) == OK

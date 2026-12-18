extends Node
## Calidad gráfica ajustable (Baja / Media / Alta). Pensado para Compatibility en equipos y móviles modestos.
##  BAJA : solo estructura y mobiliario (sin detalles ni morralla), sin MSAA, sin sombras.
##  MEDIA: añade detalles (comida, tiradores, vegetación extra, lámparas, tuberías). Sin sombras.
##  ALTA : añade morralla (migas, basura, flores), MSAA 2x y sombra dinámica del sol (una sola luz).
## F9 cambia el nivel durante las pruebas; la elección se guarda en user://graphics.cfg.

enum Level { LOW, MEDIUM, HIGH }

const CFG_PATH: String = "user://graphics.cfg"

signal quality_changed(new_level: int)

@export var level: Level = Level.MEDIUM
@export var persist: bool = true


func _ready() -> void:
	if persist:
		var cfg := ConfigFile.new()
		if cfg.load(CFG_PATH) == OK:
			level = clampi(int(cfg.get_value("graphics", "level", level)), 0, 2) as Level
	# Esperar un frame: el mapa se genera en su _ready y sus mallas aún no existen.
	await get_tree().process_frame
	apply(level)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F9:
		apply(((int(level) + 1) % 3) as Level)


func apply(new_level: int) -> void:
	level = new_level as Level
	var vp: Viewport = get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X if level == Level.HIGH else Viewport.MSAA_DISABLED
	vp.use_debanding = false
	get_tree().call_group("detail_medium", "set_visible", level >= Level.MEDIUM)
	get_tree().call_group("detail_high", "set_visible", level >= Level.HIGH)
	var sun: Node = get_tree().get_first_node_in_group("sun")
	if sun is DirectionalLight3D:
		var d := sun as DirectionalLight3D
		d.shadow_enabled = level == Level.HIGH
		d.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		d.directional_shadow_max_distance = 70.0
	if level == Level.HIGH:
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
	if persist:
		var cfg := ConfigFile.new()
		cfg.set_value("graphics", "level", int(level))
		cfg.save(CFG_PATH)
	quality_changed.emit(int(level))
	print("Calidad gráfica: ", ["BAJA", "MEDIA", "ALTA"][int(level)])

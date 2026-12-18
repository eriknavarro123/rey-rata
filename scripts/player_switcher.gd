extends Node
## Permite jugar desde la escena de preview (main.tscn) con los personajes reales y todas sus habilidades.
## - Desde la cámara libre: 1 = Rata · 2 = Gato · 3 = Dueño (aparecen donde estés mirando, en el suelo).
## - Desde cualquier modo: 7 Rata · 8 Gato · 9 Dueño (el personaje nuevo aparece donde estaba el anterior).
## - 0 vuelve a la cámara libre en el punto donde estabas.
## - F1-F3 y F5-F8 teletransportan al personaje a las mismas zonas que la cámara libre (F4, la vista aérea, no).
## - Quesos y ratas de prueba para recoger, capturar o aspirar: se reinician con Retroceso (trampas incluidas).
##   Se posan sobre lo que haya bajo cada punto (suelo, encimera...) y se omiten si ahí no cabe un personaje,
##   así sobreviven a los cambios del mapa.
## - Una rata capturada se convierte al instante en gato (conversión dinámica; el sistema de partida llegará después).

enum Kind { RAT, OWNER, CAT }

const FreeCam = preload("res://scripts/free_camera.gd")
const RAT_SCENE: PackedScene = preload("res://scenes/players/rat_player.tscn")
const OWNER_SCENE: PackedScene = preload("res://scenes/players/owner_player.tscn")
const CAT_SCENE: PackedScene = preload("res://scenes/players/cat_player.tscn")
const CHEESE_SCENE: PackedScene = preload("res://scenes/props/cheese.tscn")

const KIND_NAMES: Array[String] = ["RATA", "DUEÑO", "GATO"]
## (radio, altura) de la cápsula de cada personaje, en el orden de Kind.
const KIND_DIMS: Array[Vector2] = [Vector2(0.15, 0.4), Vector2(0.35, 1.8), Vector2(0.25, 0.8)]
const KIND_CONTROLS: Array[String] = [
	"WASD mover · Espacio saltar · Shift correr · E recoger queso / mantener para desactivar trampa",
	"WASD mover · 1-4 o rueda: herramientas · Clic usar (mantener clic con la aspiradora)",
	"WASD mover · Espacio saltar · Clic zarpazo · Mantén Q para concentrarte (olfato)",
]

## Quesos de prueba (x, z) repartidos por todo el mapa: cocina, almacén, alas, pasillo y jardín.
const CHEESE_SPOTS: Array[Vector2] = [
	Vector2(-10.0, -12.0), Vector2(-6.0, -13.0), Vector2(-14.0, -8.0), Vector2(-3.0, -6.0), Vector2(-8.0, -4.0),
	Vector2(-12.0, -5.2), Vector2(-5.8, -19.6), Vector2(-3.5, -9.75),
	Vector2(8.0, -8.0), Vector2(14.0, -14.0),
	Vector2(-26.0, -2.0), Vector2(-28.0, -10.0), Vector2(-16.0, -25.0), Vector2(0.0, -23.0), Vector2(13.5, -25.5),
	Vector2(24.0, -3.0), Vector2(26.0, -8.0),
	Vector2(10.0, 14.0), Vector2(0.0, 19.0), Vector2(-25.0, 4.5), Vector2(16.0, 23.0), Vector2(24.0, 5.0),
]

## Ratas de prueba quietas (chillan, dejan estela de olor y se pueden capturar).
const DUMMY_RAT_SPOTS: Array[Vector2] = [
	Vector2(-8.0, -8.0), Vector2(-14.5, -9.5), Vector2(-5.5, -15.5), Vector2(-26.0, -6.0),
]

## Un Dueño y un gato de adorno (quietos, sin controlar) para ver sus modelos desde fuera: el cuerpo del Dueño
## solo lo ven los demás jugadores. Los controlables aparecen con 8 (gato) y 9 (Dueño).
const DUMMY_OWNER_SPOT: Vector2 = Vector2(-8.0, -12.2)
const DUMMY_CAT_SPOT: Vector2 = Vector2(-5.0, -12.2)

@export var free_cam_path: NodePath = ^"../DebugFreeCam"
@export var map_path: NodePath = ^"../Map"
@export var spawn_test_props: bool = true

var _free_cam: CharacterBody3D
var _map: Node3D
var _player: Node3D
var _kind: int = -1
var _in_player_mode: bool = false
var _free_cam_layer: int = 1
var _dummies: Array[Node3D] = []
var _help_layer: CanvasLayer
var _help: Label


func _ready() -> void:
	_free_cam = get_node_or_null(free_cam_path) as CharacterBody3D
	_map = get_node_or_null(map_path) as Node3D
	if _free_cam != null:
		_free_cam.connect("play_requested", spawn_player_named)
	_build_help()
	if spawn_test_props:
		_spawn_props_when_ready()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_7:
			spawn_player(Kind.RAT)
		KEY_8:
			spawn_player(Kind.CAT)
		KEY_9:
			spawn_player(Kind.OWNER)
		KEY_0:
			return_to_free_cam()
		KEY_BACKSPACE:
			_reset_props()
		KEY_F1, KEY_F2, KEY_F3, KEY_F5, KEY_F6, KEY_F7, KEY_F8:
			if is_instance_valid(_player):
				_teleport_player(event.keycode)


func is_playing() -> bool:
	return is_instance_valid(_player)


func spawn_player_named(who: String) -> void:
	match who:
		"rat":
			spawn_player(Kind.RAT)
		"owner":
			spawn_player(Kind.OWNER)
		"cat":
			spawn_player(Kind.CAT)


## Crea el personaje controlado por este jugador. Sin `pos` aparece donde estaba el personaje anterior
## o, desde la cámara libre, en el suelo bajo ella (si no cabe, en su punto de aparición del mapa).
func spawn_player(kind: int, pos: Variant = null, yaw: float = 0.0) -> Node3D:
	var world := get_parent() as Node3D
	if world == null:
		return null
	var spawn_pos: Vector3
	var spawn_yaw: float = yaw
	if pos is Vector3:
		spawn_pos = pos
	else:
		var pose: Dictionary = _current_pose(kind)
		spawn_pos = pose["pos"]
		spawn_yaw = pose["yaw"]
	_enter_player_mode()
	_clear_player()
	var player: Node3D = _scene_for(kind).instantiate()
	player.set("is_local", true)
	world.add_child(player)
	player.global_position = spawn_pos
	player.rotation.y = spawn_yaw
	if kind == Kind.RAT:
		player.connect("captured", _on_rat_captured)
	_player = player
	_kind = kind
	_update_help()
	return player


func return_to_free_cam() -> void:
	if _free_cam == null or not _in_player_mode:
		return
	var pos: Vector3 = _free_cam.global_position
	var yaw: float = _free_cam.rotation.y
	if is_instance_valid(_player):
		pos = _player.global_position + Vector3.UP * 1.8
		yaw = _player.global_rotation.y
	_clear_player()
	_in_player_mode = false
	_free_cam.collision_layer = _free_cam_layer
	_free_cam.process_mode = Node.PROCESS_MODE_INHERIT
	var hud := _free_cam.get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = true
	_free_cam.global_position = pos
	_free_cam.rotation.y = yaw
	_free_cam.velocity = Vector3.ZERO
	var head := _free_cam.get_node_or_null("Head") as Camera3D
	if head != null:
		head.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_update_help()


# --------------------------------------------------------------------------- cambio de modo
func _enter_player_mode() -> void:
	if _free_cam != null and not _in_player_mode:
		# La cápsula de la cámara libre no debe estorbar a los personajes ni a sus rayos (linterna, trampas...).
		_free_cam_layer = _free_cam.collision_layer
		_free_cam.collision_layer = 0
		_free_cam.process_mode = Node.PROCESS_MODE_DISABLED
		var hud := _free_cam.get_node_or_null("HUD") as CanvasLayer
		if hud != null:
			hud.visible = false
	_in_player_mode = true
	# Si venías de la vista aérea, los techos estaban ocultos.
	get_tree().call_group("ceiling", "set_visible", true)


func _clear_player() -> void:
	if is_instance_valid(_player):
		_player.queue_free()
	_player = null


func _scene_for(kind: int) -> PackedScene:
	match kind:
		Kind.RAT:
			return RAT_SCENE
		Kind.OWNER:
			return OWNER_SCENE
	return CAT_SCENE


# --------------------------------------------------------------------------- posiciones
func _current_pose(kind: int) -> Dictionary:
	var pos: Vector3 = _fallback_spawn(kind)
	var yaw: float = 0.0
	if is_instance_valid(_player):
		pos = _player.global_position
		yaw = _player.global_rotation.y
	elif _free_cam != null:
		var found: Variant = _floor_below(_free_cam.global_position)
		if found is Vector3:
			pos = found
			yaw = _free_cam.rotation.y
	var dims: Vector2 = KIND_DIMS[kind]
	if not _capsule_fits(pos, dims.x, dims.y):
		return {"pos": _fallback_spawn(kind), "yaw": 0.0}
	return {"pos": pos, "yaw": yaw}


func _fallback_spawn(kind: int) -> Vector3:
	match kind:
		Kind.RAT:
			return _marker_pos("RatSpawn_01")
		Kind.OWNER:
			return _marker_pos("OwnerSpawn")
	return _marker_pos("OwnerSpawn") + Vector3(1.5, 0.0, 1.0)


func _marker_pos(marker_name: String) -> Vector3:
	if _map == null:
		return Vector3(0.0, 0.05, 0.0)
	var marker := _map.get_node_or_null("Markers/" + marker_name) as Node3D
	if marker == null:
		return Vector3(0.0, 0.05, 0.0)
	return marker.global_position


func _excluded() -> Array[RID]:
	var rids: Array[RID] = []
	if _free_cam != null:
		rids.append(_free_cam.get_rid())
	return rids


## Suelo bajo un punto (null si no hay, o si lo que hay debajo es el techo del edificio).
func _floor_below(p: Vector3) -> Variant:
	var world := get_parent() as Node3D
	if world == null:
		return null
	var query := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.1, p + Vector3.DOWN * 8.0, 1, _excluded())
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var point: Vector3 = hit["position"]
	if point.y > 4.0:
		return null
	return point + Vector3.UP * 0.05


## ¿Cabe una cápsula (pies en `feet`) sin chocar con el mapa?
func _capsule_fits(feet: Vector3, radius: float, height: float) -> bool:
	var world := get_parent() as Node3D
	if world == null:
		return true
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (height * 0.5 + 0.06))
	query.collision_mask = 1
	query.exclude = _excluded()
	return world.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Punto (x, z) -> posición sobre lo que haya debajo (suelo, encimera, bancal...). null si no hay o si no cabe.
func _place_on_surface(spot: Vector2, radius: float, height: float) -> Variant:
	var found: Variant = _floor_below(Vector3(spot.x, 1.7, spot.y))
	if not (found is Vector3):
		return null
	var feet: Vector3 = found
	if not _capsule_fits(feet, radius, height):
		return null
	return feet


func _teleport_player(key: Key) -> void:
	var tp: Array = FreeCam.TELEPORTS[key]
	var target: Vector3 = tp[0]
	var found: Variant = _floor_below(target)
	var feet: Vector3 = found if found is Vector3 else Vector3(target.x, 0.05, target.z)
	_player.global_position = feet
	_player.rotation.y = tp[1]
	_player.set("velocity", Vector3.ZERO)


# --------------------------------------------------------------------------- captura -> gato
func _on_rat_captured(rat: Node3D, by: Node3D) -> void:
	var was_local: bool = rat.get("is_local")
	var pos: Vector3 = rat.global_position
	var yaw: float = rat.global_rotation.y
	rat.queue_free()
	if not was_local:
		return
	# Una rata capturada dentro de un conducto no deja sitio al gato: aparece junto a quien la capturó.
	var cat_dims: Vector2 = KIND_DIMS[Kind.CAT]
	if not _capsule_fits(pos, cat_dims.x, cat_dims.y) and is_instance_valid(by):
		var side: Vector3 = by.global_basis.x * 0.9
		for offset in [side, -side, Vector3.ZERO]:
			pos = by.global_position + offset
			if _capsule_fits(pos, cat_dims.x, cat_dims.y):
				break
	spawn_player(Kind.CAT, pos, yaw)


# --------------------------------------------------------------------------- quesos y ratas de prueba
func _spawn_props_when_ready() -> void:
	# El mapa y sus colisiones se crean en este mismo fotograma: hay que esperar a la física para consultarlas.
	await get_tree().physics_frame
	await get_tree().physics_frame
	_reset_props()


func _reset_props() -> void:
	var world := get_parent() as Node3D
	if world == null:
		return
	for group in ["cheese", "glue_trap"]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	for dummy in _dummies:
		if is_instance_valid(dummy):
			dummy.queue_free()
	_dummies.clear()
	var rat_dims: Vector2 = KIND_DIMS[Kind.RAT]
	for spot in CHEESE_SPOTS:
		var feet: Variant = _place_on_surface(spot, rat_dims.x, rat_dims.y)
		if feet is Vector3:
			var cheese: Node3D = CHEESE_SCENE.instantiate()
			world.add_child(cheese)
			cheese.global_position = feet
	for spot in DUMMY_RAT_SPOTS:
		var feet: Variant = _place_on_surface(spot, rat_dims.x, rat_dims.y)
		if feet is Vector3:
			var rat: Node3D = RAT_SCENE.instantiate()
			rat.set("is_local", false)
			world.add_child(rat)
			rat.global_position = feet
			rat.connect("captured", _on_rat_captured)
			_dummies.append(rat)
	var figures: Array = [[OWNER_SCENE, DUMMY_OWNER_SPOT, KIND_DIMS[Kind.OWNER]], [CAT_SCENE, DUMMY_CAT_SPOT, KIND_DIMS[Kind.CAT]]]
	for figure_data in figures:
		var figure_dims: Vector2 = figure_data[2]
		var figure_feet: Variant = _place_on_surface(figure_data[1], figure_dims.x, figure_dims.y)
		if figure_feet is Vector3:
			var figure: Node3D = (figure_data[0] as PackedScene).instantiate()
			figure.set("is_local", false)
			world.add_child(figure)
			figure.global_position = figure_feet
			_dummies.append(figure)


# --------------------------------------------------------------------------- ayuda en pantalla
func _build_help() -> void:
	_help_layer = CanvasLayer.new()
	_help_layer.layer = 10
	_help_layer.visible = false
	_help = Label.new()
	_help.position = Vector2(12.0, 12.0)
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_color_override("font_outline_color", Color.BLACK)
	_help.add_theme_constant_override("outline_size", 5)
	_help_layer.add_child(_help)
	add_child(_help_layer)


func _update_help() -> void:
	_help_layer.visible = is_playing()
	if not is_playing():
		return
	_help.text = "JUGANDO COMO %s  ·  7 Rata · 8 Gato · 9 Dueño · 0 cámara libre\nF1-F3 y F5-F8 teletransporte · Retroceso reiniciar quesos y ratas · F9 calidad gráfica · Esc libera el ratón\n%s" % [KIND_NAMES[_kind], KIND_CONTROLS[_kind]]

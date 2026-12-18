extends Node3D
## Escena de pruebas de la Fase 2 (herramienta de desarrollo; no forma parte del juego final).
##   7 Rata · 8 Gato · 9 Dueño · Retroceso reiniciar quesos, trampas y ratas de prueba · F9 calidad gráfica.
## Una rata capturada se convierte al instante en gato en el mismo sitio (la conversión definitiva
## la gestionará el sistema de partida en una fase posterior).

enum Kind { RAT, OWNER, CAT }

const RAT_SCENE: PackedScene = preload("res://scenes/players/rat_player.tscn")
const OWNER_SCENE: PackedScene = preload("res://scenes/players/owner_player.tscn")
const CAT_SCENE: PackedScene = preload("res://scenes/players/cat_player.tscn")
const CHEESE_SCENE: PackedScene = preload("res://scenes/props/cheese.tscn")

## Quesos de prueba: suelo y encimeras de la cocina y un rincón del jardín (cerca de la salida de las ratas).
const CHEESE_SPOTS: Array[Vector3] = [
	Vector3(-10.0, 0.0, -12.0),
	Vector3(-6.0, 0.0, -13.0),
	Vector3(-14.0, 0.0, -8.0),
	Vector3(-3.0, 0.0, -6.0),
	Vector3(-8.0, 0.0, -4.0),
	Vector3(-12.0, 0.86, -5.2),
	Vector3(-5.8, 0.86, -19.6),
	Vector3(-3.5, 0.86, -9.75),
	Vector3(12.5, 0.0, 17.5),
	Vector3(15.0, 0.0, 14.5),
	Vector3(10.0, 0.0, 15.0),
	Vector3(17.0, 0.0, 13.0),
]

## Ratas de prueba quietas (squeak, estela de olor y capturables).
const DUMMY_RAT_SPOTS: Array[Vector3] = [
	Vector3(-8.0, 0.05, -8.0),
	Vector3(-12.5, 0.05, -11.0),
	Vector3(-4.0, 0.05, -14.0),
]

var _local: Node3D
var _dummies: Array[Node3D] = []

@onready var _map: Node3D = $Map


func _ready() -> void:
	# Sin red Godot no tiene peer y is_server() / get_unique_id() dan error (quesos y trampas no funcionan).
	# Con un peer offline: is_server() = true, id = 1, sin otros peers. Debe ir antes de crear nada.
	if not multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_world()
	spawn_player(Kind.RAT)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_7:
				spawn_player(Kind.RAT)
			KEY_8:
				spawn_player(Kind.CAT)
			KEY_9:
				spawn_player(Kind.OWNER)
			KEY_BACKSPACE:
				_reset_world()


## Crea un personaje controlado por este jugador. `pos` (Vector3) y `yaw` opcionales; por defecto, su punto de aparición.
func spawn_player(kind: int, pos: Variant = null, yaw: float = 0.0) -> Node3D:
	if is_instance_valid(_local):
		_local.queue_free()
	var scene: PackedScene
	var spawn: Vector3
	match kind:
		Kind.RAT:
			scene = RAT_SCENE
			spawn = _marker_pos("RatSpawn_01")
		Kind.OWNER:
			scene = OWNER_SCENE
			spawn = _marker_pos("OwnerSpawn")
		_:
			scene = CAT_SCENE
			spawn = _marker_pos("OwnerSpawn") + Vector3(1.5, 0.0, 1.0)
	if pos is Vector3:
		spawn = pos
	var player: Node3D = scene.instantiate()
	player.set("is_local", true)
	add_child(player)
	player.global_position = spawn
	player.rotation.y = yaw
	if kind == Kind.RAT:
		player.connect("captured", _on_rat_captured)
	_local = player
	return player


func _marker_pos(marker_name: String) -> Vector3:
	return (_map.get_node("Markers/" + marker_name) as Node3D).global_position


func _reset_world() -> void:
	for group in ["cheese", "glue_trap"]:
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	for dummy in _dummies:
		if is_instance_valid(dummy):
			dummy.queue_free()
	_dummies.clear()
	for spot in CHEESE_SPOTS:
		var cheese: Node3D = CHEESE_SCENE.instantiate()
		add_child(cheese)
		cheese.global_position = spot
	for spot in DUMMY_RAT_SPOTS:
		var rat: Node3D = RAT_SCENE.instantiate()
		rat.set("is_local", false)
		add_child(rat)
		rat.global_position = spot
		rat.connect("captured", _on_rat_captured)
		_dummies.append(rat)


func _on_rat_captured(rat: Node3D, _by: Node3D) -> void:
	var was_local: bool = rat.get("is_local")
	var pos: Vector3 = rat.global_position
	var yaw: float = rat.global_rotation.y
	rat.queue_free()
	if was_local:
		# Conversión dinámica: el jugador de la rata capturada pasa a controlar un gato.
		spawn_player(Kind.CAT, pos, yaw)

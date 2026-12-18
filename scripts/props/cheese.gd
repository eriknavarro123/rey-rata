extends Area3D
## Queso recogible. Capa de colisión 4 (interactuable). Una rata lo recoge pulsando E a su lado.
## Para que se vea y se identifique de lejos tiene un aura amarilla (haz de luz con base ancha que late, ver
## shaders/cheese_aura.gdshader), gira y flota. La animación solo corre mientras el queso está en pantalla.
##
## En red lo decide el servidor: la rata pide recogerlo (RPC), el servidor comprueba que está cerca y que nadie se
## lo ha llevado, avisa a todos los peers (se apaga el aura) y suma el queso a la rata que lo recogió. El servidor
## elimina después el nodo y su baja se replica (lo creó un MultiplayerSpawner).
## Sin red (escena de preview) funciona en local como siempre.

signal collected(cheese: Node3D, by: Node3D)

@export var value: int = 1
@export var spin_speed: float = 1.4
@export var bob_height: float = 0.035
## Distancia máxima (m) entre la rata y el queso para que el servidor acepte la recogida.
@export var max_pickup_distance: float = 2.2

var _taken: bool = false
var _t: float = 0.0
var _mesh_rest_y: float = 0.0

@onready var _mesh: MeshInstance3D = $Mesh
@onready var _aura: MeshInstance3D = $Aura
@onready var _notifier: VisibleOnScreenNotifier3D = $Notifier


func _ready() -> void:
	add_to_group("cheese")
	_t = randf() * TAU
	_mesh_rest_y = _mesh.position.y
	set_process(false)
	_notifier.screen_entered.connect(set_process.bind(true))
	_notifier.screen_exited.connect(set_process.bind(false))


func _process(delta: float) -> void:
	_t += delta
	_mesh.rotation.y += delta * spin_speed
	_mesh.position.y = _mesh_rest_y + sin(_t * 2.2) * bob_height


## Devuelve cuántos quesos suma la rata AHORA (0 si ya lo cogió otra, o si es un cliente de red: en ese caso el
## servidor le avisará con _net_collected y se los sumará entonces).
func collect(by: Node3D) -> int:
	if _taken:
		return 0
	if not multiplayer.is_server():
		rpc_id(1, "_request_collect")
		return 0
	var peer: int = 1
	if by != null:
		peer = by.get_multiplayer_authority()
	return _collect_on_server(peer)


## Solo servidor (o escena sin red).
func _collect_on_server(peer: int) -> int:
	_apply_collected()
	# El cupo global de quesos de la partida lo lleva GameManager (solo existe en game.tscn).
	var manager: Node = get_tree().get_first_node_in_group("game_manager")
	if manager != null:
		manager.call("register_cheese", value, peer)
	if not multiplayer.get_peers().is_empty():
		rpc("_net_collected", peer)
	return value if peer == multiplayer.get_unique_id() else 0


@rpc("any_peer", "call_remote", "reliable")
func _request_collect() -> void:
	if not multiplayer.is_server() or _taken:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	var rat: Node3D = _find_rat(sender)
	if rat == null or rat.global_position.distance_to(global_position) > max_pickup_distance:
		return
	_collect_on_server(sender)


## En los clientes: el servidor confirma la recogida. La rata que lo cogió suma el queso en su propio peer.
@rpc("authority", "call_remote", "reliable")
func _net_collected(peer: int) -> void:
	_apply_collected()
	if peer == multiplayer.get_unique_id():
		var rat: Node3D = _find_rat(peer)
		if rat != null:
			rat.call("add_cheese", value)


func _find_rat(peer: int) -> Node3D:
	for rat in get_tree().get_nodes_in_group("rats"):
		if int(rat.get("peer_id")) == peer:
			return rat as Node3D
	return null


func _apply_collected() -> void:
	if _taken:
		return
	_taken = true
	# Deja de ser interactuable al instante, aunque el efecto dure unos instantes más.
	remove_from_group("cheese")
	set_deferred("monitorable", false)
	collected.emit(self, null)
	_play_pop()


## El queso desaparece y el aura se expande y se apaga; después el servidor libera el nodo.
## (El material del aura es compartido por todos los quesos, así que solo se anima la escala de este nodo.)
func _play_pop() -> void:
	set_process(false)
	_mesh.visible = false
	var tween := create_tween()
	tween.tween_property(_aura, "scale", Vector3(2.2, 1.4, 2.2), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_callback(_aura.hide)
	if multiplayer.is_server():
		get_tree().create_timer(0.3).timeout.connect(queue_free)

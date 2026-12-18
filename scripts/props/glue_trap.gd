extends Area3D
## Trampa de pegamento. La coloca el Dueño. Una rata que la pisa queda pegada unos segundos (rat.stick) y la trampa
## se gasta. Una rata puede sabotearla manteniendo E 2 s a su lado (disarm).
## Capa de colisión 4 (interactuable); detecta ratas con su máscara (capa 2).
##
## En red todo lo decide el servidor: solo él detecta la pisada (con las copias de las ratas), avisa a los demás de que
## se ha gastado y valida los sabotajes. Quien se queda pegado es el jugador de esa rata (stick se reenvía por RPC).
## La crea y la elimina el servidor (MultiplayerSpawner), así que su alta y baja llegan a todos los peers.

signal triggered(trap: Node3D, rat: Node3D)
signal disarmed(trap: Node3D, by: Node3D)

@export var stick_duration: float = 3.5
## Una trampa gastada desaparece sola pasado este tiempo.
@export var spent_lifetime: float = 6.0
## Distancia máxima (m) entre la rata y la trampa para que el servidor acepte un sabotaje.
@export var max_disarm_distance: float = 2.5

var is_armed: bool = true
## Peer del Dueño que la colocó (cada Dueño tiene su límite de trampas simultáneas).
var placed_by: int = 0

@onready var _mesh: MeshInstance3D = $Mesh


func _ready() -> void:
	add_to_group("glue_trap")
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	# Solo el servidor (o la escena sin red) decide quién pisa la trampa.
	if not multiplayer.is_server() or not is_armed:
		return
	if body.is_in_group("rats") and body.has_method("stick"):
		is_armed = false
		body.call("stick", stick_duration)
		triggered.emit(self, body)
		_show_spent()
		if not multiplayer.get_peers().is_empty():
			rpc("_net_spent")
		get_tree().create_timer(spent_lifetime).timeout.connect(_expire)


## Los clientes ven la trampa gastada cuando el servidor lo comunica.
@rpc("authority", "call_remote", "reliable")
func _net_spent() -> void:
	is_armed = false
	_show_spent()


## La rata que la sabotea (mantener E 2 s). Devuelve true si se ha desactivado en este momento.
## En un cliente solo envía la petición: el servidor comprueba la distancia y la elimina para todos.
func disarm(by: Node3D) -> bool:
	if not is_armed:
		return false
	if not multiplayer.is_server():
		rpc_id(1, "_request_disarm")
		return false
	return _disarm_on_server(by)


func _disarm_on_server(by: Node3D) -> bool:
	if not is_armed:
		return false
	is_armed = false
	disarmed.emit(self, by)
	queue_free()
	return true


@rpc("any_peer", "call_remote", "reliable")
func _request_disarm() -> void:
	if not multiplayer.is_server() or not is_armed:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	for rat in get_tree().get_nodes_in_group("rats"):
		if int(rat.get("peer_id")) == sender:
			if (rat as Node3D).global_position.distance_to(global_position) <= max_disarm_distance:
				_disarm_on_server(rat as Node3D)
			return


func _expire() -> void:
	if is_instance_valid(self) and not is_queued_for_deletion():
		queue_free()


func _show_spent() -> void:
	var base := _mesh.get_active_material(0) as StandardMaterial3D
	if base == null:
		return
	var spent: StandardMaterial3D = base.duplicate()
	spent.albedo_color = Color(0.45, 0.42, 0.38, 1.0)
	spent.emission_enabled = false
	_mesh.material_override = spent

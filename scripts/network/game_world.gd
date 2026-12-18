extends Node3D
## Escena de partida en red (game.tscn). Todos los peers la cargan; solo el servidor decide qué se crea.
## - PlayerSpawner (MultiplayerSpawner): crea Dueño, ratas y gatos con spawn_function, asignando a cada personaje la
##   autoridad de su jugador (set_multiplayer_authority) y replicando altas y bajas a todos los peers.
## - PropSpawner: quesos y trampas, que el servidor crea y destruye.
## - GameState: marcador (ratas vivas, gatos, Dueño). GameManager: reglas (tiempo, quesos, puerta, final).
## - Al empezar se SORTEA quién es el Dueño entre todos los jugadores (el anfitrión también puede ser rata). Siempre
##   hay uno: si el Dueño se desconecta a mitad de partida, otro jugador ocupa su lugar (_promote_new_owner).
## - Conversión dinámica: convert_rat_to_cat() elimina la rata capturada y crea un gato para ese mismo jugador.

const RAT_SCENE: PackedScene = preload("res://scenes/players/rat_player.tscn")
const OWNER_SCENE: PackedScene = preload("res://scenes/players/owner_player.tscn")
const CAT_SCENE: PackedScene = preload("res://scenes/players/cat_player.tscn")
const CHEESE_SCENE: PackedScene = preload("res://scenes/props/cheese.tscn")
const TRAP_SCENE: PackedScene = preload("res://scenes/props/glue_trap.tscn")

## Quesos (x, z) elegidos a mano (encimeras, mesas...). Se posan sobre lo que haya debajo y se omiten si ahí no cabe una rata.
const CHEESE_SPOTS: Array[Vector2] = [
	Vector2(-10.0, -12.0), Vector2(-6.0, -13.0), Vector2(-14.0, -8.0), Vector2(-3.0, -6.0), Vector2(-8.0, -4.0),
	Vector2(-12.0, -5.2), Vector2(-5.8, -19.6), Vector2(-3.5, -9.75),
	Vector2(8.0, -8.0), Vector2(14.0, -14.0),
	Vector2(-26.0, -2.0), Vector2(-28.0, -10.0), Vector2(-16.0, -25.0), Vector2(0.0, -23.0), Vector2(13.5, -25.5),
	Vector2(24.0, -3.0), Vector2(26.0, -8.0),
	Vector2(10.0, 14.0), Vector2(0.0, 19.0), Vector2(-25.0, 4.5), Vector2(16.0, 23.0), Vector2(24.0, 5.0),
]

## Zonas (x, z) donde se reparten quesos al azar: dentro de la casa (z < 0) y en el jardín (z > 0).
const CHEESE_ZONE_HOUSE: Rect2 = Rect2(-30.5, -29.0, 61.0, 28.4)
const CHEESE_ZONE_GARDEN: Rect2 = Rect2(-30.5, 1.0, 61.0, 28.0)

var _next_prop_id: int = 0
var _refresh_timer: float = 0.0
var _owner_name: String = "-"
var _rats_start: int = 0

@onready var _map: Node3D = $Map
@onready var _player_spawner: MultiplayerSpawner = $PlayerSpawner
@onready var _prop_spawner: MultiplayerSpawner = $PropSpawner
@onready var _state: Node = $GameState
@onready var _manager: Node = $GameManager


func _ready() -> void:
	# Deben estar puestas en TODOS los peers antes de que llegue cualquier mensaje de alta.
	_player_spawner.spawn_function = _spawn_player
	_prop_spawner.spawn_function = _spawn_prop
	var net: Node = get_node("/root/NetworkManager")
	if not bool(net.get("in_game")):
		# game.tscn abierta directamente desde el editor: sala de un solo jugador para probar.
		net.call("start_solo_debug")
	net.call("register_game", self)


func _process(delta: float) -> void:
	# Red de seguridad: el servidor recalcula el marcador una vez por segundo aunque se haya perdido algún evento.
	if not multiplayer.is_server():
		return
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = 1.0
		refresh_state()


# --------------------------------------------------------------------------- creación (servidor)
## Sortea el Dueño entre todos los jugadores de la sala y coloca al resto como ratas en los puntos de aparición del jardín.
func server_spawn_all(roster: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	# Deja pasar un fotograma de física para que las colisiones del mapa estén listas para consultar.
	await get_tree().physics_frame
	var ids: Array = roster.keys()
	if ids.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	# Exactamente un Dueño, elegido al azar entre TODOS los jugadores (el anfitrión incluido).
	var owner_id: int = int(ids[rng.randi_range(0, ids.size() - 1)])
	var spawns: Array[Vector3] = _rat_spawn_points()
	var rat_index: int = 0
	for id in ids:
		var peer: int = int(id)
		var info: Dictionary = roster[id]
		var player_name: String = str(info.get("name", "Jugador"))
		if peer == owner_id:
			_owner_name = player_name
			_spawn_character("owner", peer, _marker_pos("OwnerSpawn"), 0.0, player_name)
		else:
			var ring: int = rat_index / spawns.size()
			var pos: Vector3 = spawns[rat_index % spawns.size()] + Vector3(0.0, 0.0, -0.8 * float(ring))
			_spawn_character("rat", peer, pos, 0.0, player_name)
			rat_index += 1
	_rats_start = rat_index
	# Reglas: el cupo de quesos y el tiempo dependen de cuántas ratas hay al empezar (ver game_manager.gd).
	_manager.call("start_match", rat_index, ids.size())
	var placed: int = _spawn_cheeses(int(_manager.call("cheese_to_spawn")))
	_manager.call("limit_required", placed)
	refresh_state()
	get_node("/root/NetworkManager").call("announce", "%s es el Dueño de la casa" % _owner_name)
	print("[GameWorld] Dueño sorteado: %s (peer %d) · ratas: %d · quesos colocados: %d" % [_owner_name, owner_id, rat_index, placed])


func _spawn_character(kind: String, peer: int, pos: Vector3, yaw: float, display: String) -> Node:
	return _player_spawner.spawn({"kind": kind, "peer": peer, "pos": pos, "yaw": yaw, "name": display})


## Se ejecuta en TODOS los peers cuando el servidor da de alta un personaje: lo construye y le da su autoridad.
func _spawn_player(data: Variant) -> Node:
	var kind: String = data["kind"]
	var peer: int = data["peer"]
	var scene: PackedScene = RAT_SCENE
	match kind:
		"owner":
			scene = OWNER_SCENE
		"cat":
			scene = CAT_SCENE
	var node := scene.instantiate() as Node3D
	node.name = "%s_%d" % [kind, peer]
	node.set("peer_id", peer)
	node.set("display_name", str(data["name"]))
	node.set("is_networked", true)
	node.set("is_local", peer == multiplayer.get_unique_id())
	node.position = data["pos"]
	node.rotation.y = data["yaw"]
	# El jugador que controla el personaje es su autoridad: simula su movimiento y el Synchronizer lo replica.
	node.set_multiplayer_authority(peer)
	return node


func _spawn_prop(data: Variant) -> Node:
	var kind: String = data["kind"]
	var scene: PackedScene = TRAP_SCENE
	if kind == "cheese":
		scene = CHEESE_SCENE
	var node := scene.instantiate() as Node3D
	node.name = "%s_%d" % [kind, int(data["id"])]
	node.position = data["pos"]
	node.rotation.y = data["yaw"]
	if kind == "trap":
		# Qué Dueño la colocó: cada Dueño tiene su límite de trampas simultáneas.
		node.set("placed_by", int(data["by"]))
	return node


## Solo servidor. `placed_by` es el peer del Dueño que la coloca.
func spawn_trap(pos: Vector3, yaw: float, placed_by: int) -> Node3D:
	if not multiplayer.is_server():
		return null
	_next_prop_id += 1
	return _prop_spawner.spawn({"kind": "trap", "id": _next_prop_id, "pos": pos, "yaw": yaw, "by": placed_by}) as Node3D


## Trampas vivas colocadas por ese Dueño.
func count_traps(peer: int) -> int:
	var count: int = 0
	for trap in get_tree().get_nodes_in_group("glue_trap"):
		if int(trap.get("placed_by")) == peer and not trap.is_queued_for_deletion():
			count += 1
	return count


## Reparte `total` quesos: primero los puntos elegidos a mano (encimeras, mesas...) y después al azar por el suelo,
## con más peso dentro de la casa (65 %) que en el jardín (35 %). Devuelve cuántos ha podido colocar.
func _spawn_cheeses(total: int) -> int:
	var placed: Array[Vector3] = []
	var avoid: Array[Vector3] = _rat_spawn_points()
	avoid.append(_marker_pos("OwnerSpawn"))
	avoid.append(_marker_pos("ExitGate"))
	for spot in CHEESE_SPOTS:
		if placed.size() >= total:
			break
		var feet: Variant = _place_on_surface(spot, 0.15, 0.4)
		if feet is Vector3 and _far_from(feet, placed, 1.2):
			_add_cheese(feet)
			placed.append(feet)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var inside_quota: int = roundi(float(total) * 0.65)
	var inside_count: int = 0
	for p in placed:
		if p.z < 0.0:
			inside_count += 1
	var attempts: int = 0
	while placed.size() < total and attempts < total * 60:
		attempts += 1
		var zone: Rect2 = CHEESE_ZONE_HOUSE if inside_count < inside_quota else CHEESE_ZONE_GARDEN
		var spot := Vector2(rng.randf_range(zone.position.x, zone.end.x), rng.randf_range(zone.position.y, zone.end.y))
		# Al azar solo a ras de suelo (alcanzable sin saltar); las encimeras están en la lista elegida a mano.
		var feet: Variant = _place_on_surface(spot, 0.15, 0.4, 0.35)
		if not (feet is Vector3):
			continue
		if not _far_from(feet, placed, 1.8) or not _far_from(feet, avoid, 6.0):
			continue
		_add_cheese(feet)
		placed.append(feet)
		if (feet as Vector3).z < 0.0:
			inside_count += 1
	return placed.size()


func _add_cheese(feet: Vector3) -> void:
	_next_prop_id += 1
	_prop_spawner.spawn({"kind": "cheese", "id": _next_prop_id, "pos": feet, "yaw": 0.0})


## ¿El punto está al menos a `min_dist` metros (en planta) de todos los de la lista?
func _far_from(point: Vector3, others: Array[Vector3], min_dist: float) -> bool:
	var limit: float = min_dist * min_dist
	for other in others:
		var dx: float = point.x - other.x
		var dz: float = point.z - other.z
		if dx * dx + dz * dz < limit:
			return false
	return true


# --------------------------------------------------------------------------- consulta de personajes
## Personaje de un jugador dentro de un grupo ("rats", "cats", "owner", "hunters", "players"). null si no existe.
func get_player(peer: int, group: String) -> Node3D:
	for node in get_tree().get_nodes_in_group(group):
		if int(node.get("peer_id")) == peer and not node.is_queued_for_deletion():
			return node as Node3D
	return null


# --------------------------------------------------------------------------- conversión rata -> gato
## Solo servidor. Elimina la rata (la baja se replica a todos) y da de alta un gato con la autoridad de ese jugador.
func convert_rat_to_cat(rat: Node3D, hunter: Node3D) -> void:
	if not multiplayer.is_server() or not is_instance_valid(rat):
		return
	var peer: int = int(rat.get("peer_id"))
	var display: String = str(rat.get("display_name"))
	var yaw: float = rat.global_rotation.y
	var pos: Vector3 = _cat_spawn_position(rat.global_position, hunter)
	rat.queue_free()
	_player_spawner.spawn({"kind": "cat", "peer": peer, "pos": pos, "yaw": yaw, "name": display})
	refresh_state.call_deferred()


## Si el gato no cabe donde cayó la rata (un conducto, por ejemplo), aparece junto a quien la capturó.
func _cat_spawn_position(pos: Vector3, hunter: Node3D) -> Vector3:
	if _fits(pos, 0.25, 0.8):
		return pos
	if is_instance_valid(hunter):
		var side: Vector3 = hunter.global_basis.x * 0.9
		for offset in [side, -side, Vector3.ZERO]:
			var candidate: Vector3 = hunter.global_position + offset
			if _fits(candidate, 0.25, 0.8):
				return candidate
		return hunter.global_position
	return pos


# --------------------------------------------------------------------------- desconexiones
## Un jugador se ha ido: se eliminan sus personajes (la baja se replica). Si era el Dueño, otro jugador ocupa su lugar
## para que nunca falte (el Dueño es imprescindible para la partida).
func on_peer_left(peer: int) -> void:
	if not multiplayer.is_server():
		return
	var was_owner: bool = get_player(peer, "owner") != null
	for node in get_tree().get_nodes_in_group("players"):
		if int(node.get("peer_id")) == peer:
			node.queue_free()
	if was_owner:
		_promote_new_owner()
	refresh_state.call_deferred()


## Elige un nuevo Dueño al azar entre los gatos (ya son del bando de la casa) o, si no hay, entre las ratas vivas
## (siempre que quede otra rata). Su personaje se sustituye por el Dueño en el punto de aparición.
func _promote_new_owner() -> void:
	if int(_manager.get("phase")) != 1:
		return
	var candidates: Array[Node3D] = []
	for node in get_tree().get_nodes_in_group("cats"):
		if not node.is_queued_for_deletion():
			candidates.append(node as Node3D)
	if candidates.is_empty():
		var rats: Array[Node3D] = []
		for node in get_tree().get_nodes_in_group("rats"):
			if not node.is_queued_for_deletion() and not bool(node.get("is_captured")):
				rats.append(node as Node3D)
		if rats.size() >= 2:
			candidates = rats
	if candidates.is_empty():
		return
	var chosen: Node3D = candidates[randi() % candidates.size()]
	var peer: int = int(chosen.get("peer_id"))
	var display: String = str(chosen.get("display_name"))
	chosen.queue_free()
	_owner_name = display
	_player_spawner.spawn({"kind": "owner", "peer": peer, "pos": _marker_pos("OwnerSpawn"), "yaw": 0.0, "name": display})
	get_node("/root/NetworkManager").call("announce", "El Dueño se ha ido: %s es ahora el Dueño" % display)


# --------------------------------------------------------------------------- marcador
func refresh_state() -> void:
	if not multiplayer.is_server():
		return
	var alive: int = 0
	for node in get_tree().get_nodes_in_group("rats"):
		if not node.is_queued_for_deletion() and not bool(node.get("is_captured")):
			alive += 1
	var cats: int = 0
	for node in get_tree().get_nodes_in_group("cats"):
		if not node.is_queued_for_deletion():
			cats += 1
	_state.call("publish", _owner_name, alive, _rats_start, cats)


# --------------------------------------------------------------------------- consultas de física (servidor)
func _marker_pos(marker_name: String) -> Vector3:
	var marker := _map.get_node_or_null("Markers/" + marker_name) as Node3D
	if marker == null:
		return Vector3(0.0, 0.05, 0.0)
	return marker.global_position


func _rat_spawn_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var markers: Node = _map.get_node_or_null("Markers")
	if markers != null:
		for child in markers.get_children():
			if String(child.name).begins_with("RatSpawn_") and child is Node3D:
				points.append((child as Node3D).global_position)
	if points.is_empty():
		points.append(Vector3(0.0, 0.05, 0.0))
	return points


## Superficie bajo el punto (x, z): suelo, encimera, bancal... null si no hay, si está por encima de `max_y` (p. ej. el
## techo) o si no cabe un personaje de ese tamaño.
func _place_on_surface(spot: Vector2, radius: float, height: float, max_y: float = 4.0) -> Variant:
	var from := Vector3(spot.x, 1.8, spot.y)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 8.0, 1)
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var point: Vector3 = hit["position"]
	if point.y > max_y:
		return null
	var feet: Vector3 = point + Vector3.UP * 0.05
	if not _fits(feet, radius, height):
		return null
	return feet


func _fits(feet: Vector3, radius: float, height: float) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = height
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, feet + Vector3.UP * (height * 0.5 + 0.06))
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

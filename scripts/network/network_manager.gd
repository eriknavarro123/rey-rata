extends Node
## Red P2P nativa de Godot 4 (ENetMultiplayerPeer). Se registra como autoload "NetworkManager" (project.godot).
##
## Modelo de red:
##  - El anfitrión (peer 1) es el servidor. Al empezar la partida se sortea quién es el Dueño entre TODOS los jugadores
##    (el anfitrión incluido); el resto son ratas. Siempre hay exactamente un Dueño.
##  - Cada peer simula y controla SU personaje (autoridad = su peer) y lo replica con un MultiplayerSynchronizer.
##  - Todo lo que decide la partida lo valida el servidor: capturas, quesos, trampas y el marcador.
##  - Los personajes los crea el servidor con un MultiplayerSpawner (ver game_world.gd), que replica altas y bajas.
##
## Flujo: menú (lobby.gd) -> host_game() / join_game() -> sala con la lista de jugadores -> start_game() carga
## game.tscn en todos los peers -> cuando todos han cargado, el servidor crea Dueño y ratas.
## Captura: cazador -> request_capture() -> el servidor valida -> RPC player_captured (todos) -> la rata se elimina
## y el servidor crea un gato con la autoridad del jugador capturado.
##
## Los scripts del juego lo localizan por /root/NetworkManager (sin usar el identificador global), así no dependen
## de que el editor ya conozca el autoload.

signal roster_changed
signal status_changed(text: String)
signal joined_room
signal join_failed(text: String)
## Se emite en TODOS los peers cuando el servidor da por válida una captura (lo usa el HUD).
signal player_captured_event(rat_peer: int, hunter_peer: int, rat_name: String, hunter_name: String)
## Aviso para mostrar en el registro del HUD de todos los peers (quién es el Dueño, cambios de Dueño...).
signal notice(text: String)

const DEFAULT_PORT: int = 7777
const MAX_PLAYERS: int = 8
const LOBBY_SCENE: String = "res://scenes/network/lobby.tscn"
const GAME_SCENE: String = "res://scenes/game.tscn"
const PREVIEW_SCENE: String = "res://scenes/main.tscn"
## Distancia máxima (m) entre cazador y rata para dar una captura por buena (tolera el retraso de red).
const MAX_CAPTURE_DISTANCE: float = 4.5
## Trampas simultáneas que puede tener colocadas un Dueño (el servidor lo hace cumplir).
const MAX_TRAPS: int = 3
## Distancia máxima (m) entre el Dueño y el punto donde pide colocar una trampa.
const MAX_TRAP_DISTANCE: float = 6.0
const CODE_DIGITS: String = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

var local_name: String = "Jugador"
## peer_id -> {"name": String}. El servidor lo mantiene y lo replica a todos los peers.
var players: Dictionary = {}
var in_game: bool = false
## game_world.gd de la partida en curso (se registra solo al cargar game.tscn).
var game: Node = null
## Mensaje pendiente de mostrar en el menú (por ejemplo, por qué se ha cerrado la sala).
var last_message: String = ""

var _loaded_peers: Array[int] = []
var _spawned: bool = false
var _load_generation: int = 0


func _ready() -> void:
	# Sin sesión de red, Godot necesita un peer offline: is_server() = true, id = 1, sin otros peers.
	# Así quesos y trampas funcionan en local (preview) sin dar errores.
	if not multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


# --------------------------------------------------------------------------- estado
## ¿Hay una sesión ENet conectada (anfitrión o cliente)?
func is_online() -> bool:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	return peer is ENetMultiplayerPeer and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## ¿Estamos dentro de una partida en red? Los personajes usan esto para decidir si informan al servidor
## (captura, quesos, trampas) o resuelven todo en local (escena de preview).
func is_online_game() -> bool:
	return in_game and is_online()


func get_player_name(peer: int) -> String:
	var info: Dictionary = players.get(peer, {})
	return str(info.get("name", "Jugador %d" % peer))


# --------------------------------------------------------------------------- crear / unirse
func host_game(port: int = DEFAULT_PORT) -> Error:
	close_session()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	players = {1: {"name": local_name}}
	roster_changed.emit()
	return OK


## `target` admite "IP", "IP:puerto" o un código de sala (ver ip_to_code).
func join_game(target: String) -> Error:
	close_session()
	var address: Dictionary = parse_target(target)
	if not bool(address.get("valid", false)):
		return ERR_INVALID_PARAMETER
	var ip: String = address["ip"]
	var port: int = address["port"]
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(ip, port)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	status_changed.emit("Conectando con %s:%d..." % [ip, port])
	return OK


func close_session() -> void:
	var peer: MultiplayerPeer = multiplayer.multiplayer_peer
	if peer != null and not (peer is OfflineMultiplayerPeer):
		peer.close()
	# Nunca se deja null: sin peer, is_server() y get_unique_id() dan error en quesos y trampas.
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	in_game = false
	game = null
	_loaded_peers.clear()
	_spawned = false


## Vuelve al menú cerrando la sesión; `reason` se mostrará allí.
func leave_to_lobby(reason: String = "") -> void:
	close_session()
	last_message = reason
	get_tree().change_scene_to_file.call_deferred(LOBBY_SCENE)


## Abre game.tscn directamente (F6) sin pasar por el menú: crea una sala de un solo jugador (el Dueño).
func start_solo_debug() -> void:
	if in_game:
		return
	if not is_online():
		host_game()
		if players.is_empty():
			players = {1: {"name": local_name}}
	in_game = true


# --------------------------------------------------------------------------- direcciones y códigos de sala
## Devuelve {"valid": bool, "ip": String, "port": int}.
func parse_target(text: String) -> Dictionary:
	var clean: String = text.strip_edges()
	var port: int = DEFAULT_PORT
	if clean.is_empty():
		return {"valid": false}
	if clean.count(":") == 1:
		var halves: PackedStringArray = clean.split(":")
		clean = halves[0].strip_edges()
		port = int(halves[1])
		if port <= 0 or port > 65535:
			return {"valid": false}
	if clean.to_lower() == "localhost":
		return {"valid": true, "ip": "127.0.0.1", "port": port}
	if "." in clean:
		return {"valid": true, "ip": clean, "port": port}
	var ip: String = code_to_ip(clean)
	if ip.is_empty():
		return {"valid": false}
	return {"valid": true, "ip": ip, "port": port}


## IPv4 -> código corto (base 36) para compartir la sala sin dictar la IP entera.
static func ip_to_code(ip: String) -> String:
	var parts: PackedStringArray = ip.split(".")
	if parts.size() != 4:
		return ""
	var value: int = 0
	for part in parts:
		value = (value << 8) | clampi(int(part), 0, 255)
	if value == 0:
		return ""
	var code: String = ""
	while value > 0:
		code = CODE_DIGITS[value % 36] + code
		value /= 36
	return code


static func code_to_ip(code: String) -> String:
	var clean: String = code.strip_edges().to_upper()
	if clean.is_empty() or clean.length() > 7:
		return ""
	var value: int = 0
	for i in clean.length():
		var digit: int = CODE_DIGITS.find(clean[i])
		if digit < 0:
			return ""
		value = value * 36 + digit
	if value <= 0 or value > 0xFFFFFFFF:
		return ""
	return "%d.%d.%d.%d" % [(value >> 24) & 255, (value >> 16) & 255, (value >> 8) & 255, value & 255]


## Primera IPv4 privada de este equipo (la que verán los demás en la red local).
func get_local_ip() -> String:
	for address in IP.get_local_addresses():
		if address.count(".") != 3:
			continue
		if address.begins_with("192.168.") or address.begins_with("10."):
			return address
		if address.begins_with("172."):
			var second: int = int(address.split(".")[1])
			if second >= 16 and second <= 31:
				return address
	return "127.0.0.1"


# --------------------------------------------------------------------------- sala (lobby)
func _on_peer_connected(id: int) -> void:
	# Con la partida empezada (o la sala llena) no se admiten más jugadores.
	if multiplayer.is_server() and (in_game or players.size() >= MAX_PLAYERS):
		multiplayer.multiplayer_peer.disconnect_peer(id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server():
		return
	players.erase(id)
	_loaded_peers.erase(id)
	if in_game and game != null:
		game.call("on_peer_left", id)
	_broadcast_roster()
	_try_spawn()


func _on_connected_to_server() -> void:
	rpc_id(1, "_register_player", local_name)
	joined_room.emit()
	status_changed.emit("Conectado. Esperando a que el anfitrión empiece la partida...")


func _on_connection_failed() -> void:
	close_session()
	join_failed.emit("No se pudo conectar. Revisa la IP/código, que el anfitrión haya creado la sala y que el puerto UDP %d esté abierto." % DEFAULT_PORT)


func _on_server_disconnected() -> void:
	leave_to_lobby("Se ha perdido la conexión con el anfitrión.")


@rpc("any_peer", "call_remote", "reliable")
func _register_player(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if in_game or players.size() >= MAX_PLAYERS:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	players[id] = {"name": _unique_name(player_name.strip_edges().left(16), id)}
	_broadcast_roster()


func _unique_name(wanted: String, id: int) -> String:
	var base: String = wanted if not wanted.is_empty() else "Jugador"
	var candidate: String = base
	var n: int = 2
	while _name_taken(candidate, id):
		candidate = "%s %d" % [base, n]
		n += 1
	return candidate


func _name_taken(candidate: String, except_id: int) -> bool:
	for id in players.keys():
		if id != except_id and str(players[id].get("name", "")) == candidate:
			return true
	return false


func _broadcast_roster() -> void:
	roster_changed.emit()
	if not multiplayer.get_peers().is_empty():
		rpc("_sync_roster", players)


@rpc("authority", "call_remote", "reliable")
func _sync_roster(roster: Dictionary) -> void:
	players = roster
	roster_changed.emit()


# --------------------------------------------------------------------------- inicio de partida
## Solo el anfitrión: carga game.tscn en todos los peers.
func start_game() -> void:
	if not multiplayer.is_server() or in_game:
		return
	if multiplayer.get_peers().is_empty():
		_load_game()
	else:
		rpc("_load_game")


@rpc("authority", "call_local", "reliable")
func _load_game() -> void:
	in_game = true
	_spawned = false
	_loaded_peers.clear()
	# La partida anterior (si la hay) se va a descargar: no conservar su referencia.
	game = null
	_load_generation += 1
	if multiplayer.is_server():
		# Si algún cliente no llega a cargar la partida, no se espera eternamente: se le expulsa a los 30 s.
		get_tree().create_timer(30.0).timeout.connect(_on_load_timeout.bind(_load_generation))
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_load_timeout(generation: int) -> void:
	if generation != _load_generation or not multiplayer.is_server() or _spawned or not in_game:
		return
	for id in players.keys():
		if int(id) != 1 and not (id in _loaded_peers):
			multiplayer.multiplayer_peer.disconnect_peer(int(id))
	_try_spawn()


## Solo el anfitrión: reinicia la partida (pantalla final) recargando game.tscn en todos los peers con la misma sala.
func restart_game() -> void:
	if not multiplayer.is_server() or not in_game:
		return
	if multiplayer.get_peers().is_empty():
		_load_game()
	else:
		rpc("_load_game")


## Lo llama game_world.gd al cargarse, en cada peer.
func register_game(world: Node) -> void:
	game = world
	if multiplayer.is_server():
		_mark_loaded(1)
	else:
		rpc_id(1, "_client_loaded")


@rpc("any_peer", "call_remote", "reliable")
func _client_loaded() -> void:
	if multiplayer.is_server():
		_mark_loaded(multiplayer.get_remote_sender_id())


func _mark_loaded(id: int) -> void:
	if not (id in _loaded_peers):
		_loaded_peers.append(id)
	_try_spawn()


## El servidor crea a los personajes cuando TODOS los peers han cargado la escena de juego.
func _try_spawn() -> void:
	if _spawned or not is_instance_valid(game) or not multiplayer.is_server() or not in_game:
		return
	for id in players.keys():
		if not (id in _loaded_peers):
			return
	_spawned = true
	game.call("server_spawn_all", players)


# --------------------------------------------------------------------------- capturas
## Lo llama un cazador (Dueño o gato) al alcanzar a una rata. Nunca se aplica en local: el servidor valida.
func request_capture(rat: Node3D, hunter: Node3D) -> void:
	var rat_peer: int = int(rat.get("peer_id"))
	if multiplayer.is_server():
		_server_capture(rat_peer, int(hunter.get("peer_id")))
	else:
		rpc_id(1, "_rpc_request_capture", rat_peer)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_capture(rat_peer: int) -> void:
	if multiplayer.is_server():
		# El cazador es siempre quien envía la petición: no se puede capturar "en nombre de otro".
		_server_capture(rat_peer, multiplayer.get_remote_sender_id())


## Validación en el servidor: la rata existe y sigue viva, el cazador es Dueño o gato y están a distancia razonable.
func _server_capture(rat_peer: int, hunter_peer: int) -> void:
	if game == null or not in_game:
		return
	var rat: Node3D = game.call("get_player", rat_peer, "rats")
	var hunter: Node3D = game.call("get_player", hunter_peer, "hunters")
	if rat == null or hunter == null:
		return
	if bool(rat.get("is_captured")):
		return
	if hunter.global_position.distance_to(rat.global_position) > MAX_CAPTURE_DISTANCE:
		return
	var rat_name: String = get_player_name(rat_peer)
	var hunter_name: String = get_player_name(hunter_peer)
	if multiplayer.get_peers().is_empty():
		player_captured(rat_peer, hunter_peer, rat_name, hunter_name)
	else:
		rpc("player_captured", rat_peer, hunter_peer, rat_name, hunter_name)
	# Elimina la rata y crea el gato con la autoridad del jugador capturado.
	game.call("convert_rat_to_cat", rat, hunter)


## RPC crítico (fiable, solo el servidor puede emitirlo, se ejecuta también en el propio servidor).
## En todos los peers la rata desaparece al instante (el servidor la elimina del todo a continuación) y se avisa al HUD.
@rpc("authority", "call_local", "reliable")
func player_captured(rat_peer: int, hunter_peer: int, rat_name: String, hunter_name: String) -> void:
	if game != null:
		var rat: Node3D = game.call("get_player", rat_peer, "rats")
		var hunter: Node3D = game.call("get_player", hunter_peer, "hunters")
		if rat != null:
			rat.call("capture", hunter)
	player_captured_event.emit(rat_peer, hunter_peer, rat_name, hunter_name)


# --------------------------------------------------------------------------- trampas y avisos
## Lo llama el Dueño (sea el anfitrión o un cliente) para colocar una trampa de pegamento. La crea siempre el servidor
## con su MultiplayerSpawner, así aparece en todos los peers; si el Dueño es un cliente, se lo pide por RPC.
func request_trap(pos: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		_server_trap(pos, yaw, multiplayer.get_unique_id())
	else:
		rpc_id(1, "_rpc_request_trap", pos, yaw)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_trap(pos: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		_server_trap(pos, yaw, multiplayer.get_remote_sender_id())


## Validación en el servidor: quien pide es el Dueño, está cerca del punto y no supera su límite de trampas.
func _server_trap(pos: Vector3, yaw: float, peer: int) -> void:
	if game == null or not in_game:
		return
	var owner_node: Node3D = game.call("get_player", peer, "owner")
	if owner_node == null:
		return
	if owner_node.global_position.distance_to(pos) > MAX_TRAP_DISTANCE:
		return
	if int(game.call("count_traps", peer)) >= MAX_TRAPS:
		return
	game.call("spawn_trap", pos, yaw, peer)


## Solo servidor: muestra un aviso en el registro del HUD de todos los peers.
func announce(text: String) -> void:
	if not multiplayer.is_server():
		return
	if multiplayer.get_peers().is_empty():
		notice.emit(text)
	else:
		rpc("_rpc_announce", text)


@rpc("authority", "call_local", "reliable")
func _rpc_announce(text: String) -> void:
	notice.emit(text)


## ¿Quién puede ordenar efectos sobre otros jugadores (ralentizar, aspirar, pegar)? El servidor (trampas) y el Dueño.
func is_trusted_sender(sender: int) -> bool:
	if sender == 1:
		return true
	if game == null:
		return false
	var owner_node: Node3D = game.call("get_player", sender, "owner")
	return owner_node != null

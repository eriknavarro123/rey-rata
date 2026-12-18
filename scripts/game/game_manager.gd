extends Node
## Reglas de la partida (autoritativo en el servidor; el estado se envía a todos los peers por RPC, ver _broadcast).
##
## OBJETIVO
##  - Las ratas deben recolectar `cheese_required` quesos entre todas antes de que se acabe el tiempo; entonces se abre la
##    puerta de salida del jardín y, en cuanto UNA rata cruce la zona de extracción, ganan ("La Plaga ha escapado").
##  - El Dueño y los gatos ganan si no queda ninguna rata viva o si el tiempo llega a 0.
##  - Al empezar la partida el servidor sortea quién es el Dueño (cualquier jugador, siempre hay uno); el resto son ratas.
##
## DIFICULTAD SEGÚN LOS JUGADORES AL EMPEZAR
##  Se cuentan las ratas (jugadores - 1, porque uno de ellos es el Dueño). Con la sala completa (7 ratas): 100 quesos y
##  180 s. Con menos ratas el cupo de quesos baja de forma proporcional (así a cada rata le toca más o menos lo mismo)
##  y el tiempo se acorta 10 s por rata menos (la partida es más corta):
##     jugadores  ratas  quesos  tiempo
##         2        1      14     2:00
##         3        2      29     2:10
##         4        3      43     2:20
##         5        4      57     2:30
##         6        5      71     2:40
##         7        6      86     2:50
##         8        7     100     3:00
##  Todos los valores salen de las propiedades exportadas de abajo.
##
## Con 0 ratas (sala de un solo jugador, para probar) no se evalúa ninguna condición de fin.
##
## SINCRONIZACIÓN
##  Antes el estado viajaba en un MultiplayerSynchronizer sobre este nodo estático; si fallaba, los clientes veían la cuenta
##  atrás y los quesos congelados. Ahora el servidor lo envía por RPC fiable cada 0.2 s y en cada cambio importante
##  (inicio, queso recogido, puerta abierta). Si un cliente cargó tarde, recibe el estado en el siguiente envío.

signal door_opened
## `reason`: "escape" (una rata ha salido), "no_rats" (no queda ninguna viva) o "time" (se acabó el tiempo).
## `detail`: nombre de la rata que escapó (solo en "escape").
signal match_ended(winner: int, reason: String, detail: String)

enum Phase { WAITING, PLAYING, ENDED }
enum Winner { NONE, RATS, HUNTERS }

const SYNC_INTERVAL: float = 0.2

@export_group("Dificultad")
## Quesos necesarios con la sala completa.
@export var base_cheese: int = 100
## Duración (s) con la sala completa.
@export var base_time: float = 180.0
## Ratas de una sala completa (8 jugadores - el Dueño).
@export var full_rats: int = 7
@export var min_cheese: int = 12
## Duración (s) con una sola rata.
@export var min_time: float = 120.0
## Quesos de más que se reparten por el mapa sobre el cupo (por si algunos quedan fuera de alcance).
@export var spare_cheese_ratio: float = 0.25
@export var spare_cheese_min: int = 6
@export_group("Nodos")
@export var door_path: NodePath = ^"../ExitDoor"

# --- estado (lo escribe el servidor y lo reciben todos los peers)
var phase: int = Phase.WAITING
var winner: int = Winner.NONE
var time_left: float = 0.0
var match_time: float = 0.0
var cheese_collected: int = 0
var cheese_required: int = 0
var door_open: bool = false
var players_at_start: int = 0
var rats_at_start: int = 0

# --- local (llega por RPC al terminar)
var end_reason: String = ""
var end_detail: String = ""

var _door: Node3D
var _door_applied: bool = false
var _check_timer: float = 0.0
var _sync_timer: float = 0.0


func _ready() -> void:
	add_to_group("game_manager")
	_door = get_node_or_null(door_path) as Node3D
	if _door != null and _door.has_signal("rat_escaped"):
		_door.connect("rat_escaped", on_rat_escaped)


func _process(delta: float) -> void:
	if multiplayer.is_server():
		# Mientras la partida está en marcha (o terminada) el servidor reenvía el estado a todos cada 0.2 s.
		if phase != Phase.WAITING:
			_sync_timer -= delta
			if _sync_timer <= 0.0:
				_sync_timer = SYNC_INTERVAL
				_broadcast()
	elif phase == Phase.PLAYING:
		# Los clientes reciben time_left cada 0.2 s: entre medias cuentan atrás en local para que sea fluido.
		time_left = maxf(0.0, time_left - delta)
	# La puerta se abre/cierra en todos los peers (la colisión es local en cada uno).
	if door_open != _door_applied:
		_door_applied = door_open
		if _door != null:
			_door.call("set_open", door_open, true)
		if door_open:
			door_opened.emit()


func _physics_process(delta: float) -> void:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return
	time_left = maxf(0.0, time_left - delta)
	_check_timer -= delta
	if _check_timer <= 0.0 or time_left <= 0.0:
		_check_timer = 0.25
		_check_end()


# --------------------------------------------------------------------------- sincronización
func _broadcast() -> void:
	if multiplayer.get_peers().is_empty():
		return
	rpc("_rpc_state", phase, winner, time_left, match_time, cheese_collected, cheese_required, door_open,
		players_at_start, rats_at_start)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(new_phase: int, new_winner: int, new_time: float, new_match_time: float, collected: int,
		required: int, is_door_open: bool, players: int, rats: int) -> void:
	# Una partida terminada no vuelve atrás (un envío rezagado no debe "resucitarla").
	if phase == Phase.ENDED:
		return
	phase = new_phase
	winner = new_winner
	time_left = new_time
	match_time = new_match_time
	cheese_collected = collected
	cheese_required = required
	door_open = is_door_open
	players_at_start = players
	rats_at_start = rats


# --------------------------------------------------------------------------- dificultad
## Quesos que hay que recolectar para abrir la puerta con `rats` ratas en la partida.
func cheese_for(rats: int) -> int:
	var scaled: int = roundi(float(base_cheese) * float(maxi(rats, 1)) / float(maxi(full_rats, 1)))
	return clampi(scaled, min_cheese, base_cheese)


## Duración de la partida (s) con `rats` ratas.
func time_for(rats: int) -> float:
	var t: float = clampf(float(rats - 1) / float(maxi(full_rats - 1, 1)), 0.0, 1.0)
	return lerpf(min_time, base_time, t)


## Cuántos quesos hay que repartir por el mapa (el cupo más un margen).
func cheese_to_spawn() -> int:
	return cheese_required + maxi(spare_cheese_min, ceili(float(cheese_required) * spare_cheese_ratio))


## Si en el mapa han cabido menos quesos de los previstos, el cupo se ajusta para que la puerta pueda abrirse.
func limit_required(available: int) -> void:
	if multiplayer.is_server() and available > 0:
		cheese_required = mini(cheese_required, available)
		_broadcast()


# --------------------------------------------------------------------------- servidor
## Empieza la partida: calcula el cupo de quesos y el tiempo según las ratas y arranca la cuenta atrás.
func start_match(rats: int, players: int) -> void:
	if not multiplayer.is_server():
		return
	players_at_start = players
	rats_at_start = rats
	cheese_required = cheese_for(rats)
	match_time = time_for(rats)
	time_left = match_time
	cheese_collected = 0
	door_open = false
	winner = Winner.NONE
	phase = Phase.PLAYING
	_sync_timer = 0.0
	_broadcast()
	print("[GameManager] Partida iniciada: %d jugadores, %d ratas, %d quesos, %.0f s" % [players, rats, cheese_required, match_time])


## Una rata ha recogido queso (lo llama cheese.gd en el servidor).
func register_cheese(amount: int, _peer: int) -> void:
	if not multiplayer.is_server() or phase != Phase.PLAYING:
		return
	cheese_collected += amount
	if not door_open and cheese_collected >= cheese_required:
		door_open = true
	_broadcast()


## Una rata ha cruzado la zona de extracción con la puerta abierta (lo emite exit_door.gd en el servidor).
func on_rat_escaped(rat: Node3D) -> void:
	if not multiplayer.is_server() or phase != Phase.PLAYING or not door_open:
		return
	_end_match(Winner.RATS, "escape", str(rat.get("display_name")))


func _check_end() -> void:
	if rats_at_start == 0:
		return
	if _count_rats_alive() == 0:
		_end_match(Winner.HUNTERS, "no_rats", "")
	elif time_left <= 0.0:
		_end_match(Winner.HUNTERS, "time", "")


func _count_rats_alive() -> int:
	var alive: int = 0
	for rat in get_tree().get_nodes_in_group("rats"):
		if not rat.is_queued_for_deletion() and not bool(rat.get("is_captured")):
			alive += 1
	return alive


func _end_match(who: int, reason: String, detail: String) -> void:
	if phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	winner = who
	if multiplayer.get_peers().is_empty():
		_rpc_match_over(who, reason, detail)
	else:
		rpc("_rpc_match_over", who, reason, detail)


## En todos los peers: congela la partida, bloquea el control del personaje local y avisa a la interfaz.
@rpc("authority", "call_local", "reliable")
func _rpc_match_over(who: int, reason: String, detail: String) -> void:
	phase = Phase.ENDED
	winner = who
	end_reason = reason
	end_detail = detail
	for player in get_tree().get_nodes_in_group("players"):
		if bool(player.get("is_local")):
			player.set("input_enabled", false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match_ended.emit(who, reason, detail)

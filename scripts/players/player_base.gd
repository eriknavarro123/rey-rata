extends CharacterBody3D
## Base común de Rata, Dueño y Gato: ratón, gravedad, aceleración, ralentizaciones acumulables y succión externa.
## Las subclases solo implementan los ganchos _player_ready / _player_physics / _player_input; no sobreescriben
## _ready ni _physics_process, así no hace falta encadenar super().
## Nodos obligatorios en la escena: CameraPivot (Node3D) que contiene un Camera3D, y opcionalmente HUD (CanvasLayer).

const PlayerInput = preload("res://scripts/players/player_input.gd")

## Máscaras de colisión del proyecto (valores de bit):
## capa 1 mapa · capa 2 ratas · capa 3 Dueño y gatos · capa 4 interactuables (quesos, trampas).
const MASK_WORLD: int = 1
const MASK_RATS: int = 2
const MASK_HUNTERS: int = 4
const MASK_INTERACT: int = 8

## Capas VISUALES (cull_mask de las cámaras): el cuerpo del Dueño lo ven los demás pero no él (bit 2);
## sus manos y herramientas en primera persona solo las ve él (bit 4). Las cámaras de rata y gato excluyen la 4.
const VISUAL_OWNER_BODY: int = 2
const VISUAL_VIEWMODEL: int = 4

## true = este jugador controla el personaje (cámara, HUD y entrada). En red es la autoridad del nodo.
@export var is_local: bool = true
## false bloquea la entrada (fin de partida, menús...).
@export var input_enabled: bool = true
## Jugador (peer de red) que controla este personaje. 1 = anfitrión / Dueño. Lo fija el spawner de la partida.
@export var peer_id: int = 1
@export var display_name: String = "Jugador"
## true en una partida en red: las copias remotas NO se simulan, solo muestran lo que replica su MultiplayerSynchronizer.
@export var is_networked: bool = false
@export_group("Movimiento")
@export var walk_speed: float = 4.0
@export var acceleration: float = 40.0
@export var air_acceleration: float = 10.0
@export var gravity: float = 20.0
@export_group("Cámara")
@export var mouse_sensitivity: float = 0.0025
@export var pitch_limit: float = 1.45

var camera: Camera3D
## ¿Está en el suelo? Se replica: las copias remotas no se simulan y no pueden usar is_on_floor() (lo leen los animadores).
var grounded: bool = true
var _pitch: float = 0.0
## fuente (String) -> Vector2(factor de velocidad, instante de caducidad en segundos)
var _slows: Dictionary = {}
var _pull: Vector3 = Vector3.ZERO

@onready var camera_pivot: Node3D = $CameraPivot


## Reloj común en segundos (lo usan las ralentizaciones, el olor y los tiempos de recarga).
static func now() -> float:
	return Time.get_ticks_msec() * 0.001


func _ready() -> void:
	add_to_group("players")
	PlayerInput.ensure_actions()
	camera = find_child("Camera3D", true, false) as Camera3D
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = is_local
	if camera != null:
		if is_local:
			camera.make_current()
		else:
			camera.current = false
	if is_local:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_player_ready()


func _physics_process(delta: float) -> void:
	_player_physics(delta)
	if is_local or not is_networked:
		grounded = is_on_floor()


func _unhandled_input(event: InputEvent) -> void:
	if not is_local or not input_enabled:
		return
	if event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			var motion: InputEventMouseMotion = event
			rotate_y(-motion.relative.x * mouse_sensitivity)
			_pitch = clampf(_pitch - motion.relative.y * mouse_sensitivity, -pitch_limit, pitch_limit)
			camera_pivot.rotation.x = _pitch
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# El clic que devuelve el control del ratón no se usa como acción de juego.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_player_input(event)


# --------------------------------------------------------------------------- ganchos para las subclases
func _player_ready() -> void:
	pass


func _player_physics(_delta: float) -> void:
	pass


func _player_input(_event: InputEvent) -> void:
	pass


# --------------------------------------------------------------------------- movimiento
## Dirección de movimiento deseada en el plano (ya rotada según hacia dónde mira el cuerpo), longitud 0..1.
func get_wish_direction() -> Vector3:
	var input_vec: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir: Vector3 = global_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	return dir.normalized() * minf(input_vec.length(), 1.0)


## Acelera la velocidad horizontal hacia wish*speed y aplica gravedad. Hay que llamar después a move_and_slide().
func simulate_ground(delta: float, wish: Vector3, speed: float) -> void:
	var on_floor: bool = is_on_floor()
	var accel: float = acceleration if on_floor else air_acceleration
	velocity.x = move_toward(velocity.x, wish.x * speed, accel * delta)
	velocity.z = move_toward(velocity.z, wish.z * speed, accel * delta)
	if on_floor:
		if velocity.y <= 0.0:
			velocity.y = -0.5
	else:
		velocity.y -= gravity * delta


# --------------------------------------------------------------------------- efectos externos
## Ralentiza al personaje (factor 0..1 de su velocidad) durante `duration` segundos. Una misma fuente se refresca;
## fuentes distintas no se multiplican: manda la más fuerte.
## En red, si este nodo es una copia remota, la orden se reenvía al jugador que lo controla.
func apply_slow(source: String, factor: float, duration: float) -> void:
	if is_remote_copy():
		rpc_id(get_multiplayer_authority(), "_net_apply_slow", source, factor, duration)
		return
	_slows[source] = Vector2(clampf(factor, 0.0, 1.0), now() + duration)


@rpc("any_peer", "call_remote", "unreliable")
func _net_apply_slow(source: String, factor: float, duration: float) -> void:
	# Solo el servidor o el Dueño (sea quien sea) pueden ralentizar a otros jugadores.
	if is_local and _is_trusted_sender():
		apply_slow(source, factor, duration)


## ¿La orden remota que se está procesando viene del servidor o del Dueño? (Los demás jugadores no pueden mover a otros.)
func _is_trusted_sender() -> bool:
	var net: Node = get_node_or_null("/root/NetworkManager")
	return net != null and bool(net.call("is_trusted_sender", multiplayer.get_remote_sender_id()))


## true si este nodo es la copia de un personaje que controla otro peer (solo en partidas en red).
func is_remote_copy() -> bool:
	return is_networked and not is_local


func get_speed_multiplier() -> float:
	var multiplier: float = 1.0
	var t: float = now()
	for source in _slows.keys():
		var slow: Vector2 = _slows[source]
		if t >= slow.y:
			_slows.erase(source)
		else:
			multiplier = minf(multiplier, slow.x)
	return multiplier


## Velocidad de arrastre (m/s) para este fotograma físico; la usa la aspiradora. Se consume en apply_pull().
## En red se reenvía al jugador que controla la copia remota.
func add_external_pull(velocity_per_second: Vector3) -> void:
	if is_remote_copy():
		rpc_id(get_multiplayer_authority(), "_net_pull", velocity_per_second)
		return
	_pull += velocity_per_second


@rpc("any_peer", "call_remote", "unreliable")
func _net_pull(velocity_per_second: Vector3) -> void:
	if is_local and _is_trusted_sender():
		_pull += velocity_per_second


func apply_pull(delta: float) -> void:
	if _pull != Vector3.ZERO:
		move_and_collide(_pull * delta)
		_pull = Vector3.ZERO


# --------------------------------------------------------------------------- capturas (cazadores)
## El Dueño y los gatos llaman a esto al alcanzar a una rata. En una partida en red NO se captura en local: se avisa
## al servidor (NetworkManager.request_capture), que valida el golpe, elimina la rata y crea el gato. Sin red (la escena
## de preview) se captura directamente.
func report_capture(rat: Node3D) -> void:
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online_game")):
		net.call("request_capture", rat, self)
	else:
		rat.call("capture", self)

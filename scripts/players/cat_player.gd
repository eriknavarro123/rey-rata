extends "res://scripts/players/player_base.gd"
## Gato doméstico: mediano (0.8 m, no cabe por los conductos de 0.6), rápido a ras de suelo, tercera persona.
## - Clic: zarpazo con pequeño salto hacia delante; captura a las ratas dentro de la hitbox frontal.
## - Mantener Q: concentrarse. Va más lento, la pantalla pierde el color y aparece la estela de olor de las ratas
##   (el filtro en blanco y negro está en la capa FocusFX; la estela se dibuja encima, con color).
## Es el estado al que pasa un jugador cuando su rata es capturada.

signal rat_captured(rat: Node3D)
## Se emite al lanzar un zarpazo (lo usa el animador para mover la pata y girar el cuerpo hacia delante).
signal swiped

@export_group("Movimiento")
@export var jump_velocity: float = 6.3
@export_group("Zarpas")
@export var claw_cooldown: float = 0.7
@export var claw_active_time: float = 0.15
@export var claw_lunge_speed: float = 5.5
@export_group("Concentración")
@export var focus_speed_multiplier: float = 0.45
@export var focus_fade_speed: float = 4.0
@export var scent_range: float = 30.0
@export var scent_max_dots: int = 220
@export var scent_refresh: float = 0.12
## Debe coincidir con la vida de la estela de las ratas (RatPlayer.scent_lifetime).
@export var scent_fade_time: float = 15.0

const CLAW_HINT: String = "Clic: zarpazo · Mantén Q: concentrarte (olfato) · Espacio: saltar"

## 0 = normal, 1 = concentración completa.
var focus: float = 0.0
var is_focusing: bool = false

var _claw_cd: float = 0.0
var _claw_active: float = 0.0
var _lunge_time: float = 0.0
var _scent_timer: float = 0.0
## Ratas ya comunicadas al servidor en el zarpazo actual (evita repetir la petición en cada fotograma).
var _reported: Dictionary = {}
var _query := PhysicsRayQueryParameters3D.new()

@onready var _claw_hitbox: Area3D = $ClawHitbox
@onready var _swipe_fx: MeshInstance3D = $SwipeFX
@onready var _focus_layer: CanvasLayer = $FocusFX
@onready var _focus_rect: ColorRect = $FocusFX/FocusRect
@onready var _overlay: Control = $HUD/ScentOverlay
@onready var _hint: Label = $HUD/HintLabel


func _player_ready() -> void:
	# Las manos y herramientas en primera persona del Dueño no se ven desde la cámara del gato.
	if camera != null:
		camera.cull_mask = camera.cull_mask & ~VISUAL_VIEWMODEL
	_query.collision_mask = MASK_WORLD
	_claw_hitbox.monitoring = false
	_swipe_fx.visible = false
	_focus_layer.visible = is_local
	_focus_rect.visible = false
	_hint.text = CLAW_HINT
	_overlay.camera = camera
	_overlay.fade_time = scent_fade_time


func _player_physics(delta: float) -> void:
	if not is_local:
		return
	var can_act: bool = input_enabled
	var captured_mouse: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED

	# --- concentración
	is_focusing = can_act and Input.is_action_pressed("ability")
	focus = move_toward(focus, 1.0 if is_focusing else 0.0, focus_fade_speed * delta)

	# --- zarpazo
	_claw_cd = maxf(0.0, _claw_cd - delta)
	if can_act and captured_mouse and Input.is_action_just_pressed("primary") and _claw_cd <= 0.0:
		_swipe()

	# --- movimiento
	var wish: Vector3 = Vector3.ZERO
	var speed: float = walk_speed * lerpf(1.0, focus_speed_multiplier, focus) * get_speed_multiplier()
	if _lunge_time > 0.0:
		_lunge_time -= delta
		wish = -global_basis.z
		speed = claw_lunge_speed
	elif can_act:
		wish = get_wish_direction()
		if is_on_floor() and Input.is_action_just_pressed("jump"):
			velocity.y = jump_velocity
	simulate_ground(delta, wish, speed)
	move_and_slide()

	_update_claws(delta)
	_update_focus_fx(delta)


# --------------------------------------------------------------------------- zarpas
func _swipe() -> void:
	_claw_cd = claw_cooldown
	_claw_active = claw_active_time
	_lunge_time = claw_active_time
	_reported.clear()
	_claw_hitbox.monitoring = true
	_swipe_fx.visible = true
	swiped.emit()
	if is_networked and not multiplayer.get_peers().is_empty():
		rpc("_net_swiped")


## Las copias remotas del gato reproducen el zarpazo (pata y giro del cuerpo) cuando su dueño lo lanza.
@rpc("authority", "call_remote", "unreliable")
func _net_swiped() -> void:
	swiped.emit()


func _update_claws(delta: float) -> void:
	if _claw_active <= 0.0:
		return
	_claw_active -= delta
	for body in _claw_hitbox.get_overlapping_bodies():
		if body.is_in_group("rats") and body.has_method("capture") and not _reported.has(body.get_instance_id()):
			_reported[body.get_instance_id()] = true
			report_capture(body)
			rat_captured.emit(body)
	if _claw_active <= 0.0:
		_claw_hitbox.monitoring = false
		_swipe_fx.visible = false


# --------------------------------------------------------------------------- olfato
func _update_focus_fx(delta: float) -> void:
	var material := _focus_rect.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter("amount", focus)
	# Con el filtro apagado no se dibuja el rectángulo, así no se copia la pantalla en balde.
	_focus_rect.visible = focus > 0.01
	_overlay.intensity = focus
	if focus <= 0.02:
		_overlay.points.clear()
		return
	_scent_timer -= delta
	if _scent_timer <= 0.0:
		_scent_timer = scent_refresh
		_refresh_scent()


## Reúne los puntos de olor cercanos y a la vista (la estela no atraviesa muros) y se los pasa al overlay.
func _refresh_scent() -> void:
	var head: Vector3 = global_position + Vector3.UP * 0.6
	var candidates: Array = []
	for rat: Node3D in get_tree().get_nodes_in_group("rats"):
		var pts: Array[Vector4] = rat.scent_points
		for p in pts:
			var dist: float = head.distance_to(Vector3(p.x, p.y, p.z))
			if dist <= scent_range:
				candidates.append([dist, p])
	candidates.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if candidates.size() > scent_max_dots:
		candidates.resize(scent_max_dots)
	var visible_points: Array[Vector4] = []
	var space := get_world_3d().direct_space_state
	_query.from = head
	for entry in candidates:
		var p: Vector4 = entry[1]
		_query.to = Vector3(p.x, p.y, p.z)
		if space.intersect_ray(_query).is_empty():
			visible_points.append(p)
	_overlay.points = visible_points

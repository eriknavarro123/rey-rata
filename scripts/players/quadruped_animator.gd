extends Node3D
## Animación procedural de un cuadrúpedo (rata y gato). Va en el nodo "Model" de la escena del personaje y lee el
## estado del CharacterBody3D padre (velocidad, suelo, is_sprinting, focus, is_stuck()...), así que no hace falta
## tocar la lógica de juego para que se vea bien. No usa AnimationPlayer: todo son rotaciones de pivotes.
##
## Estructura esperada (lo que falte simplemente se ignora):
##   Model (este script)
##     Rig
##       Head (EarL, EarR, Nose, EyeL, EyeR) · LegFL/LegFR/LegBL/LegBR (opcional hijo "Lower") · Tail1 > Tail2 > Tail3 > ...
## Las poses de reposo son las de la escena; la animación se suma a ellas.
##
## Qué hace: el modelo gira hacia donde se mueve (no hacia donde mira la cámara), paso al trote que pasa a galope
## al correr, rebote del cuerpo, inclinación al correr y en las curvas, pose en el aire, aplastamiento al aterrizar,
## respiración, cola ondulante, orejas que se mueven, mirada a los lados, parpadeo y olfateo.
## Reacciones puntuales (se conecta solo si el personaje tiene la señal): squeaked, cheese_changed, swiped.
## Estados que lee del personaje si existen: is_sprinting, is_disarming, focus (0..1) e is_stuck().

@export_group("Zancada")
## Metros recorridos por ciclo completo de patas.
@export var stride_length: float = 1.0
@export var leg_swing_walk: float = 0.55
@export var leg_swing_run: float = 0.95
@export var knee_flex: float = 0.8
## Cuánto se eleva (m) una pata sin rodilla al adelantarla.
@export var foot_lift: float = 0.0
## Velocidad a partir de la cual el paso es de carrera completa.
@export var run_speed: float = 8.0
@export_group("Cuerpo")
@export var body_bob: float = 0.01
@export var lean_run: float = 0.15
@export var turn_speed: float = 12.0
@export var breathe: float = 0.02
@export var crouch_drop: float = 0.1
@export_group("Cola")
@export var tail_wave: float = 0.3
@export var tail_wave_speed: float = 3.0

var _char: CharacterBody3D
var _rig: Node3D
var _head: Node3D
var _nose: Node3D
var _eyes: Array[Node3D] = []
var _ears: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _lowers: Array[Node3D] = []
var _tail: Array[Node3D] = []
var _rest_rot: Dictionary = {}
var _rest_pos: Dictionary = {}
var _rest_scale: Dictionary = {}
var _rig_rest_pos: Vector3 = Vector3.ZERO

var _t: float = 0.0
var _phase: float = 0.0
var _move_blend: float = 0.0
var _run_blend: float = 0.0
var _air_blend: float = 0.0
var _stuck_blend: float = 0.0
var _work_blend: float = 0.0
var _crouch: float = 0.0
var _squash: float = 0.0
var _roll: float = 0.0
var _prev_vy: float = 0.0
var _was_grounded: bool = true
var _idle_time: float = 0.0
var _look_yaw: float = 0.0
var _look_target: float = 0.0
var _look_timer: float = 2.0
var _twitch: Array[float] = [0.0, 0.0]
var _twitch_timer: float = 3.0
var _blink: float = 0.0
var _blink_timer: float = 3.0
var _squeak_t: float = 0.0
var _grab_t: float = 0.0
var _swipe_t: float = 0.0


func _ready() -> void:
	_char = get_parent() as CharacterBody3D
	_rig = get_node_or_null("Rig") as Node3D
	if _char == null or _rig == null:
		set_process(false)
		return
	_rig_rest_pos = _rig.position
	_head = _rig.get_node_or_null("Head") as Node3D
	_remember(_head)
	if _head != null:
		_nose = _head.get_node_or_null("Nose") as Node3D
		for eye_name in ["EyeL", "EyeR"]:
			var eye := _head.get_node_or_null(eye_name) as Node3D
			if eye != null:
				_eyes.append(eye)
				_remember(eye)
		for ear_name in ["EarL", "EarR"]:
			var ear := _head.get_node_or_null(ear_name) as Node3D
			if ear != null:
				_ears.append(ear)
				_remember(ear)
	for leg_name in ["LegFL", "LegFR", "LegBL", "LegBR"]:
		var leg := _rig.get_node_or_null(leg_name) as Node3D
		var lower: Node3D = null
		if leg != null:
			lower = leg.get_node_or_null("Lower") as Node3D
		_legs.append(leg)
		_lowers.append(lower)
		_remember(leg)
		_remember(lower)
	var segment := _rig.get_node_or_null("Tail1") as Node3D
	while segment != null:
		_tail.append(segment)
		_remember(segment)
		segment = segment.get_node_or_null("Tail%d" % (_tail.size() + 1)) as Node3D
	if _char.has_signal("squeaked"):
		_char.connect("squeaked", _on_squeaked)
	if _char.has_signal("cheese_changed"):
		_char.connect("cheese_changed", _on_cheese_changed)
	if _char.has_signal("swiped"):
		_char.connect("swiped", play_swipe)


## Zarpazo (gato): la pata delantera derecha se arma y golpea; el cuerpo se gira hacia delante.
func play_swipe() -> void:
	_swipe_t = 1.0


func _on_squeaked(_rat: Node3D) -> void:
	_squeak_t = 1.0


func _on_cheese_changed(_count: int) -> void:
	_grab_t = 1.0


func _remember(node: Node3D) -> void:
	if node == null:
		return
	_rest_rot[node] = node.rotation
	_rest_pos[node] = node.position
	_rest_scale[node] = node.scale


## Las copias remotas (red) no se simulan: el suelo llega replicado en la propiedad `grounded` del personaje.
func _is_grounded() -> bool:
	var value: Variant = _char.get("grounded")
	if value is bool:
		return value
	return _char.is_on_floor()


func _prop_float(prop: StringName) -> float:
	var value: Variant = _char.get(prop)
	if value is float or value is int:
		return float(value)
	return 0.0


func _prop_bool(prop: StringName) -> bool:
	var value: Variant = _char.get(prop)
	return value is bool and value


func _process(delta: float) -> void:
	_t += delta
	var vel: Vector3 = _char.velocity
	var planar: Vector3 = Vector3(vel.x, 0.0, vel.z)
	var speed: float = planar.length()
	var grounded: bool = _is_grounded()
	var local_vel: Vector3 = _char.global_basis.inverse() * planar

	# --- estados que lee del personaje
	var stuck: bool = _char.has_method("is_stuck") and bool(_char.call("is_stuck"))
	var disarming: bool = _prop_bool("is_disarming")
	_crouch = move_toward(_crouch, clampf(_prop_float("focus"), 0.0, 1.0), 6.0 * delta)
	var moving: bool = speed > 0.35 and grounded and not stuck
	_move_blend = move_toward(_move_blend, 1.0 if moving else 0.0, 8.0 * delta)
	var run_target: float = clampf(inverse_lerp(run_speed * 0.55, run_speed, speed), 0.0, 1.0)
	_run_blend = move_toward(_run_blend, run_target if moving else 0.0, 6.0 * delta)
	_air_blend = move_toward(_air_blend, 0.0 if grounded else 1.0, 10.0 * delta)
	_stuck_blend = move_toward(_stuck_blend, 1.0 if stuck else 0.0, 8.0 * delta)
	_work_blend = move_toward(_work_blend, 1.0 if disarming else 0.0, 8.0 * delta)
	if moving:
		_phase += TAU * speed / maxf(stride_length, 0.01) * delta

	# --- hacia dónde mira el modelo: hacia donde avanza (no hacia donde apunta la cámara)
	var yaw_before: float = rotation.y
	var turn: float = clampf(turn_speed * delta, 0.0, 1.0)
	if _swipe_t > 0.0:
		rotation.y = lerp_angle(rotation.y, 0.0, turn)
		_idle_time = 0.0
	elif moving:
		_idle_time = 0.0
		rotation.y = lerp_angle(rotation.y, atan2(-local_vel.x, -local_vel.z), turn)
	elif speed < 0.35 and grounded:
		_idle_time += delta
		if _idle_time > 0.6:
			rotation.y = lerp_angle(rotation.y, 0.0, clampf(3.0 * delta, 0.0, 1.0))
	var yaw_rate: float = angle_difference(yaw_before, rotation.y) / maxf(delta, 0.0001)
	var roll_target: float = clampf(yaw_rate * 0.04, -0.3, 0.3) * clampf(speed / maxf(run_speed, 0.1), 0.0, 1.0)
	_roll = lerpf(_roll, roll_target, minf(1.0, 10.0 * delta))

	# --- aterrizaje (aplastamiento)
	if grounded and not _was_grounded:
		_squash = clampf(-_prev_vy * 0.035, 0.0, 0.28)
	_was_grounded = grounded
	_prev_vy = vel.y
	_squash = lerpf(_squash, 0.0, minf(1.0, 12.0 * delta))

	_squeak_t = maxf(0.0, _squeak_t - delta * 4.0)
	_grab_t = maxf(0.0, _grab_t - delta * 2.0)
	_swipe_t = maxf(0.0, _swipe_t - delta / 0.45)
	var grab_arc: float = sin(PI * (1.0 - _grab_t)) if _grab_t > 0.0 else 0.0
	var swipe_p: float = 1.0 - _swipe_t

	# --- Rig: rebote, respiración, inclinación y escala
	var bob: float = absf(sin(_phase)) * body_bob * _move_blend * lerpf(1.0, 1.8, _run_blend)
	var breath: float = sin(_t * TAU * 0.55) * breathe * (1.0 - _move_blend * 0.6)
	var stretch: float = clampf(vel.y * 0.012, -0.06, 0.1) * _air_blend
	var puff: float = 0.05 * sin(PI * (1.0 - _squeak_t)) if _squeak_t > 0.0 else 0.0
	var sy: float = 1.0 - _squash + breath + stretch + puff
	var sxz: float = 1.0 + _squash * 0.55 - breath * 0.5 - stretch * 0.5 + puff * 0.5
	_rig.scale = Vector3(sxz, sy, sxz)
	_rig.position = _rig_rest_pos + Vector3(0.0, bob - crouch_drop * _crouch, 0.0)
	var pitch: float = -lean_run * _run_blend
	pitch += clampf(vel.y * 0.05, -0.5, 0.5) * _air_blend
	pitch += 0.25 * sin(PI * swipe_p) if _swipe_t > 0.0 else 0.0
	pitch -= 0.18 * grab_arc
	pitch -= 0.1 * (0.5 + 0.5 * sin(_t * 16.0)) * _work_blend
	var roll: float = _roll + sin(_t * 28.0) * 0.14 * _stuck_blend
	_rig.rotation = Vector3(pitch, 0.0, roll)

	# --- patas: trote al andar, galope (pares delanteros y traseros juntos) al correr
	var swing: float = lerpf(leg_swing_walk, leg_swing_run, _run_blend) * _move_blend
	var offsets: Array[float] = [0.0, lerpf(PI, 0.35, _run_blend), PI, lerpf(0.0, PI + 0.35, _run_blend)]
	for i in 4:
		var leg: Node3D = _legs[i]
		if leg == null:
			continue
		var p: float = _phase + offsets[i]
		var rest: Vector3 = _rest_rot[leg]
		var air_pose: float = (0.7 if i < 2 else -0.6) * _air_blend
		var flail: float = sin(_t * 32.0 + float(i) * 1.7) * 0.8 * _stuck_blend
		var work: float = 0.0
		if i < 2:
			work = sin(_t * 18.0 + float(i) * PI) * 0.5 * _work_blend
		leg.rotation.x = rest.x + sin(p) * swing * (1.0 - _air_blend) + air_pose + flail + work
		var lift: float = maxf(0.0, cos(p)) * _move_blend * (1.0 - _air_blend)
		var lower: Node3D = _lowers[i]
		if lower != null:
			var lower_rest: Vector3 = _rest_rot[lower]
			lower.rotation.x = lower_rest.x - lift * knee_flex - 0.5 * _air_blend - 1.0 * _crouch
		else:
			var leg_rest_pos: Vector3 = _rest_pos[leg]
			leg.position.y = leg_rest_pos.y + lift * foot_lift
	# zarpazo: la pata delantera derecha se arma hacia atrás y golpea hacia delante
	if _swipe_t > 0.0 and _legs[1] != null:
		var swipe_angle: float
		if swipe_p < 0.3:
			swipe_angle = lerpf(0.0, -0.8, swipe_p / 0.3)
		elif swipe_p < 0.55:
			swipe_angle = lerpf(-0.8, 1.7, (swipe_p - 0.3) / 0.25)
		else:
			swipe_angle = lerpf(1.7, 0.0, (swipe_p - 0.55) / 0.45)
		var front_rest: Vector3 = _rest_rot[_legs[1]]
		_legs[1].rotation.x = front_rest.x + swipe_angle
		if _lowers[1] != null:
			var front_lower_rest: Vector3 = _rest_rot[_lowers[1]]
			_lowers[1].rotation.x = front_lower_rest.x - 0.2

	# --- cola: onda que viaja de la base a la punta
	for i in _tail.size():
		var segment: Node3D = _tail[i]
		var tail_rest: Vector3 = _rest_rot[segment]
		var amp: float = tail_wave * (0.45 + 0.55 * _move_blend) * (1.0 + 0.35 * float(i))
		var wave_speed: float = tail_wave_speed * (1.0 + _run_blend * 1.2 + _stuck_blend * 3.0)
		segment.rotation.y = tail_rest.y + sin(_t * wave_speed - float(i) * 0.8) * amp
		var raise: float = -0.18 * _run_blend * (1.0 if i < 2 else 0.4)
		var lower_tail: float = 0.35 * _crouch * (1.0 if i == 0 else 0.3)
		segment.rotation.x = tail_rest.x + raise + lower_tail + sin(_t * 2.1 - float(i)) * 0.04

	# --- orejas: se agitan de vez en cuando, hacia atrás al correr, hacia delante al concentrarse
	_twitch_timer -= delta
	if _twitch_timer <= 0.0:
		_twitch_timer = randf_range(2.0, 5.0)
		_twitch[randi() % 2] = 1.0
	for i in _ears.size():
		var ear: Node3D = _ears[i]
		var ear_rest: Vector3 = _rest_rot[ear]
		_twitch[i] = maxf(0.0, _twitch[i] - delta * 4.0)
		var side: float = -1.0 if i == 0 else 1.0
		ear.rotation.x = ear_rest.x + 0.4 * _run_blend + 0.2 * _air_blend - 0.25 * _crouch
		ear.rotation.z = ear_rest.z + side * 0.45 * sin(_twitch[i] * PI * 3.0)

	# --- cabeza: mira a los lados en reposo, asiente al andar, reacciona al chillido y al queso
	if _head != null:
		_look_timer -= delta
		if _look_timer <= 0.0:
			_look_timer = randf_range(1.5, 4.0)
			_look_target = randf_range(-0.7, 0.7)
		var look_goal: float = _look_target if _move_blend < 0.1 and _stuck_blend < 0.1 else 0.0
		_look_yaw = lerpf(_look_yaw, look_goal, minf(1.0, 3.0 * delta))
		var head_rest: Vector3 = _rest_rot[_head]
		var head_pitch: float = sin(_phase * 2.0) * 0.05 * _move_blend
		head_pitch += 0.3 * _squeak_t
		head_pitch -= 0.7 * grab_arc
		head_pitch -= 0.35 * (0.5 + 0.5 * sin(_t * 20.0)) * _work_blend
		head_pitch += 0.15 * _air_blend
		head_pitch -= 0.3 * _crouch
		_head.rotation = Vector3(head_rest.x + head_pitch, head_rest.y + _look_yaw, head_rest.z)
	if _nose != null:
		_nose.scale = Vector3.ONE * (1.0 + 0.22 * sin(_t * (17.0 + 10.0 * _crouch)) * (1.0 - 0.5 * _run_blend))

	# --- parpadeo
	_blink_timer -= delta
	if _blink_timer <= 0.0:
		_blink_timer = randf_range(2.5, 6.0)
		_blink = 1.0
	_blink = maxf(0.0, _blink - delta * 8.0)
	var lid: float = 1.0 - 0.9 * sin(PI * (1.0 - _blink)) if _blink > 0.0 else 1.0
	for eye in _eyes:
		var eye_rest: Vector3 = _rest_scale[eye]
		eye.scale = Vector3(eye_rest.x, eye_rest.y * lid, eye_rest.z)

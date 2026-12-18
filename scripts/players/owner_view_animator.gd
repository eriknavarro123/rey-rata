extends Node3D
## Primera persona del Dueño. Va en el nodo "Tools" (hijo de la cámara) y se encarga de que se vea y se mueva bien:
##  - balanceo de cámara y de herramienta al andar, respiración en reposo y golpe al aterrizar;
##  - inercia: la herramienta se retrasa un poco al girar la cámara;
##  - subida de la herramienta al cambiar de una a otra;
##  - animación de uso de cada herramienta (escoba, clic de linterna, colocar trampa) y temblor de la aspiradora;
##  - brazos con manguito y guante amarillo: cada fotograma se orientan del hombro a la mano (nodos HandR / HandL de
##    la herramienta actual), así siguen cualquier animación de la herramienta sin AnimationPlayer.
## Solo se activa para el jugador local. Sus mallas están en la capa visual 3, que solo ve la cámara del Dueño.

## Capa visual (bit 3) que solo ve el propio Dueño.
const VIEWMODEL_VISUAL_LAYER: int = 4
const SHOULDER_R: Vector3 = Vector3(0.36, -0.55, 0.3)
const SHOULDER_L: Vector3 = Vector3(-0.36, -0.55, 0.3)
const MODEL_NAMES: Array[String] = ["BroomModel", "FlashlightModel", "TrapModel", "VacuumModel"]

@export var bob_camera: float = 0.018
@export var bob_view: float = 0.012
@export var sway_strength: float = 0.0035
@export var vacuum_shake: float = 0.004

var _char: CharacterBody3D
var _cam: Camera3D
var _pivot: Node3D
var _flash: SpotLight3D
var _models: Array[Node3D] = []
var _rest_pos: Array[Vector3] = []
var _rest_rot: Array[Vector3] = []
var _arm_r: MeshInstance3D
var _arm_l: MeshInstance3D
var _idle_hand: Node3D
var _cam_rest: Vector3 = Vector3.ZERO
var _flash_energy: float = 4.0

var _tool: int = 0
var _t: float = 0.0
var _phase: float = 0.0
var _move_blend: float = 0.0
var _sway: Vector2 = Vector2.ZERO
var _prev_yaw: float = 0.0
var _prev_pitch: float = 0.0
var _equip: float = 1.0
var _land: float = 0.0
var _prev_vy: float = 0.0
var _was_grounded: bool = true
var _tween: Tween


func _ready() -> void:
	_cam = get_parent() as Camera3D
	if _cam == null:
		set_process(false)
		return
	_pivot = _cam.get_parent() as Node3D
	var node: Node = _cam
	while node != null and not (node is CharacterBody3D):
		node = node.get_parent()
	_char = node as CharacterBody3D
	if _char == null or _pivot == null:
		set_process(false)
		return
	var local: Variant = _char.get("is_local")
	if local is bool and not local:
		set_process(false)
		return
	for visual in find_children("*", "VisualInstance3D", true, false):
		(visual as VisualInstance3D).layers = VIEWMODEL_VISUAL_LAYER
	for model_name in MODEL_NAMES:
		var model := get_node_or_null(model_name) as Node3D
		_models.append(model)
		_rest_pos.append(model.position if model != null else Vector3.ZERO)
		_rest_rot.append(model.rotation_degrees if model != null else Vector3.ZERO)
	_arm_r = get_node_or_null("ArmR") as MeshInstance3D
	_arm_l = get_node_or_null("ArmL") as MeshInstance3D
	_idle_hand = get_node_or_null("IdleHandL") as Node3D
	_flash = _cam.get_node_or_null("Flashlight") as SpotLight3D
	if _flash != null:
		_flash_energy = _flash.light_energy
	_cam_rest = _cam.position
	_prev_yaw = _char.rotation.y
	_prev_pitch = _pivot.rotation.x
	var current: Variant = _char.get("current_tool")
	if current is int:
		_tool = current
	if _char.has_signal("tool_changed"):
		_char.connect("tool_changed", _on_tool_changed)
	if _char.has_signal("tool_used"):
		_char.connect("tool_used", _on_tool_used)


func _on_tool_changed(tool_id: int) -> void:
	_tool = tool_id
	_equip = 0.0


# --------------------------------------------------------------------------- uso de herramientas
func _on_tool_used(tool_id: int, active: bool) -> void:
	if tool_id < 0 or tool_id >= _models.size() or _models[tool_id] == null:
		return
	var model: Node3D = _models[tool_id]
	var rp: Vector3 = _rest_pos[tool_id]
	var rr: Vector3 = _rest_rot[tool_id]
	if _tween != null and _tween.is_valid():
		_tween.kill()
	model.position = rp
	model.rotation_degrees = rr
	_tween = create_tween()
	match tool_id:
		0:
			# Escoba: barrido de derecha a izquierda con empuje hacia delante y rebote al final.
			_tween.tween_property(model, "rotation_degrees", rr + Vector3(18.0, -60.0, 8.0), 0.11).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.parallel().tween_property(model, "position", rp + Vector3(-0.12, 0.02, -0.12), 0.11)
			_tween.tween_property(model, "rotation_degrees", rr + Vector3(-6.0, 22.0, -4.0), 0.12)
			_tween.parallel().tween_property(model, "position", rp + Vector3(0.05, 0.0, 0.0), 0.12)
			_tween.tween_property(model, "rotation_degrees", rr, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tween.parallel().tween_property(model, "position", rp, 0.22)
		1:
			# Linterna: pequeño "clic" y, al encender, el haz sube de intensidad.
			_tween.tween_property(model, "rotation_degrees", rr + Vector3(-14.0, 0.0, 0.0), 0.06)
			_tween.tween_property(model, "rotation_degrees", rr, 0.14)
			if active and _flash != null:
				_flash.light_energy = 0.0
				_tween.parallel().tween_property(_flash, "light_energy", _flash_energy, 0.3)
		2:
			# Trampa: se baja y se empuja hacia delante para dejarla en el suelo.
			_tween.tween_property(model, "position", rp + Vector3(0.0, -0.14, -0.2), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			_tween.parallel().tween_property(model, "rotation_degrees", rr + Vector3(-35.0, 0.0, 0.0), 0.14)
			_tween.tween_property(model, "position", rp, 0.25).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_tween.parallel().tween_property(model, "rotation_degrees", rr, 0.25)


# --------------------------------------------------------------------------- fotograma a fotograma
func _process(delta: float) -> void:
	_t += delta
	var vel: Vector3 = _char.velocity
	var speed: float = Vector2(vel.x, vel.z).length()
	var grounded: bool = _char.is_on_floor()
	var moving: bool = speed > 0.3 and grounded
	_move_blend = move_toward(_move_blend, 1.0 if moving else 0.0, 7.0 * delta)
	if grounded:
		_phase += speed * 1.9 * delta

	# inercia de la herramienta al girar la cámara
	var yaw: float = _char.rotation.y
	var pitch: float = _pivot.rotation.x
	var inv_dt: float = 1.0 / maxf(delta, 0.001)
	var sway_goal := Vector2(
		clampf(angle_difference(_prev_yaw, yaw) * inv_dt * sway_strength, -0.07, 0.07),
		clampf(-(pitch - _prev_pitch) * inv_dt * sway_strength, -0.05, 0.05))
	_prev_yaw = yaw
	_prev_pitch = pitch
	_sway = _sway.lerp(sway_goal, minf(1.0, 10.0 * delta))

	# aterrizaje
	if grounded and not _was_grounded:
		_land = clampf(-_prev_vy * 0.006, 0.0, 0.05)
	_was_grounded = grounded
	_prev_vy = vel.y
	_land = lerpf(_land, 0.0, minf(1.0, 8.0 * delta))

	# cámara: balanceo de pasos
	var step: float = sin(_phase)
	_cam.position = _cam_rest + Vector3(step * bob_camera * 0.5 * _move_blend, absf(step) * bob_camera * _move_blend - _land, 0.0)
	_cam.rotation.z = step * 0.006 * _move_blend

	# herramienta: subida al equiparla + balanceo + respiración + inercia
	_equip = minf(1.0, _equip + delta / 0.28)
	var eased: float = 1.0 - pow(1.0 - _equip, 3.0)
	var breathing := Vector3(sin(_t * 1.4) * 0.002, sin(_t * 1.9) * 0.0025, 0.0)
	var walking := Vector3(step * bob_view, -absf(step) * bob_view * 1.2, 0.0) * _move_blend
	var equip_offset := Vector3(0.0, -0.4 * (1.0 - eased), 0.1 * (1.0 - eased))
	position = breathing + walking + Vector3(_sway.x, _sway.y, 0.0) + equip_offset
	rotation = Vector3(deg_to_rad(40.0) * (1.0 - eased) - _sway.y * 2.0, -_sway.x * 2.0, step * 0.01 * _move_blend)

	# aspiradora: vibra mientras aspira
	var vacuum_model: Node3D = _models[3] if _models.size() > 3 else null
	if vacuum_model != null:
		if _tool == 3 and _prop_bool("vacuum_active"):
			vacuum_model.position = _rest_pos[3] + Vector3(sin(_t * 53.0), cos(_t * 47.0), 0.0) * vacuum_shake + Vector3(0.0, 0.0, -0.03)
			vacuum_model.rotation_degrees = _rest_rot[3] + Vector3(0.0, 0.0, sin(_t * 61.0) * 1.2)
		else:
			vacuum_model.position = _rest_pos[3]
			vacuum_model.rotation_degrees = _rest_rot[3]

	_update_arms()


func _update_arms() -> void:
	var model: Node3D = _models[_tool] if _tool < _models.size() else null
	if model == null:
		return
	var hand_r := model.find_child("HandR", true, false) as Node3D
	var hand_l := model.find_child("HandL", true, false) as Node3D
	if hand_r != null:
		_aim_arm(_arm_r, SHOULDER_R, to_local(hand_r.global_position))
	if hand_l != null:
		_aim_arm(_arm_l, SHOULDER_L, to_local(hand_l.global_position))
	elif _idle_hand != null:
		_aim_arm(_arm_l, SHOULDER_L, _idle_hand.position)


## Coloca un cilindro unitario (altura 1 en Y) entre el hombro y la mano.
func _aim_arm(arm: MeshInstance3D, shoulder: Vector3, hand: Vector3) -> void:
	if arm == null:
		return
	var offset: Vector3 = hand - shoulder
	var length: float = offset.length()
	if length < 0.01:
		return
	var y_axis: Vector3 = offset / length
	var hint: Vector3 = Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = hint.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	arm.transform = Transform3D(Basis(x_axis, y_axis * length, z_axis), (shoulder + hand) * 0.5)


func _prop_bool(prop: StringName) -> bool:
	var value: Variant = _char.get(prop)
	return value is bool and value

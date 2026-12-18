extends Node3D
## Cuerpo en tercera persona del Dueño. Lo ven las ratas y los gatos; el propio Dueño no (su cámara excluye esta
## capa visual, ver owner_player.gd). Animación procedural: ciclo de marcha, respiración, cabeza que sigue a la
## cámara y una pose distinta por herramienta que se ve desde fuera (el brazo de la linterna apunta hacia
## donde mira el Dueño). Lee del personaje: velocity, is_on_floor(), current_tool y vacuum_active, y escucha las
## señales tool_changed / tool_used.
##
## Estructura: Hips > (Upper > Head, ArmL > Fore, ArmR > Fore > ToolSocket > WBroom/WFlash/WTrap/WVacuum) + LegL/LegR > Shin

## Capa visual (bit 2) que ve todo el mundo menos el Dueño.
const BODY_VISUAL_LAYER: int = 2
## Postura de los brazos por herramienta (radianes, positivo = hacia delante):
## [hombro derecho, codo derecho, hombro izquierdo, codo izquierdo]
const POSES: Array = [
	[0.8, 0.6, 0.6, 0.5],     # escoba
	[1.3, 0.15, 0.1, 0.2],    # linterna (el hombro derecho se suma a la inclinación de la cámara)
	[0.45, 0.55, 0.25, 0.35], # trampa
	[0.9, 0.55, 0.8, 0.5],    # aspiradora
]
## Cuánto sigue cada brazo el vaivén de la marcha según la herramienta.
const FREE_R: Array[float] = [0.0, 0.0, 0.3, 0.0]
const FREE_L: Array[float] = [0.0, 1.0, 0.6, 0.0]

@export var stride_length: float = 1.6
@export var leg_swing: float = 0.75
@export var arm_swing: float = 0.5
@export var knee_flex: float = 1.0
@export var bob: float = 0.025

var _char: CharacterBody3D
var _pivot: Node3D
var _hips: Node3D
var _upper: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _fore_l: Node3D
var _fore_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _shin_l: Node3D
var _shin_r: Node3D
var _tools: Array[Node3D] = []
var _hips_rest: Vector3 = Vector3.ZERO

var _tool: int = 0
var _t: float = 0.0
var _phase: float = 0.0
var _move_blend: float = 0.0
var _air_blend: float = 0.0
var _use_t: float = 0.0
var _use_tool: int = 0


func _ready() -> void:
	_char = get_parent() as CharacterBody3D
	_hips = get_node_or_null("Hips") as Node3D
	if _char == null or _hips == null:
		set_process(false)
		return
	_pivot = _char.get_node_or_null("CameraPivot") as Node3D
	_hips_rest = _hips.position
	_upper = _hips.get_node("Upper") as Node3D
	_head = _upper.get_node("Head") as Node3D
	_arm_l = _upper.get_node("ArmL") as Node3D
	_arm_r = _upper.get_node("ArmR") as Node3D
	_fore_l = _arm_l.get_node("Fore") as Node3D
	_fore_r = _arm_r.get_node("Fore") as Node3D
	_leg_l = _hips.get_node("LegL") as Node3D
	_leg_r = _hips.get_node("LegR") as Node3D
	_shin_l = _leg_l.get_node("Shin") as Node3D
	_shin_r = _leg_r.get_node("Shin") as Node3D
	var socket: Node3D = _fore_r.get_node("ToolSocket") as Node3D
	for tool_name in ["WBroom", "WFlash", "WTrap", "WVacuum"]:
		_tools.append(socket.get_node(tool_name) as Node3D)
	for node in find_children("*", "VisualInstance3D", true, false):
		(node as VisualInstance3D).layers = BODY_VISUAL_LAYER
	var current: Variant = _char.get("current_tool")
	if current is int:
		_set_tool(current)
	else:
		_set_tool(0)
	if _char.has_signal("tool_changed"):
		_char.connect("tool_changed", _set_tool)
	if _char.has_signal("tool_used"):
		_char.connect("tool_used", _on_tool_used)


func _set_tool(id: int) -> void:
	_tool = wrapi(id, 0, _tools.size())
	for i in _tools.size():
		_tools[i].visible = i == _tool


func _on_tool_used(tool_id: int, _active: bool) -> void:
	_use_tool = tool_id
	_use_t = 1.0


func _process(delta: float) -> void:
	_t += delta
	var vel: Vector3 = _char.velocity
	var planar: Vector3 = Vector3(vel.x, 0.0, vel.z)
	var speed: float = planar.length()
	var grounded: bool = _is_grounded()
	var local_vel: Vector3 = _char.global_basis.inverse() * planar
	# Hacia atrás el ciclo de piernas se invierte.
	var dir_sign: float = -1.0 if -local_vel.z < -0.5 else 1.0
	var moving: bool = speed > 0.3 and grounded
	_move_blend = move_toward(_move_blend, 1.0 if moving else 0.0, 7.0 * delta)
	_air_blend = move_toward(_air_blend, 0.0 if grounded else 1.0, 8.0 * delta)
	if moving:
		_phase += TAU * speed / stride_length * delta
	var pitch: float = 0.0
	if _pivot != null:
		pitch = _pivot.rotation.x
	_use_t = maxf(0.0, _use_t - delta / 0.45)
	var use_p: float = 1.0 - _use_t
	var use_arc: float = sin(PI * use_p) if _use_t > 0.0 else 0.0

	# --- piernas
	var leg_angle: float = sin(_phase) * leg_swing * _move_blend * dir_sign * (1.0 - _air_blend)
	_leg_l.rotation.x = leg_angle + 0.3 * _air_blend
	_leg_r.rotation.x = -leg_angle + 0.3 * _air_blend
	var lift_l: float = maxf(0.0, cos(_phase)) * knee_flex * _move_blend
	var lift_r: float = maxf(0.0, -cos(_phase)) * knee_flex * _move_blend
	_shin_l.rotation.x = -lift_l - 0.7 * _air_blend
	_shin_r.rotation.x = -lift_r - 0.7 * _air_blend

	# --- torso: giro al andar, inclinación y movimientos de uso
	var twist: float = sin(_phase) * 0.14 * _move_blend * dir_sign
	var lean: float = -0.05 * _move_blend
	if _use_t > 0.0:
		if _use_tool == 0:
			twist += (use_p - 0.5) * 1.6 * use_arc
			lean -= 0.15 * use_arc
		elif _use_tool == 2:
			lean -= 0.55 * use_arc
	_upper.rotation = Vector3(lean, twist, 0.0)
	_upper.scale.y = 1.0 + sin(_t * 1.9) * 0.008

	# --- cabeza: sigue la inclinación de la cámara
	_head.rotation = Vector3(clampf(pitch * 0.8, -0.8, 0.8) - lean, -twist * 0.5, 0.0)

	# --- brazos
	var pose: Array = POSES[_tool]
	var swing: float = sin(_phase) * arm_swing * _move_blend * dir_sign
	var r_up: float = pose[0]
	if _tool == 1:
		r_up += clampf(pitch, -0.9, 0.9) * 0.9
	var l_up: float = pose[2]
	r_up += swing * FREE_R[_tool]
	l_up -= swing * FREE_L[_tool]
	var r_fore: float = pose[1]
	if _use_t > 0.0:
		if _use_tool == 0:
			r_up += 0.7 * use_arc
			l_up += 0.7 * use_arc
		elif _use_tool == 2:
			r_up -= 0.5 * use_arc
			l_up -= 0.5 * use_arc
		elif _use_tool == 1:
			r_fore += 0.5 * use_arc
	var shake: float = 0.0
	if _tool == 3 and _prop_bool("vacuum_active"):
		shake = sin(_t * 45.0) * 0.04
	_arm_r.rotation = Vector3(r_up + shake, 0.0, -0.08)
	_fore_r.rotation.x = r_fore
	_arm_l.rotation = Vector3(l_up + shake, 0.0, 0.08)
	_fore_l.rotation.x = pose[3]

	# --- caderas: rebote al andar, peso que se desplaza en reposo
	var drop: float = bob * absf(sin(_phase)) * _move_blend + 0.06 * _air_blend
	_hips.position = _hips_rest + Vector3(0.0, -drop, 0.0)
	_hips.rotation.z = sin(_t * 0.8) * 0.015 * (1.0 - _move_blend)


func _prop_bool(prop: StringName) -> bool:
	var value: Variant = _char.get(prop)
	return value is bool and value


## Las copias remotas (red) no se simulan: el suelo llega replicado en la propiedad `grounded` del personaje.
func _is_grounded() -> bool:
	var value: Variant = _char.get("grounded")
	if value is bool:
		return value
	return _char.is_on_floor()

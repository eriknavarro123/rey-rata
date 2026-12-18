extends Node3D
## Puerta de salida del recinto (el hueco del cerramiento sur, x -1.5..1.5, y 0..2.4).
## - Cerrada: dos hojas macizas (AnimatableBody3D) bloquean el paso de todos.
## - Abierta (set_open(true)): las hojas giran hacia fuera, se desactiva su colisión (así nunca estorban), se enciende
##   la luz verde y aparece un haz de luz verde visible desde todo el jardín.
## - ExitZone (Area3D): zona de extracción justo al otro lado. Cuando la puerta está abierta y una rata entra en ella,
##   el servidor emite rat_escaped (game_manager.gd decide entonces la victoria de las ratas).
## - Además, el servidor comprueba cada fotograma la posición de las ratas (no depende de la física): una rata que
##   llega al hueco de la puerta abierta ha escapado. Así también se detecta a las ratas de otros jugadores, que en
##   el servidor son copias que solo se mueven por red.
## Cada peer abre su propia copia de la puerta (la colisión debe cambiar en todos porque el movimiento es local);
## el estado (abierta / cerrada) lo replica GameManager.

signal rat_escaped(rat: Node3D)

@export var open_angle_deg: float = 100.0
@export var open_time: float = 1.2
## Materiales de la lámpara sobre la puerta (rojo = cerrada, verde = abierta).
@export var lamp_closed: Material
@export var lamp_open: Material
## Zona de salida en coordenadas locales de la puerta (z > 0 es el exterior, z < 0 el jardín):
## |x| <= exit_half_width y z entre exit_z_min y exit_z_max. Con exit_z_min negativo la rata gana al llegar
## a esa distancia del muro (en metros) aunque todavía no haya cruzado.
@export var exit_half_width: float = 2.0
@export var exit_z_min: float = -1.5
@export var exit_z_max: float = 2.5

var is_open: bool = false

var _tween: Tween
var _escaped: bool = false

@onready var _left: Node3D = $LeftHinge
@onready var _right: Node3D = $RightHinge
@onready var _left_shape: CollisionShape3D = $LeftHinge/Leaf/Shape
@onready var _right_shape: CollisionShape3D = $RightHinge/Leaf/Shape
@onready var _lamp: MeshInstance3D = $Lamp
@onready var _beacon: MeshInstance3D = $Beacon
@onready var _zone: Area3D = $ExitZone


func _ready() -> void:
	add_to_group("exit_door")
	_zone.body_entered.connect(_on_zone_body_entered)
	_apply_state(false)


## Red de seguridad (solo servidor): con la puerta abierta, si alguna rata viva está en la zona de salida, ha escapado.
func _physics_process(_delta: float) -> void:
	if _escaped or not is_open or not multiplayer.is_server():
		return
	for rat in get_tree().get_nodes_in_group("rats"):
		if _rat_in_exit(rat as Node3D):
			_escape(rat as Node3D)
			return


func _rat_in_exit(rat: Node3D) -> bool:
	if rat == null or rat.is_queued_for_deletion() or bool(rat.get("is_captured")):
		return false
	var local: Vector3 = to_local(rat.global_position)
	return absf(local.x) <= exit_half_width and local.z >= exit_z_min and local.z <= exit_z_max \
		and local.y > -1.0 and local.y < 3.5


func _escape(rat: Node3D) -> void:
	if _escaped:
		return
	_escaped = true
	print("[ExitDoor] Una rata ha salido por la puerta: %s" % str(rat.get("display_name")))
	rat_escaped.emit(rat)


## Abre o cierra la puerta (con animación). Se llama en todos los peers cuando cambia GameManager.door_open.
func set_open(open: bool, animate: bool = true) -> void:
	if open == is_open:
		return
	is_open = open
	if not is_open:
		_escaped = false
	_apply_state(animate)


func _apply_state(animate: bool) -> void:
	var angle: float = deg_to_rad(open_angle_deg) if is_open else 0.0
	# Con la puerta abierta las hojas no tienen colisión: el paso queda libre pase lo que pase con la animación.
	_left_shape.set_deferred("disabled", is_open)
	_right_shape.set_deferred("disabled", is_open)
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if animate and is_inside_tree():
		_tween = create_tween()
		_tween.set_parallel(true)
		_tween.tween_property(_left, "rotation:y", -angle, open_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_tween.tween_property(_right, "rotation:y", angle, open_time).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		_left.rotation.y = -angle
		_right.rotation.y = angle
	_lamp.material_override = lamp_open if is_open else lamp_closed
	_beacon.visible = is_open


func _on_zone_body_entered(body: Node3D) -> void:
	# Solo el servidor (o una escena sin red) da por buena una huida.
	if not is_open or not multiplayer.is_server():
		return
	if body.is_in_group("rats") and not bool(body.get("is_captured")):
		_escape(body)

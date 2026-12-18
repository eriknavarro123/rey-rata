extends CharacterBody3D
## Cámara de depuración temporal.
## - Modo NOCLIP (por defecto): vuelo libre sin colisiones.
## - Modo COLISIÓN: camina con gravedad y colisiona con el mapa usando la
##   cápsula del perfil elegido (Rata / Gato / Dueño) para probar los conductos.
## - F1..F8 teletransportan a distintas zonas; F4 da una vista aérea (los techos se ocultan solos).
## - 1/2/3 JUEGAN con la Rata/Gato/Dueño reales y todas sus habilidades (lo gestiona PlayerSwitcher, que escucha
##   la señal play_requested; la tecla 0 vuelve a esta cámara). Shift+1/2/3 mantiene el antiguo perfil de colisión.

## Se emite al pulsar 1/2/3: "rat", "cat" u "owner".
signal play_requested(who: String)

@export var move_speed: float = 6.0
@export var fast_multiplier: float = 2.5
@export var mouse_sensitivity: float = 0.0025
@export var gravity: float = 20.0

const PROFILES: Dictionary = {
	KEY_1: {"name": "Rata", "height": 0.4, "radius": 0.15, "play": "rat"},
	KEY_2: {"name": "Gato", "height": 0.8, "radius": 0.25, "play": "cat"},
	KEY_3: {"name": "Dueño", "height": 1.8, "radius": 0.35, "play": "owner"},
}

## tecla -> [posición, giro (yaw), inclinación (pitch)]
const TELEPORTS: Dictionary = {
	KEY_F1: [Vector3(-9.0, 1.8, -2.5), 0.0, 0.0],
	KEY_F2: [Vector3(4.5, 1.8, -8.0), -PI * 0.5, 0.0],
	KEY_F3: [Vector3(-9.5, 1.8, 2.0), PI, 0.0],
	KEY_F4: [Vector3(0.0, 70.0, 56.0), 0.0, -1.0],
	KEY_F5: [Vector3(-26.0, 1.8, -2.0), 0.0, 0.0],
	KEY_F6: [Vector3(-16.0, 1.8, -25.0), -PI * 0.5, 0.0],
	KEY_F7: [Vector3(24.0, 1.8, -3.0), 0.0, 0.0],
	KEY_F8: [Vector3(0.0, 1.8, 19.0), PI, 0.0],
}

@onready var _head: Camera3D = $Head
@onready var _shape: CollisionShape3D = $CollisionShape3D
@onready var _info: Label = $HUD/Info

var _pitch: float = 0.0
var _noclip: bool = true
var _ceiling_on: bool = true
var _profile: Dictionary = PROFILES[KEY_3]


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_profile(_profile)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -PI / 2.0 + 0.01, PI / 2.0 - 0.01)
		_head.rotation.x = _pitch
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_F:
			_noclip = not _noclip
			velocity = Vector3.ZERO
			_refresh_hud()
		elif PROFILES.has(event.keycode):
			if event.shift_pressed:
				_apply_profile(PROFILES[event.keycode])
			else:
				play_requested.emit(PROFILES[event.keycode]["play"])
		elif TELEPORTS.has(event.keycode):
			var tp: Array = TELEPORTS[event.keycode]
			global_position = tp[0]
			rotation.y = tp[1]
			_pitch = tp[2]
			_head.rotation.x = _pitch
			if tp[0].y > 10.0:
				_noclip = true
			_refresh_hud()


func _physics_process(delta: float) -> void:
	# Oculta los techos cuando la cámara está por encima (vista aérea).
	var want_ceiling: bool = _head.global_position.y < 5.3
	if want_ceiling != _ceiling_on:
		_ceiling_on = want_ceiling
		get_tree().call_group("ceiling", "set_visible", want_ceiling)
	var speed: float = move_speed
	if Input.is_physical_key_pressed(KEY_SHIFT):
		speed *= fast_multiplier

	var forward: float = _axis(KEY_S, KEY_W)
	var strafe: float = _axis(KEY_A, KEY_D)

	if _noclip:
		var vertical: float = _axis(KEY_Q, KEY_E)
		var dir: Vector3 = _head.global_basis * Vector3(strafe, 0.0, -forward) + Vector3.UP * vertical
		global_position += dir.limit_length(1.0) * speed * delta
		velocity = Vector3.ZERO
	else:
		var dir: Vector3 = (global_basis * Vector3(strafe, 0.0, -forward)).limit_length(1.0)
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		if is_on_floor():
			velocity.y = -0.5
		else:
			velocity.y -= gravity * delta
		move_and_slide()


func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


func _apply_profile(profile: Dictionary) -> void:
	_profile = profile
	var capsule: CapsuleShape3D = _shape.shape as CapsuleShape3D
	capsule.radius = profile["radius"]
	capsule.height = profile["height"]
	# Ojos casi en lo alto de la cápsula.
	_head.position.y = profile["height"] * 0.5 - 0.05
	# Evita que la cápsula quede hundida en el suelo al crecer.
	global_position.y = maxf(global_position.y, profile["height"] * 0.5 + 0.02)
	_refresh_hud()


func _refresh_hud() -> void:
	var mode: String = "NOCLIP (vuelo)" if _noclip else "COLISIONES (caminar)"
	_info.text = "Perfil: %s (altura %.1f)  |  Modo: %s\nWASD mover · Ratón mirar · Shift rápido · Q/E bajar/subir (noclip) · Esc libera el ratón\n1 / 2 / 3 JUGAR como Rata / Gato / Dueño (o 7 / 8 / 9) · Shift+1/2/3 solo perfil de colisión · F noclip/colisiones · F9 Calidad gráfica\nF1 Cocina · F2 Almacén · F3 Terraza · F4 Vista aérea · F5 Ala oeste · F6 Pasillo · F7 Ala este · F8 Huerto\n0 volver a esta cámara (estando jugando) · Retroceso reiniciar quesos y ratas de prueba" % [
		_profile["name"], _profile["height"], mode
	]

extends "res://scripts/players/player_base.gd"
## Rata: pequeña, rápida y ágil (cápsula 0.4 m, cabe en los conductos de 0.6).
## - Sprint con barra de resistencia (stamina).
## - E: recoge quesos al instante y desactiva trampas manteniendo la tecla 2 s.
## - Chilla cada pocos segundos (sonido 3D) para que el Dueño y los gatos no puedan esconderla para siempre.
## - Deja una estela de olor (scent_points) que los gatos ven al concentrarse.
## - Contador de quesos en pantalla; quien más lleva ve el mensaje dorado de "Rey Rata".
## - Puede quedar pegada en una trampa (stick) o ser capturada (capture): emite `captured` y queda inerte;
##   quien gestione la partida convierte a ese jugador en gato.

## Cada peer simula su propia rata; el resto ve copias que se actualizan por red (MultiplayerSynchronizer).

signal cheese_changed(count: int)
signal captured(rat: Node3D, by: Node3D)
signal squeaked(rat: Node3D)

@export_group("Movimiento")
@export var sprint_speed: float = 8.5
@export var jump_velocity: float = 5.7
@export_group("Resistencia")
@export var stamina_max: float = 100.0
@export var stamina_drain: float = 28.0
@export var stamina_regen: float = 16.0
@export var stamina_regen_delay: float = 1.0
## Tras agotarse, la rata no puede volver a correr hasta recuperar esta cantidad.
@export var stamina_resume: float = 20.0
@export_group("Interacción")
@export var disarm_time: float = 2.0
## Cada salto estando pegada acorta el pegamento estos segundos.
@export var struggle_reduction: float = 0.3
@export_group("Chillido")
@export var squeak_interval_min: float = 3.0
@export var squeak_interval_max: float = 5.0
## Multiplica el intervalo mientras corre (correr hace más ruido).
@export var squeak_sprint_factor: float = 0.6
@export_group("Olor")
@export var scent_interval: float = 0.3
@export var scent_lifetime: float = 15.0
@export var scent_max_points: int = 60

const SQUEAK_RATE: int = 22050

static var _squeak_stream: AudioStreamWAV

## Quesos recogidos. Se replica: el setter avisa a animadores y etiqueta también en las copias remotas.
var cheese_count: int = 0:
	set(value):
		if value == cheese_count:
			return
		cheese_count = value
		cheese_changed.emit(value)
		if is_node_ready():
			_refresh_cheese_label()
var is_captured: bool = false
var is_king: bool = false
var is_sprinting: bool = false
## true mientras mantiene E sobre una trampa (lo lee el animador para que "roa" la trampa).
var is_disarming: bool = false
## Replicado: ¿está pegada en una trampa? (las copias remotas no pueden usar el reloj local).
var stuck_flag: bool = false
var stamina: float = 100.0
## Estela de olor: xyz = posición en el mundo, w = instante de creación (segundos, ver now()).
var scent_points: Array[Vector4] = []

var _exhausted: bool = false
var _stamina_idle: float = 0.0
var _stuck_until: float = 0.0
var _squeak_timer: float = 0.0
var _scent_timer: float = 0.0
var _target: Area3D
var _disarm_progress: float = 0.0
var _banner_tween: Tween
var _king_timer: float = 0.0

@onready var _interact_area: Area3D = $InteractArea
@onready var _squeak: AudioStreamPlayer3D = $Squeak
@onready var _cheese_label: Label = $HUD/CheeseLabel
@onready var _king_banner: Label = $HUD/KingBanner
@onready var _stamina_bar: ProgressBar = $HUD/StaminaBar
@onready var _prompt: Label = $HUD/Prompt
@onready var _disarm_bar: ProgressBar = $HUD/DisarmBar


func _player_ready() -> void:
	# Las manos y herramientas en primera persona del Dueño no se ven desde la cámara de la rata.
	if camera != null:
		camera.cull_mask = camera.cull_mask & ~VISUAL_VIEWMODEL
	stamina = stamina_max
	_squeak.stream = _get_squeak_stream()
	# El chillido propio suena más bajo para quien controla la rata; el resto lo oye a volumen normal.
	if is_local:
		_squeak.volume_db -= 12.0
	_squeak_timer = randf_range(0.4, squeak_interval_max)
	_disarm_bar.max_value = disarm_time
	_disarm_bar.visible = false
	_prompt.visible = false
	_king_banner.visible = false
	_stamina_bar.max_value = stamina_max
	_refresh_cheese_label()


func _player_physics(delta: float) -> void:
	if is_captured:
		return
	if is_local:
		_local_physics(delta)
	elif not is_networked:
		_remote_physics(delta)
	_update_squeak(delta)
	_update_scent(delta)


# --------------------------------------------------------------------------- movimiento
func _local_physics(delta: float) -> void:
	var stuck: bool = is_stuck()
	if stuck and input_enabled and Input.is_action_just_pressed("jump"):
		_stuck_until -= struggle_reduction
		stuck = is_stuck()
	var wish: Vector3 = Vector3.ZERO
	if input_enabled and not stuck:
		wish = get_wish_direction()
	_update_sprint(delta, wish.length_squared() > 0.01)
	var speed: float = sprint_speed if is_sprinting else walk_speed
	speed *= get_speed_multiplier()
	if input_enabled and not stuck and is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity
	simulate_ground(delta, wish, speed)
	move_and_slide()
	apply_pull(delta)
	_update_interaction(delta, stuck)
	_update_hud(stuck)
	stuck_flag = stuck
	# Otra rata puede haber superado (o perdido) tu cuenta de quesos: se revisa la corona unas veces por segundo.
	_king_timer -= delta
	if _king_timer <= 0.0:
		_king_timer = 0.4
		refresh_king_status()


## Simulación pasiva de una rata de la escena de preview que no controla nadie: solo gravedad y succión.
## En una partida en red las copias remotas no se simulan: su posición llega replicada.
func _remote_physics(delta: float) -> void:
	simulate_ground(delta, Vector3.ZERO, 0.0)
	move_and_slide()
	apply_pull(delta)


func _update_sprint(delta: float, moving: bool) -> void:
	if _exhausted and stamina >= stamina_resume:
		_exhausted = false
	is_sprinting = moving and not _exhausted and stamina > 0.0 and Input.is_action_pressed("sprint")
	if is_sprinting:
		stamina = maxf(0.0, stamina - stamina_drain * delta)
		_stamina_idle = 0.0
		if stamina <= 0.0:
			_exhausted = true
			is_sprinting = false
	else:
		_stamina_idle += delta
		if _stamina_idle >= stamina_regen_delay:
			stamina = minf(stamina_max, stamina + stamina_regen * delta)


# --------------------------------------------------------------------------- interacción
func _update_interaction(delta: float, stuck: bool) -> void:
	is_disarming = false
	var target: Area3D = null
	if input_enabled and not stuck:
		target = _find_target()
	if target != _target:
		_target = target
		_disarm_progress = 0.0
	if target == null:
		return
	if target.is_in_group("cheese"):
		if Input.is_action_just_pressed("interact"):
			var value: int = int(target.call("collect", self))
			if value > 0:
				add_cheese(value)
			_target = null
	elif target.is_in_group("glue_trap"):
		if Input.is_action_pressed("interact"):
			is_disarming = true
			_disarm_progress += delta
			if _disarm_progress >= disarm_time:
				target.call("disarm", self)
				_disarm_progress = 0.0
				_target = null
		else:
			_disarm_progress = 0.0


## Interactuable más cercano dentro del alcance: quesos o trampas aún armadas.
func _find_target() -> Area3D:
	var best: Area3D = null
	var best_dist: float = INF
	for area in _interact_area.get_overlapping_areas():
		if area.is_queued_for_deletion():
			continue
		var valid: bool = area.is_in_group("cheese")
		if area.is_in_group("glue_trap") and area.is_armed:
			valid = true
		if not valid:
			continue
		var dist: float = area.global_position.distance_squared_to(global_position)
		if dist < best_dist:
			best = area
			best_dist = dist
	return best


# --------------------------------------------------------------------------- quesos y Rey Rata
func add_cheese(amount: int = 1) -> void:
	cheese_count += amount
	get_tree().call_group("rats", "refresh_king_status")


## Rey Rata = quien tiene estrictamente más quesos que cualquier otra rata viva (y al menos uno).
## Se llama en todas las ratas cuando alguien recoge un queso o es capturado.
func refresh_king_status() -> void:
	var best: int = 0
	var holders: int = 0
	for rat in get_tree().get_nodes_in_group("rats"):
		var count: int = rat.cheese_count
		if count > best:
			best = count
			holders = 1
		elif count == best and count > 0:
			holders += 1
	var king_now: bool = cheese_count > 0 and cheese_count == best and holders == 1
	if king_now and not is_king:
		is_king = true
		_show_king_banner()
	elif not king_now and is_king:
		is_king = false
	_refresh_cheese_label()


func _refresh_cheese_label() -> void:
	var text: String = "Quesos: %d" % cheese_count
	if is_king:
		text += "  ·  REY RATA"
	_cheese_label.text = text
	var color: Color = Color(1.0, 0.84, 0.15) if is_king else Color(1.0, 0.93, 0.55)
	_cheese_label.add_theme_color_override("font_color", color)


func _show_king_banner() -> void:
	if not is_local:
		return
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_king_banner.visible = true
	_king_banner.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(_king_banner, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(3.0)
	_banner_tween.tween_property(_king_banner, "modulate:a", 0.0, 0.8)
	_banner_tween.tween_callback(_king_banner.hide)


# --------------------------------------------------------------------------- pegamento y captura
func stick(duration: float) -> void:
	if is_captured:
		return
	if is_remote_copy():
		# La trampa la dispara el servidor, pero quien se queda pegado es el jugador que controla esta rata.
		rpc_id(get_multiplayer_authority(), "_net_stick", duration)
		return
	_stuck_until = maxf(_stuck_until, now() + duration)
	_disarm_progress = 0.0


@rpc("any_peer", "call_remote", "reliable")
func _net_stick(duration: float) -> void:
	if is_local and _is_trusted_sender():
		stick(duration)


func is_stuck() -> bool:
	if is_remote_copy():
		return stuck_flag
	return now() < _stuck_until


func capture(by: Node3D) -> void:
	if is_captured:
		return
	is_captured = true
	is_king = false
	remove_from_group("rats")
	add_to_group("captured_rats")
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	visible = false
	if camera != null:
		camera.current = false
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud != null:
		hud.visible = false
	_squeak.stop()
	captured.emit(self, by)
	get_tree().call_group("rats", "refresh_king_status")


# --------------------------------------------------------------------------- chillido
func _update_squeak(delta: float) -> void:
	_squeak_timer -= delta
	if _squeak_timer > 0.0:
		return
	var factor: float = squeak_sprint_factor if is_sprinting else 1.0
	_squeak_timer = randf_range(squeak_interval_min, squeak_interval_max) * factor
	_squeak.pitch_scale = randf_range(0.9, 1.15)
	_squeak.play()
	squeaked.emit(self)


static func _get_squeak_stream() -> AudioStreamWAV:
	if _squeak_stream == null:
		_squeak_stream = _build_squeak()
	return _squeak_stream


## Sintetiza un "pi-pi" agudo (dos barridos de frecuencia) en un AudioStreamWAV de 16 bits; sin archivos externos.
static func _build_squeak() -> AudioStreamWAV:
	# [inicio s, fin s, frecuencia inicial Hz, frecuencia final Hz]
	var pulses: Array = [[0.0, 0.11, 2900.0, 4300.0], [0.15, 0.27, 3300.0, 4700.0]]
	var total: int = int(SQUEAK_RATE * 0.28)
	var data := PackedByteArray()
	data.resize(total * 2)
	var phase: float = 0.0
	for i in total:
		var t: float = float(i) / float(SQUEAK_RATE)
		var sample: float = 0.0
		for pulse in pulses:
			var t0: float = pulse[0]
			var t1: float = pulse[1]
			if t >= t0 and t < t1:
				var u: float = (t - t0) / (t1 - t0)
				var freq: float = lerpf(float(pulse[2]), float(pulse[3]), u) + sin(t * 70.0) * 160.0
				phase += TAU * freq / float(SQUEAK_RATE)
				var envelope: float = pow(sin(PI * u), 0.6)
				sample = (sin(phase) + 0.3 * sin(2.0 * phase)) * envelope * 0.5
		data.encode_s16(i * 2, int(clampf(sample, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SQUEAK_RATE
	wav.stereo = false
	wav.data = data
	return wav


# --------------------------------------------------------------------------- olor
func _update_scent(delta: float) -> void:
	_scent_timer -= delta
	if _scent_timer > 0.0:
		return
	_scent_timer = scent_interval
	var t: float = now()
	scent_points.append(Vector4(global_position.x, global_position.y + 0.1, global_position.z, t))
	while scent_points.size() > scent_max_points or (not scent_points.is_empty() and t - scent_points[0].w > scent_lifetime):
		scent_points.pop_front()


# --------------------------------------------------------------------------- HUD
func _update_hud(stuck: bool) -> void:
	_stamina_bar.value = stamina
	_stamina_bar.modulate = Color(1.0, 0.35, 0.3) if _exhausted else Color(1.0, 1.0, 1.0)
	var prompt: String = ""
	if stuck:
		prompt = "¡Pegamento! Pulsa ESPACIO repetidamente para soltarte"
	elif is_instance_valid(_target):
		if _target.is_in_group("cheese"):
			prompt = "[E] Recoger queso"
		else:
			prompt = "[E] Mantén para desactivar la trampa"
	_prompt.text = prompt
	_prompt.visible = prompt != ""
	_disarm_bar.visible = _disarm_progress > 0.0
	_disarm_bar.value = _disarm_progress

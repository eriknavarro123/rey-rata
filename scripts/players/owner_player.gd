extends "res://scripts/players/player_base.gd"
## Dueño de la casa: primera persona, 1.8 m. Herramientas (teclas 1-4 o rueda del ratón):
##  1 Escoba      – clic: golpe cuerpo a cuerpo (hitbox delante, del suelo a 1.5 m).
##  2 Linterna    – clic: enciende/apaga. Las ratas dentro del cono (y a la vista) van más lentas.
##  3 Trampa      – clic: coloca una trampa de pegamento donde apuntas (máximo 3 a la vez).
##  4 Aspiradora  – mantener clic: tira de las ratas hacia la boquilla, a ras de suelo, y las captura al llegar.
##                  Su boquilla va baja, así que alcanza a ratas bajo muebles y en la boca de los conductos.
## Las animaciones no están aquí: owner_view_animator.gd (primera persona) y owner_body_animator.gd (el cuerpo que ven
## los demás) escuchan las señales tool_changed / tool_used y leen vacuum_active.
##
## En red el Dueño puede ser cualquier jugador (se sortea al empezar). Sus capturas las valida el servidor; sus trampas
## las crea el servidor a petición suya (NetworkManager.request_trap); a los demás se les replica net_tool, flash_on y
## vacuum_active (para ver su herramienta y la linterna) y el evento de uso por RPC.
##
## Sonidos (sintetizados por código, sin archivos): clic de linterna, trampa y motor de la aspiradora. Son
## AudioStreamPlayer3D, así que los demás jugadores los oyen según la distancia. Ver la sección "sonido" al final.
## (El Dueño no tiene sonido de pasos.)

signal tool_changed(tool_id: int)
## Se emite al usar la herramienta (golpe de escoba, clic de linterna con su nuevo estado, trampa colocada).
signal tool_used(tool_id: int, active: bool)
signal rat_captured(rat: Node3D)

enum ToolId { BROOM, FLASHLIGHT, TRAP, VACUUM }

const TRAP_SCENE: PackedScene = preload("res://scenes/props/glue_trap.tscn")
const TOOL_COUNT: int = 4
const TOOL_NAMES: Array[String] = ["Escoba", "Linterna", "Trampa", "Aspiradora"]
const TOOL_HINTS: Array[String] = [
	"Clic: barrer delante de ti",
	"Clic: encender / apagar · ralentiza a las ratas dentro del haz",
	"Clic: colocar una trampa de pegamento en el suelo",
	"Mantén clic: aspirar ratas del suelo y de huecos estrechos",
]
const COLOR_ACTIVE: Color = Color(1.0, 0.9, 0.35)
const COLOR_INACTIVE: Color = Color(0.75, 0.75, 0.75)
const GHOST_OK: Color = Color(0.3, 1.0, 0.4, 0.45)
const GHOST_BAD: Color = Color(1.0, 0.3, 0.3, 0.45)
const SFX_RATE: int = 22050

@export_group("Escoba")
@export var broom_cooldown: float = 0.75
@export var broom_active_time: float = 0.2
@export_group("Linterna")
@export var flashlight_slow_factor: float = 0.55
@export var flashlight_tick: float = 0.1
@export_group("Trampas")
@export var max_traps: int = 3
@export var trap_reach: float = 3.5
@export_group("Aspiradora")
@export var vacuum_range: float = 3.2
@export var vacuum_half_angle_deg: float = 28.0
@export var vacuum_pull_near: float = 6.5
@export var vacuum_pull_far: float = 2.5
@export var vacuum_capture_radius: float = 0.6
@export_group("Sonido")
## Volumen (dB) de cada sonido. Cuanto más negativo, más bajo. Sube o baja estos valores para equilibrarlos.
@export var click_volume_db: float = 0.0
@export var trap_volume_db: float = 2.0
@export var vacuum_volume_db: float = -12.0
## Lo que se reduce el volumen de la aspiradora para quien controla al Dueño (los demás la oyen entera).
@export var own_sound_reduction_db: float = 6.0

static var _click_on_stream: AudioStreamWAV
static var _click_off_stream: AudioStreamWAV
static var _trap_stream: AudioStreamWAV
static var _vacuum_stream: AudioStreamWAV

var current_tool: int = ToolId.BROOM
## Replicado: herramienta que lleva el Dueño (las copias remotas la leen para mostrarla).
var net_tool: int = ToolId.BROOM
## Replicado: ¿linterna encendida?
var flash_on: bool = true
## Replicado: true mientras la aspiradora está succionando (también lo leen los animadores).
var vacuum_active: bool = false

var _broom_cd: float = 0.0
var _broom_active: float = 0.0
var _flash_timer: float = 0.0
var _hud_timer: float = 0.0
var _models: Array[Node3D] = []
var _tool_labels: Array[Label] = []
var _hint_override: bool = false
var _hint_until: float = 0.0
var _ghost_material := StandardMaterial3D.new()
var _query := PhysicsRayQueryParameters3D.new()
var _click_sound: AudioStreamPlayer3D
var _trap_sound: AudioStreamPlayer3D
var _vacuum_sound: AudioStreamPlayer3D

@onready var _broom_hitbox: Area3D = $BroomHitbox
@onready var _flashlight: SpotLight3D = $CameraPivot/Camera3D/Flashlight
@onready var _rig: Node3D = $CameraPivot/Camera3D/Tools
@onready var _vacuum_fx: Node3D = $VacuumFX
@onready var _trap_ghost: MeshInstance3D = $TrapGhost
@onready var _hint: Label = $HUD/HintLabel


func _player_ready() -> void:
	# El propio Dueño no ve su cuerpo en tercera persona (solo sus manos y herramientas); los demás sí.
	if camera != null:
		camera.cull_mask = camera.cull_mask & ~VISUAL_OWNER_BODY
	_query.collision_mask = MASK_WORLD
	_ghost_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_material.albedo_color = GHOST_OK
	_trap_ghost.material_override = _ghost_material
	# La silueta de la trampa solo la ve el propio Dueño.
	_trap_ghost.layers = VISUAL_VIEWMODEL
	_trap_ghost.visible = false
	_vacuum_fx.visible = false
	_broom_hitbox.monitoring = false
	for model_name in ["BroomModel", "FlashlightModel", "TrapModel", "VacuumModel"]:
		_models.append(_rig.get_node(model_name) as Node3D)
	for i in TOOL_COUNT:
		_tool_labels.append(get_node("HUD/ToolBar/Tool%d" % (i + 1)) as Label)
	select_tool(ToolId.BROOM)
	_setup_audio()


func _player_input(event: InputEvent) -> void:
	if event.is_action_pressed("tool_next"):
		select_tool(current_tool + 1)
	elif event.is_action_pressed("tool_prev"):
		select_tool(current_tool - 1)
	else:
		for i in TOOL_COUNT:
			if event.is_action_pressed("tool_%d" % (i + 1)):
				select_tool(i)


func _player_physics(delta: float) -> void:
	# El motor de la aspiradora suena igual en el Dueño local y en sus copias remotas (por estado replicado).
	_update_audio()
	if not is_local:
		_update_remote_visuals()
		return
	var wish: Vector3 = Vector3.ZERO
	if input_enabled:
		wish = get_wish_direction()
	simulate_ground(delta, wish, walk_speed * get_speed_multiplier())
	move_and_slide()

	_broom_cd = maxf(0.0, _broom_cd - delta)
	var can_act: bool = input_enabled and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var pressed: bool = can_act and Input.is_action_just_pressed("primary")
	var held: bool = can_act and Input.is_action_pressed("primary")
	match current_tool:
		ToolId.BROOM:
			if pressed and _broom_cd <= 0.0:
				_swing_broom()
		ToolId.FLASHLIGHT:
			if pressed:
				_toggle_flashlight()
		ToolId.TRAP:
			if pressed:
				_place_trap()
	vacuum_active = held and current_tool == ToolId.VACUUM

	_update_broom(delta)
	_update_flashlight(delta)
	_update_vacuum()
	_update_trap_ghost()
	_hud_timer -= delta
	if _hud_timer <= 0.0:
		# El contador de trampas cambia también cuando una rata las sabotea o las crea el servidor.
		_hud_timer = 0.3
		_refresh_hud()
	if _hint_override and now() > _hint_until:
		_hint_override = false
		_hint.text = TOOL_HINTS[current_tool]


## Copia remota del Dueño (otro jugador lo ve): herramienta en la mano, linterna y cono de la aspiradora.
func _update_remote_visuals() -> void:
	if net_tool != current_tool:
		select_tool(net_tool)
	_flashlight.visible = current_tool == ToolId.FLASHLIGHT and flash_on
	_update_vacuum_fx()


# --------------------------------------------------------------------------- herramientas
func select_tool(id: int) -> void:
	current_tool = wrapi(id, 0, TOOL_COUNT)
	net_tool = current_tool
	if is_local:
		vacuum_active = false
	_vacuum_fx.visible = false
	_trap_ghost.visible = false
	for i in _models.size():
		_models[i].visible = i == current_tool
	_flashlight.visible = current_tool == ToolId.FLASHLIGHT and flash_on
	_hint_override = false
	_hint.text = TOOL_HINTS[current_tool]
	_refresh_hud()
	tool_changed.emit(current_tool)


## Avisa a los animadores y, en red, a las copias remotas (para que se vea el golpe, el clic, la trampa...).
func _emit_tool_used(id: int, active: bool) -> void:
	tool_used.emit(id, active)
	if is_networked and is_local and not multiplayer.get_peers().is_empty():
		rpc("_net_tool_used", id, active)


@rpc("authority", "call_remote", "unreliable")
func _net_tool_used(id: int, active: bool) -> void:
	tool_used.emit(id, active)


# --- escoba
func _swing_broom() -> void:
	_broom_cd = broom_cooldown
	_broom_active = broom_active_time
	_broom_hitbox.monitoring = true
	_emit_tool_used(ToolId.BROOM, true)


func _update_broom(delta: float) -> void:
	if _broom_active <= 0.0:
		return
	_broom_active -= delta
	for body in _broom_hitbox.get_overlapping_bodies():
		if body.is_in_group("rats") and body.has_method("capture"):
			report_capture(body)
			rat_captured.emit(body)
	if _broom_active <= 0.0:
		_broom_hitbox.monitoring = false


# --- linterna
func _toggle_flashlight() -> void:
	flash_on = not flash_on
	_flashlight.visible = flash_on
	_emit_tool_used(ToolId.FLASHLIGHT, flash_on)


func _update_flashlight(delta: float) -> void:
	if current_tool != ToolId.FLASHLIGHT or not flash_on:
		return
	_flash_timer -= delta
	if _flash_timer > 0.0:
		return
	_flash_timer = flashlight_tick
	var origin: Vector3 = camera.global_position
	var forward: Vector3 = -camera.global_basis.z
	var half_angle: float = deg_to_rad(_flashlight.spot_angle)
	for rat: Node3D in get_tree().get_nodes_in_group("rats"):
		var target: Vector3 = rat.global_position + Vector3.UP * 0.2
		var to_rat: Vector3 = target - origin
		var dist: float = to_rat.length()
		if dist < 0.01 or dist > _flashlight.spot_range:
			continue
		if forward.angle_to(to_rat) > half_angle:
			continue
		if _blocked(origin, target):
			continue
		rat.call("apply_slow", "flashlight", flashlight_slow_factor, flashlight_tick * 3.0)


# --- trampas de pegamento
func _aim_point() -> Dictionary:
	var from: Vector3 = camera.global_position
	_query.from = from
	_query.to = from - camera.global_basis.z * trap_reach
	return get_world_3d().direct_space_state.intersect_ray(_query)


func _place_trap() -> void:
	if _my_trap_count() >= max_traps:
		_flash_hint("Ya hay %d trampas colocadas (máximo)" % max_traps)
		return
	var hit: Dictionary = _aim_point()
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		_flash_hint("Apunta al suelo para colocar la trampa")
		return
	var pos: Vector3 = hit["position"] + Vector3.UP * 0.01
	var net: Node = get_node_or_null("/root/NetworkManager")
	if net != null and bool(net.call("is_online_game")):
		# En red la trampa la crea siempre el servidor (con su MultiplayerSpawner) para que aparezca en todos los peers.
		# Si este Dueño es un cliente, el servidor valida la petición (distancia y límite de trampas).
		net.call("request_trap", pos, global_rotation.y)
	else:
		var trap := TRAP_SCENE.instantiate() as Node3D
		trap.set("placed_by", peer_id)
		get_parent().add_child(trap)
		trap.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), pos)
	_refresh_hud()
	_emit_tool_used(ToolId.TRAP, true)


## Trampas vivas colocadas por este Dueño (se cuentan en la escena: las crea el servidor y pueden llegar con retraso).
func _my_trap_count() -> int:
	var count: int = 0
	for trap in get_tree().get_nodes_in_group("glue_trap"):
		if int(trap.get("placed_by")) == peer_id and not trap.is_queued_for_deletion():
			count += 1
	return count


func _update_trap_ghost() -> void:
	if current_tool != ToolId.TRAP:
		return
	var hit: Dictionary = _aim_point()
	if hit.is_empty():
		_trap_ghost.visible = false
		return
	var normal: Vector3 = hit["normal"]
	var ok: bool = normal.y >= 0.7 and _my_trap_count() < max_traps
	var pos: Vector3 = hit["position"]
	_trap_ghost.visible = true
	_trap_ghost.global_transform = Transform3D(Basis(Vector3.UP, global_rotation.y), pos + Vector3.UP * 0.02)
	_ghost_material.albedo_color = GHOST_OK if ok else GHOST_BAD


# --- aspiradora
## Boquilla (baja, delante del Dueño) y dirección de succión. Las usan la lógica local y el cono visible de las copias.
func _vacuum_frame() -> Dictionary:
	var fwd: Vector3 = -camera.global_basis.z
	var flat: Vector3 = Vector3(fwd.x, 0.0, fwd.z).normalized()
	# Inclinación limitada: la boquilla trabaja a ras de suelo, no apunta al techo.
	var pitch: float = clampf(asin(clampf(fwd.y, -1.0, 1.0)), -0.35, 0.35)
	return {
		"nozzle": global_position + flat * 0.8 + Vector3.UP * 0.3,
		"dir": flat * cos(pitch) + Vector3.UP * sin(pitch),
	}


func _update_vacuum_fx() -> void:
	_vacuum_fx.visible = vacuum_active
	if not vacuum_active:
		return
	var frame: Dictionary = _vacuum_frame()
	var nozzle: Vector3 = frame["nozzle"]
	var dir: Vector3 = frame["dir"]
	_vacuum_fx.look_at_from_position(nozzle, nozzle + dir, Vector3.UP)


func _update_vacuum() -> void:
	_update_vacuum_fx()
	if not vacuum_active:
		return
	var frame: Dictionary = _vacuum_frame()
	var nozzle: Vector3 = frame["nozzle"]
	var dir: Vector3 = frame["dir"]
	var half_angle: float = deg_to_rad(vacuum_half_angle_deg)
	for rat: Node3D in get_tree().get_nodes_in_group("rats"):
		var target: Vector3 = rat.global_position + Vector3.UP * 0.2
		var to_rat: Vector3 = target - nozzle
		var dist: float = to_rat.length()
		if dist > vacuum_range:
			continue
		if dist < vacuum_capture_radius:
			report_capture(rat)
			rat_captured.emit(rat)
			continue
		if dir.angle_to(to_rat) > half_angle:
			continue
		if _blocked(nozzle, target):
			continue
		var strength: float = lerpf(vacuum_pull_near, vacuum_pull_far, dist / vacuum_range)
		var toward: Vector3 = Vector3(-to_rat.x, 0.0, -to_rat.z).normalized()
		rat.call("add_external_pull", toward * strength)


# --------------------------------------------------------------------------- utilidades
func _blocked(from: Vector3, to: Vector3) -> bool:
	_query.from = from
	_query.to = to
	return not get_world_3d().direct_space_state.intersect_ray(_query).is_empty()


func _flash_hint(text: String) -> void:
	_hint.text = text
	_hint_override = true
	_hint_until = now() + 1.6


func _refresh_hud() -> void:
	if _tool_labels.is_empty():
		return
	var trap_count: int = _my_trap_count()
	for i in TOOL_COUNT:
		var text: String = "[%d] %s" % [i + 1, TOOL_NAMES[i]]
		if i == ToolId.TRAP:
			text += "  %d/%d" % [trap_count, max_traps]
		_tool_labels[i].text = text
		_tool_labels[i].add_theme_color_override("font_color", COLOR_ACTIVE if i == current_tool else COLOR_INACTIVE)


# --------------------------------------------------------------------------- sonido
func _setup_audio() -> void:
	var own: float = own_sound_reduction_db if is_local else 0.0
	_click_sound = _make_sfx_player(_get_click_stream(true), click_volume_db, Vector3(0.0, 1.2, 0.0), 3.0, 18.0, 2)
	_trap_sound = _make_sfx_player(_get_trap_stream(), trap_volume_db, Vector3(0.0, 0.3, -0.8), 4.0, 20.0, 2)
	_vacuum_sound = _make_sfx_player(_get_vacuum_stream(), vacuum_volume_db - own, Vector3(0.0, 0.4, -0.8), 6.0, 30.0, 1)
	tool_used.connect(_on_tool_used_sound)


func _make_sfx_player(stream: AudioStream, volume_db: float, pos: Vector3, unit_size: float, max_dist: float, polyphony: int) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume_db
	player.unit_size = unit_size
	player.max_distance = max_dist
	player.max_polyphony = polyphony
	player.position = pos
	add_child(player)
	return player


## Cada fotograma de física, en el Dueño local y en las copias remotas: motor de la aspiradora mientras succiona.
func _update_audio() -> void:
	if _vacuum_sound == null:
		return
	if vacuum_active:
		if not _vacuum_sound.playing:
			_vacuum_sound.play()
	elif _vacuum_sound.playing:
		_vacuum_sound.stop()


## Clic de la linterna (distinto al encender y al apagar) y chapoteo de la trampa. Llega también a las copias remotas.
func _on_tool_used_sound(id: int, active: bool) -> void:
	if _click_sound == null:
		return
	match id:
		ToolId.FLASHLIGHT:
			_click_sound.stream = _get_click_stream(active)
			_click_sound.play()
		ToolId.TRAP:
			_trap_sound.pitch_scale = randf_range(0.92, 1.08)
			_trap_sound.play()


static func _get_click_stream(on: bool) -> AudioStreamWAV:
	if _click_on_stream == null:
		_click_on_stream = _build_click(1900.0)
		_click_off_stream = _build_click(1250.0)
	return _click_on_stream if on else _click_off_stream


static func _get_trap_stream() -> AudioStreamWAV:
	if _trap_stream == null:
		_trap_stream = _build_trap()
	return _trap_stream


static func _get_vacuum_stream() -> AudioStreamWAV:
	if _vacuum_stream == null:
		_vacuum_stream = _build_vacuum()
	return _vacuum_stream


## Convierte muestras (-1..1) en un AudioStreamWAV mono de 16 bits; `looped` lo deja en bucle continuo.
static func _to_wav(samples: PackedFloat32Array, looped: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SFX_RATE
	wav.stereo = false
	wav.data = data
	if looped:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


## Clic de interruptor: dos pulsos muy cortos. Más agudo al encender (freq alta) y más grave al apagar.
static func _build_click(freq: float) -> AudioStreamWAV:
	var n: int = int(SFX_RATE * 0.1)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in n:
		var t: float = float(i) / float(SFX_RATE)
		var value: float = (sin(TAU * freq * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.35) * exp(-t * 80.0)
		if t > 0.04:
			var t2: float = t - 0.04
			value += (sin(TAU * freq * 0.7 * t2) * 0.5 + rng.randf_range(-1.0, 1.0) * 0.3) * exp(-t2 * 90.0)
		samples[i] = value * 0.8
	return _to_wav(samples)


## Trampa de pegamento: golpe grave al posarse y un chapoteo "gloc" pegajoso con burbujas que bajan de tono.
static func _build_trap() -> AudioStreamWAV:
	var n: int = int(SFX_RATE * 0.4)
	var samples := PackedFloat32Array()
	samples.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 37
	var low: float = 0.0
	var bubble_phase: float = 0.0
	var thump_phase: float = 0.0
	for i in n:
		var t: float = float(i) / float(SFX_RATE)
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.22
		thump_phase += TAU * 90.0 / float(SFX_RATE)
		var thump: float = sin(thump_phase) * exp(-t * 30.0) * 0.6
		var bubble_freq: float = 420.0 - 260.0 * (t / 0.4) + sin(t * 55.0) * 60.0
		bubble_phase += TAU * bubble_freq / float(SFX_RATE)
		var bubble: float = sin(bubble_phase) * exp(-t * 14.0) * 0.45
		var squelch: float = low * exp(-t * 9.0) * 0.9
		samples[i] = thump + bubble + squelch
	return _to_wav(samples)


## Motor de la aspiradora en bucle de 1 s: zumbido de motor (armónicos de 140 Hz) y soplido de aire. El zumbido da
## ciclos completos en el bucle y el ruido se funde al empalmar, así que no se oyen cortes.
static func _build_vacuum() -> AudioStreamWAV:
	var n: int = SFX_RATE
	var fade: int = 1500
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	var raw := PackedFloat32Array()
	raw.resize(n + fade)
	var low: float = 0.0
	for i in n + fade:
		low += (rng.randf_range(-1.0, 1.0) - low) * 0.35
		raw[i] = low
	var samples := PackedFloat32Array()
	samples.resize(n)
	for i in n:
		var noise: float = raw[i]
		if i < fade:
			var w: float = float(i) / float(fade)
			noise = raw[i] * w + raw[n + i] * (1.0 - w)
		var t: float = float(i) / float(SFX_RATE)
		var hum: float = sin(TAU * 140.0 * t) * 0.18 + sin(TAU * 280.0 * t) * 0.12 + sin(TAU * 420.0 * t) * 0.05
		var whine: float = sin(TAU * 1400.0 * t) * 0.03
		samples[i] = noise * 0.9 + hum + whine
	return _to_wav(samples, true)

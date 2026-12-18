extends CanvasLayer
## Interfaz de la partida (escena ui.tscn). Muestra:
##  - marcador: Dueño · ratas vivas · gatos (GameState, que envía el servidor);
##  - cuenta atrás, quesos recolectados "0 / 100", barra de progreso y estado de la puerta de salida (GameManager);
##  - avisos (capturas, quién es el Dueño, puerta abierta, últimos 30 s), el rol al empezar y el botón de salir;
##  - la pantalla final con el resultado y el botón de reinicio (solo el anfitrión puede reiniciar);
##  - F3: panel de diagnóstico con el estado de red y de las reglas (útil para ver por qué algo no avanza).
## Solo lee estado: las reglas viven en game_manager.gd. Todas las lecturas son a prueba de nulos: si un nodo aún no
## tiene un valor, se usa 0 en vez de romper el HUD.

const WINNER_RATS: int = 1
const COLOR_RATS: Color = Color(0.55, 1.0, 0.45)
const COLOR_HUNTERS: Color = Color(0.55, 0.8, 1.0)
const COLOR_WIN: Color = Color(1.0, 0.84, 0.15)
const COLOR_LOSE: Color = Color(1.0, 0.4, 0.35)

var _state: Node
var _manager: Node
var _net: Node
var _role_shown: bool = false
var _warned_60: bool = false
var _warned_30: bool = false
var _center_tween: Tween

# Los nodos se buscan por nombre (find_child) en vez de con %Nombre, que fallaba al cargar el HUD dentro de game.tscn.
@onready var _owner_label: Label = find_child("OwnerLabel", true, false) as Label
@onready var _rats_label: Label = find_child("RatsLabel", true, false) as Label
@onready var _cats_label: Label = find_child("CatsLabel", true, false) as Label
@onready var _timer_label: Label = find_child("TimerLabel", true, false) as Label
@onready var _cheese_label: Label = find_child("CheeseLabel", true, false) as Label
@onready var _cheese_bar: ProgressBar = find_child("CheeseBar", true, false) as ProgressBar
@onready var _door_label: Label = find_child("DoorLabel", true, false) as Label
@onready var _feed: VBoxContainer = find_child("Feed", true, false) as VBoxContainer
@onready var _role_label: Label = find_child("RoleLabel", true, false) as Label
@onready var _center_label: Label = find_child("CenterLabel", true, false) as Label
@onready var _exit_button: Button = find_child("ExitButton", true, false) as Button
@onready var _end_screen: Control = find_child("EndScreen", true, false) as Control
@onready var _end_title: Label = find_child("EndTitle", true, false) as Label
@onready var _end_reason: Label = find_child("EndReason", true, false) as Label
@onready var _end_result: Label = find_child("EndResult", true, false) as Label
@onready var _end_stats: Label = find_child("EndStats", true, false) as Label
@onready var _restart_button: Button = find_child("RestartButton", true, false) as Button
@onready var _menu_button: Button = find_child("MenuButton", true, false) as Button
@onready var _wait_label: Label = find_child("WaitLabel", true, false) as Label
@onready var _debug_label: Label = find_child("DebugLabel", true, false) as Label


func _ready() -> void:
	_state = get_node("../GameState")
	_manager = get_node("../GameManager")
	_net = get_node("/root/NetworkManager")
	_net.connect("player_captured_event", _on_player_captured)
	_net.connect("notice", _add_feed)
	_manager.connect("door_opened", _on_door_opened)
	_manager.connect("match_ended", _on_match_ended)
	_exit_button.pressed.connect(_on_exit_pressed)
	_menu_button.pressed.connect(_on_exit_pressed)
	_restart_button.pressed.connect(_on_restart_pressed)
	_debug_label.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		_debug_label.visible = not _debug_label.visible


func _process(_delta: float) -> void:
	_update_scoreboard()
	_update_match_panel()
	_exit_button.visible = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _end_screen.visible
	if not _role_shown:
		_try_show_role()
	if _debug_label.visible:
		_update_debug()


# --------------------------------------------------------------------------- lectura segura de estado
func _int(node: Node, prop: String) -> int:
	var value: Variant = node.get(prop)
	if value is int or value is float or value is bool:
		return int(value)
	return 0


func _float(node: Node, prop: String) -> float:
	var value: Variant = node.get(prop)
	if value is int or value is float:
		return float(value)
	return 0.0


func _text(node: Node, prop: String, fallback: String) -> String:
	var value: Variant = node.get(prop)
	if value is String and not (value as String).is_empty():
		return value
	return fallback


# --------------------------------------------------------------------------- marcador y reglas
func _update_scoreboard() -> void:
	var alive: int = _int(_state, "rats_alive")
	var start: int = _int(_state, "rats_start")
	_owner_label.text = "DUEÑO: %s" % _text(_state, "owner_name", "-")
	_rats_label.text = "RATAS VIVAS: %d/%d" % [alive, maxi(start, alive)]
	_cats_label.text = "GATOS: %d" % _int(_state, "cats_active")


func _update_match_panel() -> void:
	var phase: int = _int(_manager, "phase")
	var collected: int = _int(_manager, "cheese_collected")
	var required: int = _int(_manager, "cheese_required")
	var door_open: bool = _int(_manager, "door_open") != 0
	if phase == 0:
		_timer_label.text = "-:--"
		_cheese_label.text = "QUESOS 0 / 0"
		_door_label.text = "Preparando la partida..."
		return
	var seconds_left: int = ceili(_float(_manager, "time_left"))
	_timer_label.text = "%d:%02d" % [seconds_left / 60, seconds_left % 60]
	var timer_color: Color = Color(1, 1, 1)
	if seconds_left <= 30 and phase == 1:
		# Parpadea en rojo durante los últimos 30 segundos.
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)
		timer_color = Color(1.0, 0.25 + 0.35 * pulse, 0.2)
	elif seconds_left <= 60:
		timer_color = Color(1.0, 0.85, 0.3)
	_timer_label.add_theme_color_override("font_color", timer_color)
	_cheese_label.text = "QUESOS %d / %d" % [mini(collected, required), required]
	_cheese_bar.max_value = maxf(float(required), 1.0)
	_cheese_bar.value = float(collected)
	if _int(_manager, "rats_at_start") == 0:
		_door_label.text = "Sin ratas: modo de prueba (no termina)"
		_door_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
	elif door_open:
		_door_label.text = "¡PUERTA ABIERTA! Escapad por la salida sur"
		_door_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	else:
		_door_label.text = "PUERTA DE SALIDA CERRADA · faltan %d quesos" % maxi(required - collected, 0)
		_door_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	if phase == 1:
		var match_time: int = int(_float(_manager, "match_time"))
		if seconds_left <= 60 and not _warned_60 and match_time > 70:
			_warned_60 = true
			_add_feed("¡Queda 1 minuto!")
		if seconds_left <= 30 and not _warned_30 and match_time > 35:
			_warned_30 = true
			_flash_center("¡QUEDAN 30 SEGUNDOS!", COLOR_LOSE, 2.0)


func _update_debug() -> void:
	var game: Node = _net.get("game")
	var players_in_scene: int = get_tree().get_nodes_in_group("players").size()
	var peers: int = multiplayer.get_peers().size()
	_debug_label.text = "[F3] id=%d · %s · peers=%d · jugadores en escena=%d · juego registrado=%s\nfase=%d · tiempo=%.1f · quesos=%d/%d · puerta=%s · ratas al empezar=%d" % [
		multiplayer.get_unique_id(),
		"SERVIDOR" if multiplayer.is_server() else "cliente",
		peers,
		players_in_scene,
		"sí" if game != null else "no",
		_int(_manager, "phase"),
		_float(_manager, "time_left"),
		_int(_manager, "cheese_collected"),
		_int(_manager, "cheese_required"),
		"abierta" if _int(_manager, "door_open") != 0 else "cerrada",
		_int(_manager, "rats_at_start")]


# --------------------------------------------------------------------------- eventos
func _try_show_role() -> void:
	if _int(_manager, "phase") != 1:
		return
	var game: Node = _net.get("game")
	if game == null:
		return
	var me: Node3D = game.call("get_player", multiplayer.get_unique_id(), "players")
	if me == null:
		return
	_role_shown = true
	var required: int = _int(_manager, "cheese_required")
	if me.is_in_group("owner"):
		_role_label.text = "Eres el DUEÑO: atrapa a las ratas antes de que roben %d quesos y escapen" % required
	else:
		_role_label.text = "Eres una RATA: roba %d quesos entre todas (E) y escapa por la puerta sur" % required
	_role_label.visible = true
	_role_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_interval(5.0)
	tween.tween_property(_role_label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(_role_label.hide)


func _on_door_opened() -> void:
	_add_feed("¡Las ratas han reunido los quesos: la puerta de salida está abierta!")
	_flash_center("¡PUERTA ABIERTA!", COLOR_RATS, 2.5)


func _on_player_captured(rat_peer: int, _hunter_peer: int, rat_name: String, hunter_name: String) -> void:
	_add_feed("%s ha sido capturado por %s  ¡y ahora es un gato!" % [rat_name, hunter_name])
	if rat_peer == multiplayer.get_unique_id():
		_flash_center("¡TE HAN CAPTURADO!\nAhora eres un gato: ayuda al Dueño", COLOR_LOSE, 2.5)


func _add_feed(text: String) -> void:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	label.add_theme_constant_override("outline_size", 5)
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 5:
		var oldest: Node = _feed.get_child(0)
		_feed.remove_child(oldest)
		oldest.queue_free()
	var tween := label.create_tween()
	tween.tween_interval(6.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _flash_center(text: String, color: Color, hold: float) -> void:
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	_center_label.text = text
	_center_label.add_theme_color_override("font_color", color)
	_center_label.visible = true
	_center_label.modulate.a = 1.0
	_center_tween = create_tween()
	_center_tween.tween_interval(hold)
	_center_tween.tween_property(_center_label, "modulate:a", 0.0, 1.0)
	_center_tween.tween_callback(_center_label.hide)


# --------------------------------------------------------------------------- pantalla final
func _on_match_ended(winner: int, reason: String, detail: String) -> void:
	if _center_tween != null and _center_tween.is_valid():
		_center_tween.kill()
	_center_label.visible = false
	var rats_won: bool = winner == WINNER_RATS
	if rats_won:
		_end_title.text = "¡La Plaga ha escapado!"
		_end_title.add_theme_color_override("font_color", COLOR_RATS)
	else:
		_end_title.text = "¡Casa limpia: Los humanos y sus gatos ganan!"
		_end_title.add_theme_color_override("font_color", COLOR_HUNTERS)
	match reason:
		"escape":
			_end_reason.text = "%s cruzó la salida con el botín completo." % detail
		"no_rats":
			_end_reason.text = "No queda ninguna rata con vida."
		"time":
			_end_reason.text = "Se acabó el tiempo antes de que escapara ninguna rata."
		_:
			_end_reason.text = ""
	# Resultado para quien mira la pantalla: las ratas vivas son el bando de la Plaga; Dueño y gatos, el de la casa.
	var game: Node = _net.get("game")
	var me: Node3D = null
	if game != null:
		me = game.call("get_player", multiplayer.get_unique_id(), "players")
	if me == null:
		_end_result.text = ""
	else:
		var on_rat_team: bool = me.is_in_group("rats")
		var won: bool = on_rat_team == rats_won
		_end_result.text = "¡HAS GANADO!" if won else "Has perdido"
		_end_result.add_theme_color_override("font_color", COLOR_WIN if won else COLOR_LOSE)
	var seconds_left: int = ceili(_float(_manager, "time_left"))
	_end_stats.text = "Quesos: %d / %d  ·  Ratas capturadas: %d de %d  ·  Tiempo restante: %d:%02d" % [
		mini(_int(_manager, "cheese_collected"), _int(_manager, "cheese_required")),
		_int(_manager, "cheese_required"),
		_int(_state, "cats_active"),
		_int(_state, "rats_start"),
		seconds_left / 60,
		seconds_left % 60]
	var is_host: bool = multiplayer.is_server()
	_restart_button.visible = is_host
	_wait_label.visible = not is_host
	_end_screen.visible = true
	_exit_button.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_restart_pressed() -> void:
	# Solo el anfitrión: recarga la partida en todos los peers con la misma sala (y se sortea de nuevo el Dueño).
	_restart_button.disabled = true
	_net.call("restart_game")


func _on_exit_pressed() -> void:
	_net.call("leave_to_lobby", "")

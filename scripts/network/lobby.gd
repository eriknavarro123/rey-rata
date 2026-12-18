extends Control
## Menú principal y sala de espera.
##  - "Crear sala": quien la crea es el anfitrión y juega de Dueño. Se muestran su IP local y un código de sala corto.
##  - "Unirse": se escribe la IP (opcionalmente IP:puerto) o el código de sala; quien entra juega de Rata.
##  - En la sala se ve la lista de jugadores (hasta 8) y el anfitrión pulsa "Empezar partida".
## Toda la interfaz se construye por código; la lógica de red está en el autoload NetworkManager.

## Solo para leer sus constantes (puerto, máximo de jugadores...): la instancia viva es el autoload.
const NetworkScript = preload("res://scripts/network/network_manager.gd")

var _net: Node
var _name_edit: LineEdit
var _address_edit: LineEdit
var _menu_box: VBoxContainer
var _room_box: VBoxContainer
var _room_info: Label
var _players_label: Label
var _status: Label
var _host_button: Button
var _join_button: Button
var _start_button: Button
var _waiting_label: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_net = get_node("/root/NetworkManager")
	_build_ui()
	_net.connect("roster_changed", _refresh_room)
	_net.connect("status_changed", _set_status)
	_net.connect("joined_room", _show_room)
	_net.connect("join_failed", _on_join_failed)
	var pending: String = str(_net.get("last_message"))
	if not pending.is_empty():
		_set_status(pending)
		_net.set("last_message", "")
	if _net.call("is_online"):
		# Volvemos con la sesión aún abierta (no debería pasar): se muestra la sala.
		_show_room()


# --------------------------------------------------------------------------- interfaz
func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.09, 0.08, 0.11)
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(600.0, 0.0)
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	var title := Label.new()
	title.text = "REY RATA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.15))
	root.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Un Dueño (sorteado al empezar) contra las ratas · hasta 8 jugadores"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(subtitle)
	root.add_child(HSeparator.new())

	# ---- menú
	_menu_box = VBoxContainer.new()
	_menu_box.add_theme_constant_override("separation", 10)
	root.add_child(_menu_box)

	var name_row := HBoxContainer.new()
	_menu_box.add_child(name_row)
	var name_label := Label.new()
	name_label.text = "Tu nombre:"
	name_label.custom_minimum_size = Vector2(110.0, 0.0)
	name_row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.text = "Jugador%d" % randi_range(100, 999)
	_name_edit.max_length = 16
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(_name_edit)

	_host_button = Button.new()
	_host_button.text = "Crear sala (serás el anfitrión)"
	_host_button.custom_minimum_size = Vector2(0.0, 44.0)
	_host_button.pressed.connect(_on_host_pressed)
	_menu_box.add_child(_host_button)
	_menu_box.add_child(HSeparator.new())

	var join_title := Label.new()
	join_title.text = "Unirse a una sala"
	_menu_box.add_child(join_title)
	var join_row := HBoxContainer.new()
	join_row.add_theme_constant_override("separation", 8)
	_menu_box.add_child(join_row)
	_address_edit = LineEdit.new()
	_address_edit.placeholder_text = "IP o código de sala (ej. 192.168.1.20 o 1X5K2A)"
	_address_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address_edit.text_submitted.connect(func(_text: String) -> void: _on_join_pressed())
	join_row.add_child(_address_edit)
	_join_button = Button.new()
	_join_button.text = "Unirse"
	_join_button.custom_minimum_size = Vector2(110.0, 0.0)
	_join_button.pressed.connect(_on_join_pressed)
	join_row.add_child(_join_button)
	_menu_box.add_child(HSeparator.new())

	var preview_button := Button.new()
	preview_button.text = "Preview del mapa (cámara libre, sin red)"
	preview_button.pressed.connect(_on_preview_pressed)
	_menu_box.add_child(preview_button)
	var quit_button := Button.new()
	quit_button.text = "Salir del juego"
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	_menu_box.add_child(quit_button)

	# ---- sala
	_room_box = VBoxContainer.new()
	_room_box.add_theme_constant_override("separation", 10)
	_room_box.visible = false
	root.add_child(_room_box)

	_room_info = Label.new()
	_room_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_box.add_child(_room_info)
	_room_box.add_child(HSeparator.new())
	_players_label = Label.new()
	_players_label.add_theme_font_size_override("font_size", 20)
	_room_box.add_child(_players_label)
	_room_box.add_child(HSeparator.new())

	_waiting_label = Label.new()
	_waiting_label.text = "Esperando a que el anfitrión empiece la partida..."
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_box.add_child(_waiting_label)
	_start_button = Button.new()
	_start_button.text = "Empezar partida"
	_start_button.custom_minimum_size = Vector2(0.0, 48.0)
	_start_button.pressed.connect(_on_start_pressed)
	_room_box.add_child(_start_button)
	var leave_button := Button.new()
	leave_button.text = "Salir de la sala"
	leave_button.pressed.connect(_on_leave_pressed)
	_room_box.add_child(leave_button)

	_status = Label.new()
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", Color(1.0, 0.85, 0.5))
	root.add_child(_status)


# --------------------------------------------------------------------------- acciones
func _local_name() -> String:
	var clean: String = _name_edit.text.strip_edges()
	return clean if not clean.is_empty() else "Jugador"


func _on_host_pressed() -> void:
	_net.set("local_name", _local_name())
	var err: int = _net.call("host_game")
	if err != OK:
		_set_status("No se pudo crear la sala (¿el puerto %d ya está en uso?)." % NetworkScript.DEFAULT_PORT)
		return
	_show_room()


func _on_join_pressed() -> void:
	_net.set("local_name", _local_name())
	var err: int = _net.call("join_game", _address_edit.text)
	if err == ERR_INVALID_PARAMETER:
		_set_status("Escribe una IP válida o el código de la sala.")
		return
	if err != OK:
		_set_status("No se pudo iniciar la conexión (error %d)." % err)
		return
	_host_button.disabled = true
	_join_button.disabled = true


func _on_join_failed(text: String) -> void:
	_host_button.disabled = false
	_join_button.disabled = false
	_set_status(text)


func _on_start_pressed() -> void:
	_net.call("start_game")


func _on_leave_pressed() -> void:
	_net.call("close_session")
	_room_box.visible = false
	_menu_box.visible = true
	_host_button.disabled = false
	_join_button.disabled = false
	_set_status("")


func _on_preview_pressed() -> void:
	_net.call("close_session")
	get_tree().change_scene_to_file(NetworkScript.PREVIEW_SCENE)


# --------------------------------------------------------------------------- sala
func _show_room() -> void:
	_menu_box.visible = false
	_room_box.visible = true
	_refresh_room()


func _refresh_room() -> void:
	if not _room_box.visible:
		return
	var is_host: bool = multiplayer.is_server()
	_start_button.visible = is_host
	_waiting_label.visible = not is_host
	if is_host:
		var ip: String = str(_net.call("get_local_ip"))
		var code: String = NetworkScript.ip_to_code(ip)
		_room_info.text = "Sala creada. Pasa a tus amigos:\n  IP: %s  ·  Código de sala: %s  ·  Puerto UDP %d\nPor Internet hace falta abrir ese puerto en el router.\nAl empezar se sortea quién es el Dueño (puede ser cualquiera); el resto serán ratas." % [
			ip, code, NetworkScript.DEFAULT_PORT]
	else:
		_room_info.text = "Conectado a la sala. Al empezar se sortea quién es el Dueño (puede ser cualquiera); el resto serán ratas."
	var roster: Dictionary = _net.get("players")
	var max_players: int = NetworkScript.MAX_PLAYERS
	var lines: PackedStringArray = []
	lines.append("Jugadores (%d/%d):" % [roster.size(), max_players])
	var ids: Array = roster.keys()
	ids.sort()
	for id in ids:
		var info: Dictionary = roster[id]
		var role: String = "anfitrión" if int(id) == 1 else "jugador"
		var marker: String = "★" if int(id) == 1 else "•"
		var you: String = "  (tú)" if int(id) == multiplayer.get_unique_id() else ""
		lines.append("  %s %s — %s%s" % [marker, str(info.get("name", "?")), role, you])
	_players_label.text = "\n".join(lines)


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text

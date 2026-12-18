extends RefCounted
## Acciones de entrada de los personajes. Se registran por código (idempotente) para no tocar project.godot.
## Teclado (por posición física): WASD/flechas mover · Espacio saltar · Shift correr · E interactuar ·
## Q habilidad (mantener) · 1-4 herramientas del Dueño.
## Ratón: clic izquierdo = primaria · clic derecho = secundaria · rueda = cambiar herramienta.

const KEY_ACTIONS: Dictionary = {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE],
	"sprint": [KEY_SHIFT],
	"interact": [KEY_E],
	"ability": [KEY_Q],
	"tool_1": [KEY_1],
	"tool_2": [KEY_2],
	"tool_3": [KEY_3],
	"tool_4": [KEY_4],
}

const MOUSE_ACTIONS: Dictionary = {
	"primary": [MOUSE_BUTTON_LEFT],
	"secondary": [MOUSE_BUTTON_RIGHT],
	"tool_next": [MOUSE_BUTTON_WHEEL_DOWN],
	"tool_prev": [MOUSE_BUTTON_WHEEL_UP],
}


static func ensure_actions() -> void:
	for action in KEY_ACTIONS.keys():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in KEY_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
	for action in MOUSE_ACTIONS.keys():
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for button in MOUSE_ACTIONS[action]:
			var ev := InputEventMouseButton.new()
			ev.button_index = button as MouseButton
			InputMap.action_add_event(action, ev)

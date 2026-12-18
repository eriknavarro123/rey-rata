extends Node
## Marcador de la partida (lo lee el HUD): Dueño, ratas vivas, ratas al empezar y gatos activos.
## Lo calcula el servidor (game_world.gd) y lo envía a todos los peers con un RPC fiable cada vez que cambia, y además
## cada 2 segundos por si algún cliente cargó la escena tarde. No usa MultiplayerSynchronizer a propósito: ese nodo
## sobre una escena estática es frágil tras un cambio de escena y, si falla, el HUD se quedaba con los valores por defecto.

## Nombre del jugador que hace de Dueño.
var owner_name: String = "-"
## Ratas que siguen vivas.
var rats_alive: int = 0
## Ratas que había al empezar (ratas vivas + las que se han convertido en gato).
var rats_start: int = 0
## Gatos activos (ratas capturadas que ahora cazan).
var cats_active: int = 0

var _resend_timer: float = 0.0


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	_resend_timer -= delta
	if _resend_timer <= 0.0:
		_resend_timer = 2.0
		_send()


## Solo servidor: actualiza el marcador y lo envía a todos si ha cambiado.
func publish(new_owner_name: String, alive: int, start: int, cats: int) -> void:
	if not multiplayer.is_server():
		return
	var changed: bool = new_owner_name != owner_name or alive != rats_alive or start != rats_start or cats != cats_active
	owner_name = new_owner_name
	rats_alive = alive
	rats_start = start
	cats_active = cats
	if changed:
		_send()


func _send() -> void:
	if multiplayer.get_peers().is_empty():
		return
	rpc("_rpc_sync", owner_name, rats_alive, rats_start, cats_active)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync(new_owner_name: String, alive: int, start: int, cats: int) -> void:
	owner_name = new_owner_name
	rats_alive = alive
	rats_start = start
	cats_active = cats

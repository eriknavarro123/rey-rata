extends RefCounted
## Envolvente del edificio y del recinto (mapa de 64 x 60).
##   Edificio (z -30..0) en anillo: ala oeste de cocina | cocina y almacén centrales | ala este de bodega,
##   unidos al norte por el pasillo de servicio. Jardín exterior al sur (z 0..30) con todo el ancho.
## Aberturas importantes (coordenadas a lo largo del muro):
##   x=2 (cocina|almacén): puerta D1 z -9.5..-6.5 · conducto R1 z -14.4..-13.4 (0.6) · conducto superior z -17.7..-16.7 (y 3.4..4.0)
##   x=-20.2 (cocina|ala oeste): puerta D_W z -2.2..-0.4 · ventanilla z -5.2..-4.2 (y 0.85..1.45) · conducto superior z -15..-14 (y 3.4..4)
##   x=20.2 (almacén|ala este): puerta D7 z -13..-10 (alto 2.3, pasa bajo la entreplanta)
##   z=0 (fachada): D4 (x -27..-24), D2 (-12..-9), D3 (9..13), D8 (24..27), ventanilla (-17.5..-15.5),
##                  conductos R2 (-5..-4), R3 (16.5..17.5) y R5 (30.8..31.8)

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")

const K_LO := ["tile_wall", Color(1.0, 1.0, 1.0), 1.0]
const K_HI := ["plain", Color(0.97, 0.94, 0.86), 1.0]
const S_LO := ["concrete", Color(0.95, 0.93, 0.9), 0.5]
const S_HI := ["plain", Color(0.88, 0.82, 0.72), 1.0]
const X_ST := ["stone", Color(0.96, 0.92, 0.84), 0.5]


static func _sk(za: String, zb: String, a_lo: Array, a_hi: Array, b_lo: Array, b_hi: Array) -> Dictionary:
	return {"za": za, "zb": zb, "a_lo": a_lo, "a_hi": a_hi, "b_lo": b_lo, "b_hi": b_hi, "band": 2.0}


static func build(k: MapKit) -> void:
	k.set_zone("kitchen", Color(0.68, 0.7, 0.74))
	k.set_zone("storage", Color(0.54, 0.51, 0.47))
	k.set_zone("garden", Color(0.94, 0.97, 0.94))

	# Suelo físico continuo bajo todo el mapa (evita huecos bajo umbrales).
	k.zone = "garden"
	k.cbox(Vector3(0, -0.5, 0), Vector3(67.0, 1.0, 63.0))

	# --- suelos visuales
	k.zone = "kitchen"
	P.floor_zone(k, -20.0, -20.0, 1.8, -0.2, "tile_floor", Color(0.96, 0.98, 1.0), 1.0, 1.0)
	P.floor_zone(k, -32.0, -30.0, -20.4, -0.2, "tile_floor", Color(1.0, 0.95, 0.86), 1.0, 1.0)
	P.floor_zone(k, -20.4, -30.0, 2.0, -20.4, "concrete", Color(0.95, 0.95, 0.98), 0.5, 1.0)
	P.ceiling_zone(k, -32.4, -30.4, 2.0, 0.2, 5.0)
	k.zone = "storage"
	P.floor_zone(k, 2.2, -20.0, 20.0, -0.2, "concrete", Color(1, 1, 1), 0.5, 1.0)
	P.floor_zone(k, 2.0, -30.0, 20.4, -20.4, "concrete", Color(0.95, 0.93, 0.9), 0.5, 1.0)
	P.floor_zone(k, 20.4, -30.0, 32.0, -0.2, "concrete", Color(0.92, 0.9, 0.9), 0.5, 1.0)
	P.ceiling_zone(k, 2.0, -30.4, 32.4, 0.2, 5.0)
	k.zone = "garden"
	P.floor_zone(k, -32.0, 0.2, 32.0, 30.0, "grass", Color(1, 1, 1), 0.5, 2.0)

	var t: float = 0.4
	# --- perímetro exterior del edificio
	P.wall(k, Vector2(-32.4, -30.2), Vector2(2.0, -30.2), 5.0, t, [], _sk("kitchen", "kitchen", X_ST, X_ST, K_LO, K_HI))
	P.wall(k, Vector2(2.0, -30.2), Vector2(32.4, -30.2), 5.0, t, [], _sk("storage", "storage", X_ST, X_ST, S_LO, S_HI))
	P.wall(k, Vector2(-32.2, -30.4), Vector2(-32.2, 0.2), 5.0, t, [], _sk("kitchen", "kitchen", X_ST, X_ST, K_LO, K_HI))
	P.wall(k, Vector2(32.2, -30.4), Vector2(32.2, 0.2), 5.0, t, [], _sk("storage", "storage", S_LO, S_HI, X_ST, X_ST))
	# --- muros interiores del núcleo (cocina y almacén centrales)
	P.wall(k, Vector2(-20.4, -20.2), Vector2(2.0, -20.2), 5.0, t, [], _sk("kitchen", "kitchen", S_LO, S_HI, K_LO, K_HI))
	P.wall(k, Vector2(2.0, -20.2), Vector2(20.4, -20.2), 5.0, t, [], _sk("storage", "storage", S_LO, S_HI, S_LO, S_HI))
	P.wall(k, Vector2(-20.2, -20.4), Vector2(-20.2, 0.2), 5.0, t, [
		[-2.2, -0.4, 0.0, 2.8, ""],
		[-5.2, -4.2, 0.85, 1.45, ""],
		[-15.0, -14.0, 3.4, 4.0, ""],
	], _sk("kitchen", "kitchen", K_LO, K_HI, K_LO, K_HI))
	P.wall(k, Vector2(20.2, -20.4), Vector2(20.2, 0.2), 5.0, t, [
		[-13.0, -10.0, 0.0, 2.3, ""],
	], _sk("storage", "storage", S_LO, S_HI, S_LO, S_HI))
	# --- divisoria cocina | almacén
	P.wall(k, Vector2(2.0, -20.2), Vector2(2.0, 0.2), 5.0, t, [
		[-9.5, -6.5, 0.0, 2.8, ""],
		[-14.4, -13.4, 0.0, 0.6, ""],
		[-17.7, -16.7, 3.4, 4.0, ""],
	], _sk("kitchen", "storage", K_LO, K_HI, S_LO, S_HI))
	# --- fachada hacia el jardín
	P.wall(k, Vector2(-32.4, 0.0), Vector2(2.0, 0.0), 5.0, t, [
		[-31.0, -29.6, 1.3, 2.6, "glass"],
		[-27.0, -24.0, 0.0, 2.8, ""],
		[-22.5, -21.2, 1.3, 2.6, "glass"],
		[-17.5, -15.5, 0.85, 1.45, ""],
		[-12.0, -9.0, 0.0, 2.8, ""],
		[-8.0, -6.2, 1.3, 2.6, "glass"],
		[-5.0, -4.0, 0.0, 0.6, ""],
		[-2.6, -0.8, 1.3, 2.6, "glass"],
	], _sk("kitchen", "garden", K_LO, K_HI, X_ST, X_ST))
	P.wall(k, Vector2(2.0, 0.0), Vector2(32.4, 0.0), 5.0, t, [
		[4.5, 6.5, 1.3, 2.6, "glass"],
		[9.0, 13.0, 0.0, 3.0, ""],
		[16.5, 17.5, 0.0, 0.6, ""],
		[24.0, 27.0, 0.0, 2.8, ""],
		[29.0, 30.5, 1.3, 2.6, "glass"],
		[30.8, 31.8, 0.0, 0.6, ""],
	], _sk("storage", "garden", S_LO, S_HI, X_ST, X_ST))
	# --- cerramiento del jardín
	P.wall(k, Vector2(-32.2, 0.2), Vector2(-32.2, 30.4), 3.2, t, [], _sk("garden", "garden", X_ST, X_ST, X_ST, X_ST))
	P.wall(k, Vector2(32.2, 0.2), Vector2(32.2, 30.4), 3.2, t, [], _sk("garden", "garden", X_ST, X_ST, X_ST, X_ST))
	# Salida sur: el hueco queda libre; la puerta (hojas que se abren, luz y zona de extracción) es scenes/props/exit_door.tscn
	# y la gestiona game_manager.gd. Antes era una reja maciza dentro de la malla fusionada, imposible de abrir en juego.
	P.wall(k, Vector2(-32.4, 30.2), Vector2(32.4, 30.2), 3.2, t, [[-1.5, 1.5, 0.0, 2.4, ""]], _sk("garden", "garden", X_ST, X_ST, X_ST, X_ST))

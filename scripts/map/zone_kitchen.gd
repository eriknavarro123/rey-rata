extends RefCounted
## Cocina central (x -20..1.8, z -20..-0.2). Rutas: suelo · encimeras/islas (0.85) · estantería de pared (0.85/1.7/2.55) ·
## techo de la cámara (3.4) conectado con el almacén y con el ala oeste por conductos superiores.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func _dress(k: MapKit, x1: float, z1: float, x2: float, z2: float, y: float, n: int) -> void:
	var kinds: Array = ["plate", "bread", "tomato", "lettuce", "ham", "cheese", "bottle", "pot", "plate"]
	for i in n:
		P.food(k, kinds[k.rng.randi() % kinds.size()], k.rng.randf_range(x1 + 0.2, x2 - 0.2), y, k.rng.randf_range(z1 + 0.2, z2 - 0.2))


static func _cooler(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float) -> void:
	k.box("steel", Vector3((x1 + x2) * 0.5, h * 0.5, (z1 + z2) * 0.5), Vector3(x2 - x1, h, z2 - z1), P.STEEL, true, 1.5, 1.0)
	var zc: float = (z1 + z2) * 0.5
	k.layer = "detail"
	k.decal("plain", Vector3(x2 + 0.006, 1.15, zc), Vector3.RIGHT, Vector2(1.2, 2.3), Color(0.82, 0.86, 0.92))
	k.decal("plain", Vector3(x2 + 0.01, 1.15, zc + 0.5), Vector3.RIGHT, Vector2(0.05, 0.8), P.GOLD)
	k.decal("plain", Vector3(x2 + 0.01, 2.05, zc), Vector3.RIGHT, Vector2(0.5, 0.2), Color(0.15, 0.2, 0.3))
	k.decal("plain", Vector3(x2 + 0.006, 2.7, zc), Vector3.RIGHT, Vector2(z2 - z1 - 0.2, 0.04), Color(0.45, 0.5, 0.55))
	k.layer = "main"


static func build(k: MapKit) -> void:
	k.zone = "kitchen"
	k.layer = "main"

	# --- iluminación horneada + lámparas colgantes
	for lx in [-15.0, -8.0, -1.0]:
		for lz in [-16.0, -9.0, -3.0]:
			k.add_light(Vector3(lx, 4.4, lz), Color(1.0, 0.97, 0.92), 0.5, 9.0)
			P.lamp_shade(k, lx, lz, 4.6)

	# --- línea de fuegos y encimeras junto al muro norte (nivel 0.85)
	P.fridge(k, -20.0, -20.0, -18.8, -19.1, 2.1, "+z")
	P.fridge(k, -18.8, -20.0, -17.6, -19.1, 2.1, "+z")
	P.counter(k, -17.6, -20.0, -14.6, -19.2, 0.85, "marble", P.W)
	P.sink(k, -14.6, -20.0, -12.2, -19.2)
	P.stove(k, -12.2, -20.0, -7.4, -19.0)
	P.hood(k, -12.2, -20.0, -7.4, -18.8)
	P.counter(k, -7.4, -20.0, -4.2, -19.2, 0.85, "marble", P.W)
	P.stove(k, -4.2, -20.0, -1.8, -19.2)
	P.counter(k, -1.8, -20.0, 1.8, -19.2, 0.85, "marble", P.W)
	for px in [-10.9, -9.6, -8.3]:
		P.food(k, "pot", px, 0.88, -19.55)
	_dress(k, -17.6, -20.0, -14.6, -19.2, 0.85, 5)
	_dress(k, -7.4, -20.0, -4.2, -19.2, 0.85, 5)
	_dress(k, -1.8, -20.0, 1.8, -19.2, 0.85, 6)
	# rampas del suelo a la línea de cocina
	P.ramp(k, Vector3(-5.8, 0.0, -16.9), Vector3(-5.8, 0.85, -19.2), 0.7)
	P.ramp(k, Vector3(-15.8, 0.0, -16.9), Vector3(-15.8, 0.85, -19.2), 0.7)
	# tuberías de gas/agua en la pared
	P.pipe(k, Vector3(-20.0, 2.15, -19.9), Vector3(1.8, 2.15, -19.9), 0.08, P.GOLD)
	P.pipe(k, Vector3(-12.2, 1.2, -19.9), Vector3(-4.2, 1.2, -19.9), 0.06)

	# --- cámara frigorífica (techo a 3.4 = ruta superior para ratas)
	_cooler(k, -20.0, -18.5, -16.4, -12.5, 3.4)

	# --- estantería de pared escalonada: baja desde el techo de la cámara hasta el suelo
	P.stair_run(k, Vector3(-19.3, 3.4, -12.5), Vector2(0, 1), 1.4, 0.0)
	P.food(k, "pot", -19.3, 0.85, -4.7)
	P.food(k, "bread", -19.3, 1.7, -7.5)
	P.food(k, "pot", -19.3, 2.55, -10.3)
	P.food(k, "bottle", -19.0, 2.55, -10.5)

	# --- isla central de mármol (conecta con la estantería a 0.85) y mesas auxiliares
	P.table(k, -18.6, -6.0, -9.0, -4.4, 0.85, "marble", P.W, P.STEEL_D)
	_dress(k, -18.6, -6.0, -9.0, -4.4, 0.85, 8)
	# repisa de la ventanilla de paso (solo ratas) con rampa desde el suelo; deja libre el pasillo del Dueño
	P.counter(k, -17.5, -0.8, -15.5, -0.2, 0.85, "steel", P.STEEL, "-z", false)
	P.ramp(k, Vector3(-16.5, 0.0, -3.0), Vector3(-16.5, 0.85, -0.8), 0.8)
	P.food(k, "plate", -16.5, 0.85, -0.5)
	P.food(k, "bread", -16.1, 0.85, -0.5)
	# barra de pase con lámparas de calor
	P.table(k, -6.0, -10.5, -1.0, -9.0, 0.85, "marble", P.W, P.STEEL_D)
	_dress(k, -6.0, -10.5, -1.0, -9.0, 0.85, 6)
	P.ramp(k, Vector3(-3.5, 0.0, -7.2), Vector3(-3.5, 0.85, -9.0), 0.7)
	k.layer = "detail"
	for hx in [-5.0, -3.5, -2.0]:
		k.cyl("plain", Vector3(hx, 1.55, -9.75), 0.02, 1.4, 4, P.GOLD)
		k.cyl("plain", Vector3(hx, 2.25, -9.75), 0.18, 0.12, 8, Color(1.0, 0.7, 0.45))
	# barra con ollas colgadas sobre la isla
	k.box("plain", Vector3(-14.0, 2.7, -5.2), Vector3(7.0, 0.05, 0.05), P.STEEL_D, false)
	k.layer = "main"
	for px in [-17.0, -15.8, -14.6, -13.4, -12.2, -11.0]:
		P.food(k, "pot", px, 2.3, -5.2)

	# --- encimera con fregadero junto al muro este y contenedores
	P.counter(k, 0.8, -6.0, 1.8, -1.0, 0.85, "steel", P.STEEL, "-x")
	_dress(k, 0.8, -6.0, 1.8, -1.0, 0.85, 4)
	P.bin(k, -4.5, -1.0, 0.4)
	P.trash(k, -3.6, -1.4)
	P.crate(k, -15.2, -11.7, 0.6)
	P.crate(k, -14.5, -11.7, 0.6)
	P.crate(k, -14.85, -11.7, 0.6, 0.6)

	# --- conducto superior (y 3.4) hacia el almacén y soportes colgantes
	P.tunnel(k, Vector3(2.0, 3.4, -17.2), Vector3(-16.4, 3.4, -17.2), 1.0, 0.6, "steel", P.STEEL)
	for cx in [-13.0, -9.0, -1.0]:
		k.box("steel", Vector3(cx, 1.65, -17.2), Vector3(0.2, 3.3, 0.2), P.STEEL_D, true)
	k.layer = "detail"
	for cx in [-14.0, -10.0, -6.0, -2.0]:
		k.cyl("plain", Vector3(cx, 4.55, -17.2), 0.03, 0.9, 4, P.STEEL_D)
	k.layer = "main"

	# --- morralla
	P.crumbs(k, -18.0, -12.0, -2.0, -2.0, 0.0, 30)
	P.crumbs(k, -17.6, -20.0, 1.8, -19.2, 0.85, 20)
	P.trash(k, -17.5, -16.0)

	# --- marcadores
	k.marker("OwnerSpawn", Vector3(-10.0, 0.05, -9.0), "spawn")
	k.marker("POI_Kitchen_Counter", Vector3(-5.8, 0.85, -19.6), "poi")
	k.marker("POI_Kitchen_Island", Vector3(-12.0, 0.85, -5.2), "poi")
	k.marker("POI_Kitchen_CoolerRoof", Vector3(-18.2, 3.4, -15.5), "poi")
	k.marker("POI_Kitchen_Hatch", Vector3(-16.5, 0.85, -0.5), "poi")
	k.marker("POI_Kitchen_Floor", Vector3(-10.0, 0.0, -9.0), "poi")

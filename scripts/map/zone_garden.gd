extends RefCounted
## Jardín central (x -20..20, z 0.2..20): terraza, césped, caminos, fuente, setos con túneles, pérgola elevada, muros bajos, árboles.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func build(k: MapKit) -> void:
	k.zone = "garden"
	k.layer = "main"

	# --- terraza y caminos de piedra (sobre el césped)
	k.plane("stone", -20.0, 0.2, 4.0, 8.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -12.0, 8.0, -9.0, 15.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -20.0, 12.0, 20.0, 15.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", 9.0, 0.2, 13.0, 12.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -1.5, 15.0, 1.5, 20.0, 0.012, P.STONE_T, 1.0, 2.0)

	# --- fuente central con rampa al borde (0.85)
	P.fountain(k, 0.0, 13.5, 3.0)
	P.ramp(k, Vector3(4.37, 0.0, 13.5), Vector3(2.77, 0.85, 13.5), 0.8)

	# --- terraza del restaurante: ventanilla de paso, mesas y sillas
	P.counter(k, -17.5, 0.2, -15.5, 1.4, 0.85, "marble", P.W, "+z", false)
	P.table(k, -17.5, 1.4, -15.5, 3.2, 0.85, "marble", P.W, P.GOLD)
	P.ramp(k, Vector3(-16.5, 0.85, 3.2), Vector3(-16.5, 0.0, 4.8), 0.8)
	P.food(k, "plate", -16.8, 0.85, 2.3)
	P.food(k, "glass", -16.2, 0.85, 2.6)
	for s in [Vector2(-13.5, 3.2), Vector2(-6.5, 3.2), Vector2(1.0, 3.2), Vector2(-13.5, 6.0), Vector2(-6.5, 6.0), Vector2(1.0, 6.0)]:
		P.terrace_set(k, s.x, s.y)
	P.crumbs(k, -15.0, 2.0, 2.5, 7.0, 0.012, 30)
	# jardineras a ambos lados de la puerta trasera
	P.planter(k, -12.9, 0.6, -12.1, 1.6)
	P.planter(k, -8.9, 0.6, -8.1, 1.6)

	# --- muro bajo de la terraza (0.85) con rampas de subida
	P.lowwall(k, -20.0, 7.8, -12.6, 8.2)
	P.lowwall(k, -8.4, 7.8, -2.0, 8.2)
	P.ramp(k, Vector3(-17.5, 0.0, 6.2), Vector3(-17.5, 0.85, 7.8), 0.8)
	P.ramp(k, Vector3(-3.0, 0.0, 6.2), Vector3(-3.0, 0.85, 7.8), 0.8)

	# --- setos con túneles de 0.6 para ratas (el Gato y el Dueño no caben)
	P.hedge(k, -20.0, 9.0, -13.2, 9.9, 1.6, [-16.6])
	P.hedge(k, -13.2, 9.0, -12.3, 12.0, 1.6, [10.5])
	P.hedge(k, 1.5, 17.0, 7.0, 17.9, 1.6, [4.2])
	P.hedge(k, 6.0, 5.0, 6.9, 12.0, 1.6, [8.5])
	P.hedge(k, 14.0, 16.0, 20.0, 16.9, 1.6, [17.0])
	P.hedge(k, 14.5, 5.0, 20.0, 5.9, 1.6, [17.2])

	# --- pérgola elevada con escalera de rampas
	P.pergola(k, -19.0, 15.5, -15.0, 19.5, 2.55)
	P.stair_run(k, Vector3(-7.8, 0.0, 17.5), Vector2(-1, 0), 1.4, 2.55)
	P.food(k, "bottle", -10.0, 0.85, 17.5)
	P.food(k, "plate", -12.8, 1.7, 17.2)

	# --- árboles, arbustos y farolas (luz horneada)
	for tp in [Vector2(-17.0, 12.2), Vector2(-5.5, 18.8), Vector2(4.5, 9.8), Vector2(17.5, 10.8), Vector2(10.5, 18.6), Vector2(18.5, 2.5)]:
		P.tree(k, tp.x, tp.y, 3.4 + k.rng.randf() * 0.6, 1.7 + k.rng.randf() * 0.4)
	for bp in [Vector2(-19.2, 3.0), Vector2(-19.3, 6.0), Vector2(19.2, 7.0), Vector2(19.3, 13.0), Vector2(19.0, 19.0), Vector2(-7.0, 19.3), Vector2(7.0, 19.3), Vector2(7.6, 1.2), Vector2(14.5, 1.2), Vector2(-3.0, 10.5)]:
		P.bush(k, bp.x, bp.y, 0.6 + k.rng.randf() * 0.3)
	for lp in [Vector2(-12.3, 9.2), Vector2(-8.7, 9.2), Vector2(-4.6, 11.0), Vector2(4.6, 15.5), Vector2(8.5, 6.0), Vector2(13.5, 11.0), Vector2(-1.8, 18.8), Vector2(14.0, 2.0)]:
		P.lamp_post(k, lp.x, lp.y)

	# --- morralla del jardín
	P.flowers(k, -19.0, 10.2, -14.0, 11.8, 25)
	P.flowers(k, 7.5, 5.5, 8.8, 11.5, 15)
	P.flowers(k, 14.5, 6.5, 19.5, 15.5, 30)
	P.flowers(k, -8.0, 16.0, 12.0, 19.5, 30)
	P.trash(k, 11.0, 1.5)

	# --- marcadores de puntos de interés (la salida y los spawns están en zone_garden_ext.gd)
	k.marker("POI_Garden_Fountain", Vector3(2.6, 0.85, 13.5), "poi")
	k.marker("POI_Garden_Pergola", Vector3(-15.25, 2.55, 17.5), "poi")
	k.marker("POI_Garden_Terrace", Vector3(-16.5, 0.85, 2.3), "poi")
	k.marker("POI_Garden_Lawn", Vector3(10.0, 0.0, 14.0), "poi")
	k.marker("POI_Garden_HedgeTunnel", Vector3(17.0, 0.0, 16.45), "poi")

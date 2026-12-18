extends RefCounted
## Ampliación del jardín (x -32..32, z 0.2..30): terraza oeste con estanque, huerto con bancales,
## laberinto de setos con templete elevado, invernadero de cristal con conducto para ratas,
## jardín de rosas este, cobertizo con tejado transitable y salida sur.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func build(k: MapKit) -> void:
	k.zone = "garden"
	k.layer = "main"

	# --- pavimentos
	k.plane("stone", -32.0, 0.2, -20.0, 8.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", 4.0, 0.2, 32.0, 6.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -27.0, 8.0, -24.0, 12.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", 24.0, 6.0, 27.0, 12.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -32.0, 12.0, -20.0, 15.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", 20.0, 12.0, 32.0, 15.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", -1.5, 20.0, 1.5, 30.0, 0.012, P.STONE_T, 1.0, 2.0)
	k.plane("stone", 11.0, 21.0, 21.0, 28.0, 0.012, Color(0.85, 0.9, 0.85), 1.0, 2.0)

	# --- terraza oeste con mesas, muro bajo y jardineras
	for s in [Vector2(-30.0, 3.5), Vector2(-22.0, 3.5), Vector2(-30.0, 6.0), Vector2(-22.0, 6.0)]:
		P.terrace_set(k, s.x, s.y)
	P.lowwall(k, -32.0, 7.8, -27.5, 8.2)
	P.lowwall(k, -24.5, 7.8, -20.0, 8.2)
	P.ramp(k, Vector3(-28.0, 0.0, 6.2), Vector3(-28.0, 0.85, 7.8), 0.8)
	P.planter(k, -31.9, 10.0, -31.0, 14.0)
	P.planter(k, -31.9, 16.0, -31.0, 20.0)
	P.crumbs(k, -31.0, 2.0, -20.0, 7.0, 0.012, 25)

	# --- estanque / segunda fuente con rampa al borde
	P.fountain(k, -25.0, 19.5, 2.4)
	P.ramp(k, Vector3(-21.2, 0.0, 19.5), Vector3(-22.8, 0.85, 19.5), 0.8)

	# --- huerto: bancales con rampa de acceso y frutales
	for bx in [-18.0, -10.0]:
		P.planter(k, bx, 21.5, bx + 6.0, 22.5, 0.6)
		P.planter(k, bx, 24.0, bx + 6.0, 25.0, 0.6)
		P.ramp(k, Vector3(bx + 3.0, 0.0, 20.4), Vector3(bx + 3.0, 0.6, 21.5), 0.8)
	for tx in [-30.0, -26.0, -22.0, -18.0, -14.0, -10.0, -6.0]:
		P.tree(k, tx, 27.8, 3.3 + k.rng.randf() * 0.5, 1.6 + k.rng.randf() * 0.3)

	# --- laberinto de setos con templete elevado (escalera de rampas hasta las vigas de la pérgola)
	P.hedge(k, -6.0, 21.0, -1.2, 21.9, 1.6, [-3.6])
	P.hedge(k, 1.2, 21.0, 6.0, 21.9, 1.6, [3.6])
	P.hedge(k, -6.0, 21.9, -5.1, 27.0, 1.6, [24.5])
	P.hedge(k, -6.0, 27.0, -1.5, 27.9, 1.6, [-3.7])
	P.hedge(k, 1.5, 27.0, 6.0, 27.9, 1.6, [3.7])
	P.pergola(k, -2.0, 22.5, 2.0, 26.5, 2.55)
	P.stair_run(k, Vector3(9.2, 0.0, 24.5), Vector2(-1, 0), 1.4, 2.55)
	P.lamp_post(k, -1.0, 28.8)
	P.lamp_post(k, 1.0, 28.8)

	# --- invernadero de cristal con conducto de rata (0.6) en la pared sur
	var gh: Dictionary = {"za": "garden", "zb": "garden", "a_lo": ["glass", P.W, 1.0], "a_hi": ["glass", P.W, 1.0], "b_lo": ["glass", P.W, 1.0], "b_hi": ["glass", P.W, 1.0], "band": 2.0}
	P.wall(k, Vector2(11.0, 21.0), Vector2(21.0, 21.0), 3.0, 0.1, [[14.0, 16.0, 0.0, 3.0, ""]], gh)
	P.wall(k, Vector2(11.0, 28.0), Vector2(21.0, 28.0), 3.0, 0.1, [[16.5, 17.5, 0.0, 0.6, ""]], gh)
	P.wall(k, Vector2(11.0, 21.0), Vector2(11.0, 28.0), 3.0, 0.1, [], gh)
	P.wall(k, Vector2(21.0, 21.0), Vector2(21.0, 28.0), 3.0, 0.1, [], gh)
	k.box("glass", Vector3(16.0, 3.05, 24.5), Vector3(10.0, 0.05, 7.0), P.W, false)
	for gx in [11.0, 21.0]:
		for gz in [21.0, 28.0]:
			k.box("steel", Vector3(gx, 1.5, gz), Vector3(0.14, 3.0, 0.14), P.STEEL_D, false)
	P.planter(k, 12.5, 22.5, 19.5, 23.5, 0.6)
	P.planter(k, 12.5, 25.5, 19.5, 26.5, 0.6)
	P.ramp(k, Vector3(15.0, 0.0, 21.4), Vector3(15.0, 0.6, 22.5), 0.8)
	P.food(k, "tomato", 14.0, 0.6, 23.0)
	P.food(k, "lettuce", 17.0, 0.6, 26.0)

	# --- este: terraza, rosales con túneles, cobertizo con tejado transitable
	for s in [Vector2(22.0, 3.5), Vector2(29.5, 3.5)]:
		P.terrace_set(k, s.x, s.y)
	P.hedge(k, 21.0, 9.0, 24.0, 9.9, 1.6, [22.5])
	P.hedge(k, 27.0, 9.0, 32.0, 9.9, 1.6, [29.5], Color(0.6, 0.4, 0.45))
	P.hedge(k, 21.5, 23.5, 28.0, 24.4, 1.6, [24.5, 27.0])
	P.hedge(k, 24.0, 26.8, 31.0, 27.7, 1.6, [28.5])
	k.box("wood", Vector3(28.0, 1.275, 14.0), Vector3(6.0, 2.55, 5.0), Color(0.75, 0.6, 0.45), true, 1.5, 1.0)
	k.layer = "detail"
	k.decal("plain", Vector3(24.994, 1.0, 14.0), Vector3.LEFT, Vector2(1.2, 2.0), Color(0.45, 0.32, 0.25))
	k.decal("plain", Vector3(24.99, 1.0, 14.4), Vector3.LEFT, Vector2(0.05, 0.2), P.GOLD)
	k.layer = "main"
	P.stair_run(k, Vector3(17.8, 0.0, 14.0), Vector2(1, 0), 1.4, 2.55)
	P.barrel(k, 31.2, 11.0)
	P.barrel(k, 31.2, 12.0)
	P.crate(k, 31.3, 17.5, 0.6)
	P.crate(k, 30.6, 17.5, 0.6)

	# --- árboles, arbustos y farolas de la ampliación
	for tp in [Vector2(-28.0, 12.0), Vector2(27.0, 18.0), Vector2(23.0, 8.5), Vector2(-14.0, 22.0)]:
		P.tree(k, tp.x, tp.y, 3.4 + k.rng.randf() * 0.5, 1.6 + k.rng.randf() * 0.4)
	for bp in [Vector2(-31.0, 22.0), Vector2(-31.2, 25.0), Vector2(31.0, 22.0), Vector2(31.0, 28.5), Vector2(-20.5, 25.5), Vector2(21.5, 19.0), Vector2(8.5, 28.8), Vector2(-9.0, 19.0)]:
		P.bush(k, bp.x, bp.y, 0.6 + k.rng.randf() * 0.3)
	for lp in [Vector2(-25.5, 9.0), Vector2(-25.5, 13.5), Vector2(25.5, 9.0), Vector2(25.5, 13.5), Vector2(-14.0, 20.0), Vector2(10.0, 21.0), Vector2(22.0, 22.0), Vector2(-28.0, 1.5), Vector2(28.0, 1.5)]:
		P.lamp_post(k, lp.x, lp.y)
	P.flowers(k, -31.0, 15.0, -26.0, 19.0, 25)
	P.flowers(k, 21.0, 18.0, 30.0, 22.0, 25)
	P.flowers(k, 22.0, 15.0, 31.0, 22.0, 15)
	P.trash(k, 30.0, 14.5)

	# --- salida y puntos de interés
	k.marker("ExitGate", Vector3(0.0, 0.0, 29.6), "exit")
	for i in 6:
		k.marker("RatSpawn_%02d" % (i + 1), Vector3(22.0 + float(i) * 1.6, 0.05, 29.0), "spawn")
	k.marker("POI_Garden_Pond", Vector3(-22.6, 0.85, 19.5), "poi")
	k.marker("POI_Garden_Gazebo", Vector3(1.75, 2.55, 24.5), "poi")
	k.marker("POI_Garden_Greenhouse", Vector3(16.0, 0.6, 23.0), "poi")
	k.marker("POI_Garden_ShedRoof", Vector3(28.0, 2.55, 14.0), "poi")
	k.marker("POI_Garden_RaisedBed", Vector3(-15.0, 0.6, 22.0), "poi")
	k.marker("POI_Garden_WestWall", Vector3(-30.0, 0.85, 8.0), "poi")
	k.marker("POI_Garden_RoseTunnel", Vector3(24.5, 0.0, 23.95), "poi")
	k.marker("POI_Garden_SouthGate", Vector3(0.0, 0.0, 28.5), "poi")

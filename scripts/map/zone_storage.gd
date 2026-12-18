extends RefCounted
## Almacén central (x 2.2..20, z -20..-0.2): estanterías con hueco inferior, torre de rampas, entreplanta y conducto superior.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func build(k: MapKit) -> void:
	k.zone = "storage"
	k.layer = "main"

	# --- bombillas horneadas
	for lp in [Vector2(6, -14), Vector2(12, -14), Vector2(6, -6), Vector2(12, -6), Vector2(17, -4), Vector2(9, -2)]:
		k.add_light(Vector3(lp.x, 4.4, lp.y), Color(1.0, 0.82, 0.55), 0.6, 8.5)
		P.lamp_shade(k, lp.x, lp.y, 4.6, Color(1.0, 0.85, 0.6))

	# --- torre de rampas junto al muro norte: suelo -> 3.4
	P.stair_run(k, Vector3(3.0, 0.0, -19.1), Vector2(1, 0), 1.4, 3.4)
	P.deck(k, 13.0, -19.8, 15.0, -16.7, 3.4)
	P.food(k, "plate", 14.0, 3.4, -18.9)
	P.food(k, "bread", 14.4, 3.4, -17.6)
	# bajada a la entreplanta (3.4 -> 2.55)
	P.ramp(k, Vector3(15.0, 3.4, -18.8), Vector3(16.5, 2.55, -18.8), 1.2, 0.1, "steel", P.STEEL)

	# --- entreplanta (2.55) con rampa ancha para el Dueño y el Gato
	P.deck(k, 16.5, -19.8, 20.0, -8.0, 2.55, "steel", P.STEEL, true)
	for pz in [-14.0]:
		for px in [16.6, 19.9]:
			k.box("steel", Vector3(px, 1.2, pz), Vector3(0.12, 2.4, 0.12), P.STEEL_D, true)
	P.ramp(k, Vector3(18.65, 0.0, -1.2), Vector3(18.65, 2.55, -8.0), 2.4, 0.15, "steel", P.STEEL)
	# barandillas (solo visuales)
	k.layer = "detail"
	k.box("plain", Vector3(16.5, 3.05, -12.5), Vector3(0.05, 0.05, 9.0), P.GOLD, false)
	k.box("plain", Vector3(16.5, 2.8, -12.5), Vector3(0.04, 0.04, 9.0), P.GOLD, false)
	k.box("plain", Vector3(16.9, 3.05, -8.1), Vector3(0.8, 0.05, 0.05), P.GOLD, false)
	k.layer = "main"

	# --- conducto superior hacia la cocina
	P.tunnel(k, Vector3(13.0, 3.4, -17.2), Vector3(2.0, 3.4, -17.2), 1.0, 0.6, "steel", P.STEEL)
	for cx in [4.5, 8.5, 12.0]:
		k.box("steel", Vector3(cx, 1.65, -17.2), Vector3(0.2, 3.3, 0.2), P.STEEL_D, true)

	# --- estanterías metálicas (hueco inferior de 0.5: escondite/atajo solo para ratas)
	P.shelf_unit(k, 2.3, -15.5, 3.3, -11.5)
	P.shelf_unit(k, 6.0, -15.5, 7.0, -9.0)
	P.shelf_unit(k, 9.0, -14.0, 10.0, -6.0)
	P.shelf_unit(k, 11.0, -14.0, 12.0, -9.0)
	P.shelf_unit(k, 13.5, -13.0, 14.5, -9.0)
	P.shelf_unit(k, 3.0, -4.0, 9.0, -3.0)
	P.shelf_unit(k, 11.0, -6.5, 15.0, -5.5)

	# --- palés y cajas apiladas (escalones para saltar)
	P.pallet(k, 14.0, -3.4, 16.0, -1.6)
	P.crate(k, 14.5, -2.9, 0.6, 0.14)
	P.crate(k, 15.4, -2.9, 0.6, 0.14)
	P.crate(k, 14.5, -2.1, 0.6, 0.14)
	P.crate(k, 14.5, -2.9, 0.6, 0.74)
	P.crate(k, 14.5, -2.1, 0.6, 0.74, Color(0.85, 0.7, 0.5))
	P.crate(k, 14.5, -2.5, 0.5, 1.34)
	P.pallet(k, 3.0, -1.8, 4.6, -0.5)
	P.crate(k, 3.6, -1.2, 0.6, 0.14)
	P.crate(k, 4.2, -1.2, 0.4, 0.14)
	P.crate(k, 6.4, -17.0, 0.6)
	P.crate(k, 7.05, -17.0, 0.6)
	P.crate(k, 6.75, -17.0, 0.6, 0.6)

	# --- sacos de harina junto al conducto secreto R3 (dejan 0.375 entre sacos y muro: solo cabe una rata)
	P.sack(k, 16.0, -0.8)
	P.sack(k, 16.65, -0.8)
	P.sack(k, 17.3, -0.8)
	P.sack(k, 16.35, -0.8, 0.54)
	P.sack(k, 17.0, -0.8, 0.54)

	# --- barriles y sacos bajo la entreplanta
	P.barrel(k, 17.2, -15.0)
	P.barrel(k, 18.0, -15.6)
	P.barrel(k, 18.9, -14.8)
	P.barrel(k, 17.6, -8.8)
	P.barrel(k, 19.3, -8.8)
	P.sack(k, 18.3, -17.8)
	P.sack(k, 17.4, -18.4)
	P.sack(k, 18.9, -18.6)
	P.sack(k, 18.3, -17.8, 0.54)

	# --- tuberías, cartones y basura
	P.pipe(k, Vector3(2.4, 3.0, -0.4), Vector3(20.0, 3.0, -0.4), 0.1)
	P.pipe(k, Vector3(2.4, 2.6, -19.9), Vector3(20.0, 2.6, -19.9), 0.07, P.GOLD)
	P.crumbs(k, 3.0, -12.0, 15.0, -1.0, 0.0, 25)
	P.trash(k, 5.0, -2.0)
	P.trash(k, 12.8, -8.0)
	P.trash(k, 19.0, -9.5)

	# --- marcadores
	k.marker("POI_Storage_RackTop", Vector3(14.0, 3.4, -18.3), "poi")
	k.marker("POI_Storage_Mezzanine", Vector3(18.5, 2.55, -14.0), "poi")
	k.marker("POI_Storage_Duct", Vector3(6.0, 3.4, -17.2), "poi")
	k.marker("POI_Storage_Floor", Vector3(8.0, 0.0, -6.0), "poi")
	k.marker("POI_Storage_SecretR3", Vector3(17.0, 0.0, -0.4), "poi")

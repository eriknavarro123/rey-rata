extends RefCounted
## Ala este del almacén (x 20.4..32, z -30..-0.2): bodega de vinos con altillo (2.55) conectado a la pasarela del pasillo,
## torre de rampas hasta 3.4, barricas bajo el altillo, muelle de carga y conducto secreto R5.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func build(k: MapKit) -> void:
	k.zone = "storage"
	k.layer = "main"
	for lp in [Vector2(24, -26), Vector2(29, -26), Vector2(24, -18), Vector2(29, -18), Vector2(24, -10), Vector2(29, -10), Vector2(27, -3)]:
		k.add_light(Vector3(lp.x, 4.4, lp.y), Color(1.0, 0.82, 0.55), 0.55, 8.5)
		P.lamp_shade(k, lp.x, lp.y, 4.6, Color(1.0, 0.85, 0.6))

	# --- altillo de la bodega (continúa la pasarela del pasillo)
	P.deck(k, 20.4, -30.0, 32.0, -24.0, 2.55, "steel", P.STEEL, true)
	for px in [26.0, 31.9]:
		k.box("steel", Vector3(px, 1.2, -27.0), Vector3(0.14, 2.4, 0.14), P.STEEL_D, true)
	k.layer = "detail"
	k.box("plain", Vector3(26.2, 3.05, -24.05), Vector3(11.6, 0.05, 0.05), P.GOLD, false)
	k.layer = "main"
	P.crate(k, 28.6, -29.2, 0.6, 2.55)
	P.crate(k, 29.3, -29.2, 0.6, 2.55)
	P.food(k, "bottle", 28.6, 3.15, -29.2)
	P.food(k, "glass", 29.3, 3.15, -29.2)

	# --- torre de rampas (suelo -> 3.4) que desemboca en el altillo
	P.stair_run(k, Vector3(20.8, 0.0, -22.0), Vector2(1, 0), 1.4, 3.4)
	P.deck(k, 30.8, -24.0, 32.0, -20.8, 3.4, "steel", P.STEEL)
	P.ramp(k, Vector3(31.4, 3.4, -24.0), Vector3(31.4, 2.55, -25.6), 1.0, 0.1, "steel", P.STEEL)
	P.food(k, "plate", 31.4, 3.4, -21.9)

	# --- barricas bajo el altillo
	for i in 9:
		P.barrel(k, 21.6 + float(i) * 1.2, -29.3)
	for i in 5:
		P.barrel(k, 22.5 + float(i) * 1.8, -25.6)

	# --- bodega: estanterías de vino con hueco inferior
	P.shelf_unit(k, 22.5, -16.0, 28.5, -15.0)
	P.shelf_unit(k, 22.5, -8.5, 28.5, -7.5)
	P.shelf_unit(k, 30.0, -16.0, 31.4, -7.5)

	# --- muelle de carga junto a la puerta D8
	P.pallet(k, 21.5, -5.2, 23.5, -3.4)
	P.crate(k, 22.0, -4.7, 0.6, 0.14)
	P.crate(k, 22.9, -4.7, 0.6, 0.14)
	P.crate(k, 22.45, -4.7, 0.6, 0.74)
	P.pallet(k, 28.5, -6.0, 30.5, -4.2)
	P.crate(k, 29.0, -5.5, 0.6, 0.14)
	P.crate(k, 29.9, -5.5, 0.6, 0.14)
	P.crate(k, 29.45, -5.5, 0.6, 0.74)
	P.crate(k, 29.45, -5.5, 0.5, 1.34)
	k.box("plain", Vector3(26.0, 0.5, -3.4), Vector3(1.2, 1.0, 2.0), Color(0.95, 0.75, 0.15), true)
	k.box("plain", Vector3(26.0, 1.4, -2.6), Vector3(0.15, 1.8, 0.15), P.STEEL_D, false)

	# --- sacos junto al conducto secreto R5 (dejan 0.375 contra el muro: solo cabe una rata)
	P.sack(k, 30.3, -0.8)
	P.sack(k, 30.95, -0.8)
	P.sack(k, 31.6, -0.8)
	P.sack(k, 30.6, -0.8, 0.54)

	P.pipe(k, Vector3(20.6, 3.0, -0.4), Vector3(31.9, 3.0, -0.4), 0.1)
	P.pipe(k, Vector3(31.9, 2.4, -22.0), Vector3(31.9, 2.4, -0.4), 0.08, P.GOLD)
	P.crumbs(k, 21.0, -14.0, 31.0, -1.0, 0.0, 30)
	P.trash(k, 25.5, -1.5)
	P.trash(k, 28.0, -22.0)

	k.marker("POI_WingE_Loft", Vector3(26.0, 2.55, -27.0), "poi")
	k.marker("POI_WingE_TowerTop", Vector3(31.4, 3.4, -22.4), "poi")
	k.marker("POI_WingE_Cellar", Vector3(26.0, 0.0, -11.5), "poi")
	k.marker("POI_WingE_SecretR5", Vector3(31.3, 0.0, -0.4), "poi")
	k.marker("POI_WingE_Dock", Vector3(22.5, 0.0, -2.0), "poi")

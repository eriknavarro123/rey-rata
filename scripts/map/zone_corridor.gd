extends RefCounted
## Pasillo de servicio (x -20.4..20.4, z -30..-20.4): une las alas oeste y este por el norte del edificio.
## Pasarela a 2.55 (rampa ancha para el Dueño y el Gato), carros de servicio, barriles, cajas y tuberías.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func build(k: MapKit) -> void:
	k.layer = "main"
	# --- mitad oeste (zona cocina)
	k.zone = "kitchen"
	for lx in [-16.0, -8.0, 0.0]:
		k.add_light(Vector3(lx, 4.4, -25.0), Color(1.0, 0.97, 0.92), 0.5, 9.0)
		P.lamp_shade(k, lx, -25.0, 4.6)
	P.deck(k, -4.0, -30.0, 2.0, -28.4, 2.55, "steel", P.STEEL, true)
	P.ramp(k, Vector3(-4.0, 2.55, -29.2), Vector3(-11.0, 0.0, -29.2), 1.6, 0.15, "steel", P.STEEL)
	for cx in [-14.0, -9.0, -4.0]:
		P.table(k, cx, -22.2, cx + 2.4, -21.2, 0.85, "steel", P.STEEL)
		P.food(k, "plate", cx + 0.6, 0.85, -21.7)
		P.food(k, "bread", cx + 1.6, 0.85, -21.7)
	P.crate(k, -15.0, -27.0, 0.7)
	P.crate(k, -14.3, -27.0, 0.7)
	P.crate(k, -14.65, -27.0, 0.7, 0.7)
	P.barrel(k, -12.5, -23.5)
	P.barrel(k, -11.6, -23.8)
	P.bin(k, -18.5, -21.5, 0.4)
	P.trash(k, -17.5, -22.5)

	# --- mitad este (zona almacén)
	k.zone = "storage"
	for lx in [6.0, 14.0]:
		k.add_light(Vector3(lx, 4.4, -25.0), Color(1.0, 0.82, 0.55), 0.6, 9.0)
		P.lamp_shade(k, lx, -25.0, 4.6, Color(1.0, 0.85, 0.6))
	P.deck(k, 2.0, -30.0, 20.4, -28.4, 2.55, "steel", P.STEEL, true)
	for px in [8.0, 14.0]:
		k.box("steel", Vector3(px, 1.2, -29.2), Vector3(0.14, 2.4, 0.14), P.STEEL_D, true)
	k.layer = "detail"
	k.box("plain", Vector3(8.2, 3.05, -28.45), Vector3(24.8, 0.05, 0.05), P.GOLD, false)
	k.box("plain", Vector3(8.2, 2.8, -28.45), Vector3(24.8, 0.04, 0.04), P.GOLD, false)
	k.layer = "main"
	for cx in [6.0, 11.0, 16.0]:
		P.table(k, cx, -22.2, cx + 2.4, -21.2, 0.85, "steel", P.STEEL)
		P.food(k, "bottle", cx + 0.8, 0.85, -21.7)
		P.food(k, "plate", cx + 1.6, 0.85, -21.7)
	for bx in [6.0, 8.4, 10.8, 13.2, 15.6, 18.0]:
		P.barrel(k, bx, -29.3)
	P.crate(k, 3.5, -26.5, 0.7)
	P.crate(k, 4.2, -26.5, 0.7)
	P.crate(k, 3.85, -26.5, 0.7, 0.7)
	P.pallet(k, 9.0, -26.6, 11.0, -24.8)
	P.crate(k, 9.6, -25.7, 0.6, 0.14)
	P.crate(k, 10.4, -25.7, 0.6, 0.14)
	P.sack(k, 17.0, -24.0)
	P.sack(k, 17.7, -24.2)
	P.pipe(k, Vector3(-20.0, 4.3, -25.0), Vector3(20.0, 4.3, -25.0), 0.2)
	P.pipe(k, Vector3(-20.0, 3.9, -23.0), Vector3(20.0, 3.9, -23.0), 0.1, P.GOLD)
	P.crumbs(k, 2.0, -28.0, 18.0, -22.5, 0.0, 30)
	P.trash(k, 12.0, -23.0)

	k.marker("POI_Corridor_Catwalk", Vector3(8.0, 2.55, -29.2), "poi")
	k.marker("POI_Corridor_Floor", Vector3(-10.0, 0.0, -25.0), "poi")
	k.marker("POI_Corridor_FloorE", Vector3(13.5, 0.0, -25.5), "poi")

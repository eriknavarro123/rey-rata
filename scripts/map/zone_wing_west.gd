extends RefCounted
## Ala oeste de la cocina (x -32..-20.4, z -30..-0.2): comedor de personal, pastelería y economato con cámara fría.
## Rutas: torre de rampas pegada al muro oeste (3.4 -> suelo) unida por un conducto superior con la cámara de la cocina,
## ventanilla de paso hacia la cocina, techo de la cámara 2 (3.4) y escalera larga hacia el pasillo de servicio.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")


static func _cold_room(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float) -> void:
	k.box("steel", Vector3((x1 + x2) * 0.5, h * 0.5, (z1 + z2) * 0.5), Vector3(x2 - x1, h, z2 - z1), P.STEEL, true, 1.5, 1.0)
	var zc: float = (z1 + z2) * 0.5
	k.layer = "detail"
	k.decal("plain", Vector3(x2 + 0.006, 1.15, zc), Vector3.RIGHT, Vector2(1.3, 2.3), Color(0.82, 0.86, 0.92))
	k.decal("plain", Vector3(x2 + 0.01, 1.15, zc + 0.55), Vector3.RIGHT, Vector2(0.05, 0.8), P.GOLD)
	k.decal("plain", Vector3(x2 + 0.01, 2.05, zc), Vector3.RIGHT, Vector2(0.5, 0.2), Color(0.15, 0.2, 0.3))
	k.layer = "main"


static func _locker(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float) -> void:
	k.box("steel", Vector3((x1 + x2) * 0.5, h * 0.5, (z1 + z2) * 0.5), Vector3(x2 - x1, h, z2 - z1), Color(0.7, 0.8, 0.9), true)
	k.layer = "detail"
	var n: int = int((z2 - z1) / 0.6)
	for i in n:
		var zc: float = z1 + (float(i) + 0.5) * (z2 - z1) / float(n)
		k.decal("plain", Vector3(x2 + 0.006, h * 0.5, zc), Vector3.RIGHT, Vector2((z2 - z1) / float(n) - 0.05, h - 0.2), Color(0.45, 0.62, 0.8))
		k.decal("plain", Vector3(x2 + 0.01, h * 0.55, zc + 0.15), Vector3.RIGHT, Vector2(0.03, 0.18), P.GOLD)
	k.layer = "main"


static func build(k: MapKit) -> void:
	k.zone = "kitchen"
	k.layer = "main"
	for lx in [-28.0, -24.0]:
		for lz in [-26.0, -18.0, -10.0, -3.0]:
			k.add_light(Vector3(lx, 4.4, lz), Color(1.0, 0.95, 0.85), 0.5, 8.5)
			P.lamp_shade(k, lx, lz, 4.6)

	# --- ruta superior: conducto desde el techo de la cámara de la cocina y torre de rampas hasta el comedor
	P.tunnel(k, Vector3(-20.0, 3.4, -14.5), Vector3(-30.5, 3.4, -14.5), 1.0, 0.6, "steel", P.STEEL)
	P.deck(k, -32.0, -16.0, -30.5, -12.5, 3.4, "steel", P.STEEL)
	for cx in [-24.0, -28.0]:
		k.box("steel", Vector3(cx, 1.65, -14.5), Vector3(0.2, 3.3, 0.2), P.STEEL_D, true)
	P.stair_run(k, Vector3(-31.2, 3.4, -12.5), Vector2(0, 1), 1.4, 0.0)

	# --- comedor de personal (la mesa pegada a la torre y la mesa de la ventanilla son rutas para ratas)
	P.table(k, -30.5, -5.3, -26.5, -4.1, 0.85, "wood", P.PINE, P.WALNUT)
	P.table(k, -24.0, -5.3, -20.4, -4.1, 0.85, "wood", P.PINE, P.WALNUT)
	P.ramp(k, Vector3(-22.2, 0.85, -4.1), Vector3(-22.2, 0.0, -2.5), 0.8)
	for cx in [-29.5, -28.2, -27.0]:
		P.chair(k, cx, -3.5, 0, -1)
		P.chair(k, cx, -5.9, 0, 1)
	for fx in [-29.5, -28.0, -22.8, -21.2]:
		P.food(k, "plate", fx, 0.85, -4.7)
	P.food(k, "bread", -27.4, 0.85, -4.7)
	P.food(k, "bottle", -23.0, 0.85, -4.7)
	_locker(k, -32.0, -4.0, -31.4, -0.6, 2.0)

	# --- pastelería
	P.table(k, -29.0, -11.8, -23.0, -10.6, 0.85, "marble", P.W, P.STEEL_D)
	P.table(k, -29.0, -8.8, -23.0, -7.6, 0.85, "marble", P.W, P.STEEL_D)
	for kind in ["bread", "plate", "bread", "cheese", "plate", "bread"]:
		var zz: float = k.rng.randf_range(-11.5, -10.9) if k.rng.randf() < 0.5 else k.rng.randf_range(-8.5, -7.9)
		P.food(k, kind, k.rng.randf_range(-28.5, -23.5), 0.85, zz)
	P.counter(k, -32.0, -27.0, -31.0, -20.5, 0.85, "marble", P.W, "+x")
	P.food(k, "pot", -31.5, 0.85, -22.0)
	P.food(k, "pot", -31.5, 0.85, -24.5)

	# --- economato y cámara fría 2 (techo a 3.4)
	_cold_room(k, -32.0, -30.0, -27.0, -24.0, 3.4)
	P.stair_run(k, Vector3(-27.0, 3.4, -27.5), Vector2(1, 0), 1.4, 0.0)
	P.shelf_unit(k, -31.5, -22.5, -27.5, -21.5)
	P.shelf_unit(k, -26.0, -22.5, -22.0, -21.5)
	P.shelf_unit(k, -31.5, -19.5, -27.5, -18.5)
	P.shelf_unit(k, -26.0, -19.5, -22.0, -18.5)
	P.barrel(k, -31.2, -17.5)
	P.barrel(k, -30.3, -17.3)
	P.crate(k, -22.0, -16.5, 0.6)
	P.crate(k, -22.7, -16.5, 0.6)
	P.crate(k, -22.35, -16.5, 0.6, 0.6)
	P.sack(k, -21.4, -24.5)
	P.sack(k, -21.4, -25.2)

	# --- tuberías, morralla y basura
	P.pipe(k, Vector3(-31.9, 2.6, -29.9), Vector3(-31.9, 2.6, -0.4), 0.08, P.GOLD)
	P.pipe(k, Vector3(-31.9, 1.4, -29.9), Vector3(-31.9, 1.4, -6.0), 0.06)
	P.crumbs(k, -31.0, -12.0, -21.0, -1.0, 0.0, 30)
	P.trash(k, -22.5, -20.3)
	P.trash(k, -30.0, -9.0)

	k.marker("POI_WingW_Tower", Vector3(-31.2, 3.4, -14.5), "poi")
	k.marker("POI_WingW_ColdRoof", Vector3(-29.5, 3.4, -27.0), "poi")
	k.marker("POI_WingW_Dining", Vector3(-28.5, 0.85, -4.7), "poi")
	k.marker("POI_WingW_PassTable", Vector3(-22.2, 0.85, -4.7), "poi")
	k.marker("POI_WingW_Floor", Vector3(-26.0, 0.0, -15.5), "poi")

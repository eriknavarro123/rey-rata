extends RefCounted
## Pasada de densidad y ambientación: mobiliario extra, parasoles, bancos, parterres, estatuas, guirnaldas, alfombras,
## cuadros y plantas. Los elementos del jardín se reparten con una semilla fija solo donde hay hueco libre
## (comprobando las colisiones ya generadas), así nunca tapan rutas ni conductos.

const MapKit = preload("res://scripts/map/map_kit.gd")
const P = preload("res://scripts/map/map_props.gd")

const TERRACOTTA := Color(0.85, 0.5, 0.36)
const BURGUNDY := Color(0.55, 0.14, 0.18)


# =========================================================================== utilidades
## ¿Hay hueco libre (sin colisiones por debajo de y_max) en un radio r alrededor de (x, z)?
static func _free(k: MapKit, x: float, z: float, r: float, y_max: float = 1.7) -> bool:
	for e in k._cols:
		var t: Transform3D = e[1]
		var s: Vector3 = e[2]
		var hh: Vector3 = s * 0.5
		if t.origin.y + hh.y < 0.15 or t.origin.y - hh.y > y_max:
			continue
		var ex: float = absf(t.basis.x.x) * hh.x + absf(t.basis.y.x) * hh.y + absf(t.basis.z.x) * hh.z
		var ez: float = absf(t.basis.x.z) * hh.x + absf(t.basis.y.z) * hh.y + absf(t.basis.z.z) * hh.z
		if absf(x - t.origin.x) < ex + r and absf(z - t.origin.z) < ez + r:
			return false
	return true


static func _in_rects(rects: Array, x: float, z: float) -> bool:
	for r in rects:
		if x > r[0] and x < r[2] and z > r[1] and z < r[3]:
			return true
	return false


static func rug(k: MapKit, x1: float, z1: float, x2: float, z2: float, col: Color) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	k.plane("plain", x1, z1, x2, z2, 0.007, col.darkened(0.25), 1.0, 0.0)
	k.plane("plain", x1 + 0.15, z1 + 0.15, x2 - 0.15, z2 - 0.15, 0.009, col, 1.0, 0.0)
	k.plane("plain", x1 + 0.45, z1 + 0.45, x2 - 0.45, z2 - 0.45, 0.011, col.lightened(0.18), 1.0, 0.0)
	k.layer = prev


static func stripes(k: MapKit, x1: float, z1: float, x2: float, z2: float, n: int, along_x: bool) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	for i in n:
		var c: Color = Color(0.95, 0.8, 0.1) if i % 2 == 0 else Color(0.12, 0.12, 0.14)
		if along_x:
			var a: float = x1 + (x2 - x1) * float(i) / float(n)
			k.plane("plain", a, z1, a + (x2 - x1) / float(n), z2, 0.008, c, 1.0, 0.0)
		else:
			var b: float = z1 + (z2 - z1) * float(i) / float(n)
			k.plane("plain", x1, b, x2, b + (z2 - z1) / float(n), 0.008, c, 1.0, 0.0)
	k.layer = prev


## Cuadro o pizarra de menú pegado a un muro (solo visual).
static func frame(k: MapKit, pos: Vector3, normal: Vector3, size: Vector2, pic: Color) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	k.decal("plain", pos, normal, size, Color(0.35, 0.22, 0.12))
	k.decal("plain", pos + normal * 0.006, normal, size - Vector2(0.14, 0.14), pic)
	k.decal("plain", pos + normal * 0.01, normal, Vector2(size.x * 0.5, size.y * 0.25), pic.lightened(0.35))
	k.layer = prev


static func potted_plant(k: MapKit, x: float, z: float, r: float = 0.24) -> void:
	k.cyl("plain", Vector3(x, 0.22, z), r, 0.44, 8, TERRACOTTA, true)
	k.ellipsoid("plain", Vector3(x, 0.7, z), Vector3(r * 1.6, 0.4, r * 1.6), 6, 3, Color(0.25, 0.58, 0.3))


static func parasol(k: MapKit, x: float, z: float, col: Color) -> void:
	k.cyl("plain", Vector3(x, 1.2, z), 0.03, 2.4, 5, P.STEEL_D)
	k.cone("plain", Vector3(x, 2.2, z), 1.55, 0.5, 8, col)


static func bench(k: MapKit, x: float, z: float, along_x: bool) -> void:
	var sz: Vector3 = Vector3(1.6, 0.06, 0.5) if along_x else Vector3(0.5, 0.06, 1.6)
	k.box("wood", Vector3(x, 0.43, z), sz, P.WALNUT, true, 0.0, 1.0)
	var bk: Vector3 = Vector3(1.6, 0.4, 0.05) if along_x else Vector3(0.05, 0.4, 1.6)
	var off: Vector3 = Vector3(0, 0.66, -0.22) if along_x else Vector3(-0.22, 0.66, 0)
	k.box("wood", Vector3(x, 0, z) + off, bk, P.WALNUT, true, 0.0, 1.0)
	for sx in [-0.65, 0.65]:
		var lp: Vector3 = Vector3(sx, 0.2, 0.0) if along_x else Vector3(0.0, 0.2, sx)
		k.box("plain", Vector3(x, 0, z) + lp, Vector3(0.06, 0.4, 0.4) if along_x else Vector3(0.4, 0.4, 0.06), P.STEEL_D, false)


static func statue(k: MapKit, x: float, z: float) -> void:
	k.box("marble", Vector3(x, 0.5, z), Vector3(0.8, 1.0, 0.8), P.W, true, 0.0, 1.0)
	k.cyl("plain", Vector3(x, 1.5, z), 0.2, 0.9, 6, P.GOLD)
	k.ellipsoid("plain", Vector3(x, 2.1, z), Vector3(0.22, 0.26, 0.22), 6, 3, P.GOLD)
	k.ellipsoid("plain", Vector3(x + 0.28, 1.65, z), Vector3(0.12, 0.45, 0.12), 5, 3, P.GOLD)


static func flower_bed(k: MapKit, x: float, z: float, w: float, d: float) -> void:
	var prev: String = k.layer
	k.layer = "main"
	k.plane("plain", x - w * 0.5, z - d * 0.5, x + w * 0.5, z + d * 0.5, 0.016, Color(0.36, 0.25, 0.17), 1.0, 0.0)
	for e in [[0.0, -d * 0.5, w, 0.14], [0.0, d * 0.5, w, 0.14], [-w * 0.5, 0.0, 0.14, d], [w * 0.5, 0.0, 0.14, d]]:
		k.box("stone", Vector3(x + e[0], 0.07, z + e[1]), Vector3(e[2], 0.14, e[3]), P.STONE_T, false, 0.0, 1.0)
	k.layer = "detail"
	for i in 3:
		k.ellipsoid("plain", Vector3(x + (float(i) - 1.0) * w * 0.28, 0.22, z), Vector3(0.4, 0.22, d * 0.3), 6, 3, Color(0.3, 0.62, 0.3).lerp(Color(0.2, 0.5, 0.25), k.rng.randf()))
	k.layer = prev
	P.flowers(k, x - w * 0.45, z - d * 0.4, x + w * 0.45, z + d * 0.4, 16)


static func string_lights(k: MapKit, a: Vector3, b: Vector3) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	var n: int = int(a.distance_to(b) / 0.7)
	for i in n + 1:
		var t: float = float(i) / float(maxi(n, 1))
		var p: Vector3 = a.lerp(b, t)
		p.y -= 0.5 * sin(t * PI)
		k.box("plain", p, Vector3(0.09, 0.09, 0.09), Color(1.0, 0.93, 0.6), false)
	k.layer = prev


static func chandelier(k: MapKit, x: float, z: float, y: float = 4.2) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	k.cyl("plain", Vector3(x, y + 0.4, z), 0.02, 0.8, 4, P.STEEL_D)
	k.cyl("plain", Vector3(x, y, z), 0.55, 0.06, 10, P.GOLD)
	for i in 6:
		var a: float = TAU * float(i) / 6.0
		k.ellipsoid("plain", Vector3(x + cos(a) * 0.5, y + 0.12, z + sin(a) * 0.5), Vector3(0.07, 0.1, 0.07), 5, 3, Color(1.0, 0.95, 0.75))
	k.layer = prev


# =========================================================================== interior
static func _interior(k: MapKit) -> void:
	# --- cocina: mesas de preparación, horno de leña, carros y alfombrillas
	k.zone = "kitchen"
	k.layer = "main"
	P.table(k, -13.0, -14.6, -7.0, -13.4, 0.85, "steel", P.STEEL)
	P.table(k, -12.5, -11.9, -9.0, -10.9, 0.85, "steel", P.STEEL)
	for kind in ["lettuce", "tomato", "ham", "bread", "plate", "pot"]:
		P.food(k, kind, k.rng.randf_range(-12.6, -7.4), 0.85, -14.0)
	for kind in ["plate", "bread", "tomato", "cheese"]:
		P.food(k, kind, k.rng.randf_range(-12.2, -9.3), 0.85, -11.4)
	P.table(k, -3.8, -14.4, -1.6, -13.6, 0.85, "steel", P.STEEL)
	P.table(k, -3.8, -12.6, -1.6, -11.8, 0.85, "steel", P.STEEL)
	P.food(k, "pot", -3.0, 0.85, -14.0)
	P.food(k, "plate", -2.4, 0.85, -12.2)
	P.table(k, -9.0, -7.6, -4.5, -6.4, 0.85, "steel", P.STEEL)
	for kind in ["pot", "plate", "lettuce", "bread"]:
		P.food(k, kind, k.rng.randf_range(-8.6, -4.9), 0.85, -7.0)
	P.table(k, -8.2, -3.4, -6.8, -2.6, 0.85, "steel", P.STEEL)
	P.table(k, -3.2, -3.4, -1.8, -2.6, 0.85, "steel", P.STEEL)
	P.food(k, "plate", -7.5, 0.85, -3.0)
	P.food(k, "bottle", -2.5, 0.85, -3.0)
	# horno de leña de ladrillo contra el muro este (deja libre el conducto R1 de z -14.4..-13.4)
	k.box("stone", Vector3(1.1, 0.5, -11.1), Vector3(1.4, 1.0, 1.8), Color(0.85, 0.5, 0.38), true, 0.0, 1.0)
	k.layer = "detail"
	k.ellipsoid("stone", Vector3(1.1, 1.3, -11.1), Vector3(0.65, 0.5, 0.85), 7, 3, Color(0.85, 0.5, 0.38))
	k.cyl("stone", Vector3(1.3, 3.0, -11.1), 0.25, 3.2, 6, Color(0.7, 0.42, 0.32))
	k.decal("plain", Vector3(0.39, 0.55, -11.1), Vector3.LEFT, Vector2(0.7, 0.5), Color(0.08, 0.05, 0.04))
	k.layer = "main"
	P.crate(k, 0.7, -9.9, 0.4, 0.0, Color(0.7, 0.55, 0.4))
	for mat_def in [[-12.2, -7.4, -18.9, -17.7], [-14.6, -12.2, -18.9, -17.9]]:
		rug(k, mat_def[0], mat_def[2], mat_def[1], mat_def[3], Color(0.22, 0.23, 0.26))
	frame(k, Vector3(1.79, 2.0, -3.5), Vector3.LEFT, Vector2(1.6, 0.9), Color(0.12, 0.3, 0.22))
	frame(k, Vector3(1.79, 2.0, -17.0), Vector3.LEFT, Vector2(0.9, 0.6), Color(0.7, 0.55, 0.3))
	for dx in [-12.4, -8.6]:
		potted_plant(k, dx, -1.0)

	# --- ala oeste: alfombra, plantas, cuadros, arañas de luces y batidoras
	k.zone = "kitchen"
	rug(k, -30.9, -6.6, -26.0, -2.8, BURGUNDY)
	rug(k, -27.4, -1.6, -23.6, -0.5, Color(0.2, 0.22, 0.28))
	for px in [-27.7, -23.3]:
		potted_plant(k, px, -1.0)
	chandelier(k, -28.2, -4.7)
	chandelier(k, -22.2, -4.7)
	for fz in [-18.0, -10.5, -7.5]:
		frame(k, Vector3(-20.41, 2.0, fz), Vector3.LEFT, Vector2(1.2, 0.8), Color(0.45 + k.rng.randf() * 0.3, 0.35, 0.25 + k.rng.randf() * 0.4))
	k.layer = "detail"
	for mx in [-27.5, -25.0]:
		k.box("plain", Vector3(mx, 1.0, -11.2), Vector3(0.35, 0.3, 0.35), Color(0.8, 0.15, 0.15), false)
		k.cyl("plain", Vector3(mx, 1.2, -11.2), 0.15, 0.1, 8, P.STEEL)
	k.layer = "main"
	P.shelf_unit(k, -26.5, -28.8, -24.5, -28.0, 2.0, 0.4)

	# --- pasillo de servicio: mesas y estanterías con ruedas, rótulos de seguridad y extintores
	k.zone = "kitchen"
	P.table(k, -3.0, -26.4, 0.0, -25.6, 0.85, "steel", P.STEEL)
	P.table(k, 0.8, -26.4, 2.8, -25.6, 0.85, "steel", P.STEEL)
	for kind in ["plate", "bottle", "bread", "plate", "pot"]:
		P.food(k, kind, k.rng.randf_range(-2.6, 2.4), 0.85, -26.0)
	P.shelf_unit(k, -19.5, -26.6, -16.5, -25.6, 1.8, 0.4)
	P.shelf_unit(k, -7.5, -26.6, -4.0, -25.6, 1.8, 0.4)
	stripes(k, -12.6, -30.0, -11.4, -28.4, 6, false)
	k.zone = "storage"
	P.shelf_unit(k, 14.0, -26.6, 17.0, -25.6, 1.8, 0.4)
	stripes(k, 5.2, -22.0, 5.8, -20.6, 3, false)
	for ex in [-18.0, -6.0, 6.0, 18.0]:
		k.zone = "kitchen" if ex < 2.0 else "storage"
		k.layer = "detail"
		k.box("plain", Vector3(ex, 1.2, -20.5), Vector3(0.22, 0.5, 0.16), Color(0.85, 0.1, 0.1), false)
		k.decal("plain", Vector3(ex, 1.3, -20.585), Vector3(0, 0, -1), Vector2(0.1, 0.18), Color(0.95, 0.95, 0.9))
		k.layer = "main"

	# --- ala este: cata de vinos con mesas, alfombra, arañas y cuadros
	k.zone = "storage"
	rug(k, 21.0, -13.2, 31.0, -9.8, BURGUNDY)
	P.terrace_set(k, 25.0, -11.5)
	P.terrace_set(k, 28.5, -11.5)
	chandelier(k, 25.0, -11.5)
	chandelier(k, 28.5, -11.5)
	for fz in [-20.0, -4.0]:
		frame(k, Vector3(31.99, 2.0, fz), Vector3.LEFT, Vector2(1.2, 0.8), Color(0.5, 0.3 + k.rng.randf() * 0.3, 0.3))
	P.barrel(k, 31.3, -3.0)
	P.barrel(k, 31.3, -4.0)
	for dx in [23.6, 27.4]:
		potted_plant(k, dx, -1.0)
	for dx in [8.6, 13.4]:
		potted_plant(k, dx, -1.0)


# =========================================================================== jardín
static func _garden(k: MapKit) -> void:
	k.zone = "garden"
	k.layer = "main"
	var cols: Array = [Color(0.95, 0.92, 0.85), Color(0.75, 0.2, 0.2), Color(0.2, 0.45, 0.7)]
	var sets: Array = [Vector2(-13.5, 3.2), Vector2(-6.5, 3.2), Vector2(1.0, 3.2), Vector2(-13.5, 6.0), Vector2(-6.5, 6.0), Vector2(1.0, 6.0), Vector2(-30.0, 3.5), Vector2(-22.0, 3.5), Vector2(-30.0, 6.0), Vector2(-22.0, 6.0), Vector2(22.0, 3.5), Vector2(29.5, 3.5)]
	for i in sets.size():
		parasol(k, sets[i].x, sets[i].y, cols[i % 3])
	# más mesas en las terrazas
	for s in [Vector2(9.0, 3.2), Vector2(16.0, 3.2), Vector2(-26.0, 6.0)]:
		if _free(k, s.x, s.y, 1.4):
			P.terrace_set(k, s.x, s.y)
			parasol(k, s.x, s.y, cols[int(absf(s.x)) % 3])
	# guirnaldas entre farolas
	string_lights(k, Vector3(-12.3, 2.6, 9.2), Vector3(-8.7, 2.6, 9.2))
	string_lights(k, Vector3(-25.5, 2.6, 9.0), Vector3(-25.5, 2.6, 13.5))
	string_lights(k, Vector3(25.5, 2.6, 9.0), Vector3(25.5, 2.6, 13.5))
	string_lights(k, Vector3(-1.0, 3.0, 28.8), Vector3(1.0, 3.0, 28.8))
	string_lights(k, Vector3(-28.0, 2.6, 1.5), Vector3(-22.0, 3.2, 3.5))
	string_lights(k, Vector3(28.0, 2.6, 1.5), Vector3(22.0, 3.2, 3.5))
	# reparto automático sobre el césped: solo donde hay hueco y fuera de caminos y accesos
	var reserved: Array = [
		[-32.0, 0.2, 32.0, 8.5], [-12.5, 8.0, -8.5, 15.0], [-32.0, 11.8, 32.0, 15.2], [8.5, 0.2, 13.5, 12.5], [-2.0, 15.0, 2.0, 30.0],
		[-16.5, 16.0, -7.0, 19.0], [0.5, 23.0, 10.0, 26.0], [17.0, 12.8, 25.5, 15.5], [10.5, 20.5, 21.5, 28.5], [-5.0, -0.5, 5.0, 0.0],
		[21.0, 27.0, 32.0, 30.0], [-29.0, 15.5, -20.5, 24.0], [-4.5, 9.0, 4.5, 18.5], [-1.5, 0.0, 1.5, 30.0],
	]
	var counts: Dictionary = {"bed": 0, "bush": 0, "tree": 0, "bench": 0, "statue": 0}
	var caps: Dictionary = {"bed": 14, "bush": 14, "tree": 7, "bench": 9, "statue": 3}
	var radius: Dictionary = {"bed": 1.7, "bush": 1.0, "tree": 1.6, "bench": 1.3, "statue": 1.4}
	var kinds: Array = ["bed"]
	for attempt in 1500:
		if attempt == 600:
			kinds = ["bush", "bush", "tree", "bench", "bench", "statue"]
		var x: float = k.rng.randf_range(-30.5, 30.5)
		var z: float = k.rng.randf_range(9.0, 29.0)
		var kind: String = kinds[k.rng.randi() % kinds.size()]
		if counts[kind] >= caps[kind] or _in_rects(reserved, x, z):
			continue
		if not _free(k, x, z, radius[kind]):
			continue
		match kind:
			"bed":
				flower_bed(k, x, z, 2.4, 1.3)
			"bush":
				P.bush(k, x, z, 0.55 + k.rng.randf() * 0.35)
			"tree":
				P.tree(k, x, z, 3.3 + k.rng.randf() * 0.6, 1.6 + k.rng.randf() * 0.4)
			"bench":
				bench(k, x, z, k.rng.randf() < 0.5)
			"statue":
				statue(k, x, z)
		counts[kind] += 1


static func build(k: MapKit) -> void:
	_interior(k)
	_garden(k)

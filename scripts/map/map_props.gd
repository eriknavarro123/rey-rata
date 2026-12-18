extends RefCounted
## Librería de piezas del mapa. Cada pieza genera malla (fusionada por el kit) y colisiones de cajas simples.
## Alturas clave del juego: suelo 0 · nivel 1 = 0.85 (encimeras/mesas) · 1.7 · 2.55 · 3.4 (ruta superior).
## Rata 0.4 · Gato 0.8 · Dueño 1.8. Los conductos para ratas tienen 0.6 de luz libre.

const MapKit = preload("res://scripts/map/map_kit.gd")

const W := Color(1, 1, 1)
const STEEL := Color(0.96, 0.98, 1.0)
const STEEL_D := Color(0.3, 0.32, 0.36)
const GOLD := Color(1.0, 0.78, 0.32)
const CREAM := Color(0.97, 0.94, 0.86)
const WALNUT := Color(0.66, 0.5, 0.4)
const PINE := Color(1.0, 0.92, 0.78)
const LEAF := Color(0.34, 0.6, 0.28)
const STONE_T := Color(0.95, 0.92, 0.86)
const CARD := Color(0.78, 0.62, 0.42)


# =========================================================================== estructura
static func _wpos(along_x: bool, along: float, fixed: float, y: float) -> Vector3:
	return Vector3(along, y, fixed) if along_x else Vector3(fixed, y, along)


static func _wsize(along_x: bool, length: float, hy: float, thick: float) -> Vector3:
	return Vector3(length, hy, thick) if along_x else Vector3(thick, hy, length)


## Muro recto a->b con huecos. openings: [desde, hasta, y_bajo, y_alto, tipo]; tipo "" libre, "glass" cristal, "gate" reja.
## sk: za/zb (zona lado A=norte/oeste, lado B=sur/este), a_lo,a_hi,b_lo,b_hi = [material, color, uvs], band.
static func wall(k: MapKit, a: Vector2, b: Vector2, h: float, thick: float, openings: Array, sk: Dictionary) -> void:
	var along_x: bool = is_equal_approx(a.y, b.y)
	var s0: float = minf(a.x, b.x) if along_x else minf(a.y, b.y)
	var s1: float = maxf(a.x, b.x) if along_x else maxf(a.y, b.y)
	var f: float = a.y if along_x else a.x
	var ops: Array = openings.duplicate()
	ops.sort_custom(func(p, q): return p[0] < q[0])
	var pieces: Array = []
	var thr: Array = []
	var cur: float = s0
	for o in ops:
		if o[0] > cur:
			pieces.append([cur, o[0], 0.0, h, ""])
		if o[2] > 0.001:
			pieces.append([o[0], o[1], 0.0, o[2], ""])
		else:
			thr.append([o[0], o[1]])
		if o[3] < h - 0.001:
			pieces.append([o[0], o[1], o[3], h, ""])
		var kind: String = o[4] if o.size() > 4 else ""
		if kind != "":
			pieces.append([o[0], o[1], o[2], o[3], kind])
		cur = o[1]
	if cur < s1:
		pieces.append([cur, s1, 0.0, h, ""])
	var band: float = sk.get("band", 2.0)
	for p in pieces:
		var sa: float = p[0]
		var sb: float = p[1]
		var y0: float = p[2]
		var y1: float = p[3]
		var kind: String = p[4]
		var mid: float = (sa + sb) * 0.5
		var ln: float = sb - sa
		k.zone = sk["za"]
		if kind != "":
			var gm: String = "glass" if kind == "glass" else "steel"
			var gc: Color = W if kind == "glass" else STEEL_D
			k.box(gm, _wpos(along_x, mid, f, (y0 + y1) * 0.5), _wsize(along_x, ln, y1 - y0, 0.08), gc, true)
			continue
		k.cbox(_wpos(along_x, mid, f, (y0 + y1) * 0.5), _wsize(along_x, ln, y1 - y0, thick))
		for side in 2:
			k.zone = sk["za"] if side == 0 else sk["zb"]
			var off: float = (-1.0 if side == 0 else 1.0) * thick * 0.25
			var lo: Array = sk["a_lo"] if side == 0 else sk["b_lo"]
			var hi: Array = sk["a_hi"] if side == 0 else sk["b_hi"]
			var skip: int = 0
			if along_x:
				skip = 16 if side == 0 else 32
			else:
				skip = 1 if side == 0 else 2
			var ya: float = y0
			var yb: float = minf(y1, band)
			if yb > ya + 0.001:
				k.box(lo[0], _wpos(along_x, mid, f + off, (ya + yb) * 0.5), _wsize(along_x, ln, yb - ya, thick * 0.5), lo[1], false, 1.5, lo[2], Basis.IDENTITY, skip)
			ya = maxf(y0, band)
			yb = y1
			if yb > ya + 0.001:
				k.box(hi[0], _wpos(along_x, mid, f + off, (ya + yb) * 0.5), _wsize(along_x, ln, yb - ya, thick * 0.5), hi[1], false, 1.5, hi[2], Basis.IDENTITY, skip)
	k.zone = sk["za"]
	for t in thr:
		if along_x:
			k.plane("stone", t[0], f - thick * 0.5, t[1], f + thick * 0.5, 0.004, STONE_T, 1.0)
		else:
			k.plane("stone", f - thick * 0.5, t[0], f + thick * 0.5, t[1], 0.004, STONE_T, 1.0)


static func floor_zone(k: MapKit, x1: float, z1: float, x2: float, z2: float, mat: String, col: Color, uvs: float = 1.0, cell: float = 1.0) -> void:
	k.plane(mat, x1, z1, x2, z2, 0.0, col, uvs, cell)


static func ceiling_zone(k: MapKit, x1: float, z1: float, x2: float, z2: float, y: float) -> void:
	k.layer = "ceiling"
	k.box("plain", Vector3((x1 + x2) * 0.5, y + 0.1, (z1 + z2) * 0.5), Vector3(x2 - x1, 0.2, z2 - z1), CREAM, true, 3.0)
	k.layer = "main"


# =========================================================================== rutas verticales
## Plataforma (cubierta de estantería) con la cara superior a la altura y.
static func deck(k: MapKit, x1: float, z1: float, x2: float, z2: float, y: float, mat: String = "wood", col: Color = PINE, posts: bool = true) -> void:
	var c := Vector3((x1 + x2) * 0.5, y - 0.06, (z1 + z2) * 0.5)
	k.box(mat, c, Vector3(x2 - x1, 0.12, z2 - z1), col, true, 0.0, 1.0)
	if posts and y > 0.3:
		for px in [x1 + 0.06, x2 - 0.06]:
			for pz in [z1 + 0.06, z2 - 0.06]:
				k.box("steel", Vector3(px, (y - 0.12) * 0.5, pz), Vector3(0.1, y - 0.12, 0.1), STEEL_D, true)


## Rampa cuya cara superior va del punto a al punto b (3D).
static func ramp(k: MapKit, a: Vector3, b: Vector3, width: float, thick: float = 0.1, mat: String = "wood", col: Color = PINE) -> void:
	var t: Vector3 = (b - a).normalized()
	var dh := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	var bz: Vector3 = dh.cross(Vector3.UP).normalized()
	var by: Vector3 = bz.cross(t).normalized()
	var c: Vector3 = (a + b) * 0.5 - by * (thick * 0.5)
	k.box(mat, c, Vector3(a.distance_to(b), thick, width), col, true, 0.0, 1.0, Basis(t, by, bz))


## Escalera de rampas y descansillos (pendiente ~28°). p: punto de arranque (altura inicial), d: dirección en el plano.
## Devuelve el punto final (donde empieza la siguiente plataforma).
static func stair_run(k: MapKit, p: Vector3, d: Vector2, width: float, y_end: float, rise: float = 0.85, plat: float = 1.2, run: float = 1.6, mat: String = "wood", col: Color = PINE) -> Vector3:
	var dir := Vector3(d.x, 0.0, d.y).normalized()
	var sg: float = signf(y_end - p.y)
	var n: int = roundi(absf(y_end - p.y) / rise)
	var cur := Vector3(p.x, 0.0, p.z)
	var y: float = p.y
	for i in n:
		var y2: float = y + sg * rise
		ramp(k, cur + Vector3(0, y, 0), cur + dir * run + Vector3(0, y2, 0), width, 0.1, mat, col)
		cur += dir * run
		y = y2
		if i < n - 1:
			var e: Vector3 = cur + dir * plat
			var hw: float = width * 0.5
			var x1: float = minf(cur.x, e.x) - (hw if absf(dir.x) < 0.5 else 0.0)
			var x2: float = maxf(cur.x, e.x) + (hw if absf(dir.x) < 0.5 else 0.0)
			var z1: float = minf(cur.z, e.z) - (hw if absf(dir.z) < 0.5 else 0.0)
			var z2: float = maxf(cur.z, e.z) + (hw if absf(dir.z) < 0.5 else 0.0)
			deck(k, x1, z1, x2, z2, y, mat, col, true)
			cur = e
	return Vector3(cur.x, y, cur.z)


## Conducto hueco para ratas (luz libre 0.6). a->b sobre un eje; a.y es la superficie de paso.
static func tunnel(k: MapKit, a: Vector3, b: Vector3, width: float = 0.9, clear: float = 0.6, mat: String = "steel", col: Color = STEEL, floor_slab: bool = true) -> void:
	var along_x: bool = is_equal_approx(a.z, b.z)
	var ln: float = absf(b.x - a.x) if along_x else absf(b.z - a.z)
	var mid: Vector3 = (a + b) * 0.5
	var t: float = 0.1
	var side: Vector3 = Vector3(0, 0, 1) if along_x else Vector3(1, 0, 0)
	var sz_f: Vector3 = Vector3(ln, t, width + 2.0 * t) if along_x else Vector3(width + 2.0 * t, t, ln)
	if floor_slab:
		k.box(mat, mid + Vector3(0, -t * 0.5, 0), sz_f, col, true)
	var sz_s: Vector3 = Vector3(ln, clear + t, t) if along_x else Vector3(t, clear + t, ln)
	for sg in [-1.0, 1.0]:
		k.box(mat, mid + side * (sg * (width * 0.5 + t * 0.5)) + Vector3(0, (clear + t) * 0.5, 0), sz_s, col, true)
	k.box(mat, mid + Vector3(0, clear + t * 0.5, 0), sz_f, col, true)


# =========================================================================== cocina
static func _front(face: String) -> Array:
	match face:
		"+z":
			return [Vector3(0, 0, 1), true]
		"-z":
			return [Vector3(0, 0, -1), true]
		"+x":
			return [Vector3(1, 0, 0), false]
		_:
			return [Vector3(-1, 0, 0), false]


## Paneles de cajón/puerta en la cara frontal (capa de detalle).
static func drawers(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float, face: String, seg: float = 0.6, panel: Color = Color(0.86, 0.88, 0.92), y_lo: float = 0.1, y_hi: float = 0.1) -> void:
	var fr: Array = _front(face)
	var n: Vector3 = fr[0]
	var along_x: bool = fr[1]
	var len: float = (x2 - x1) if along_x else (z2 - z1)
	var cnt: int = maxi(1, roundi(len / seg))
	var sl: float = len / float(cnt)
	var fixed: float
	if face == "+z":
		fixed = z2 + 0.006
	elif face == "-z":
		fixed = z1 - 0.006
	elif face == "+x":
		fixed = x2 + 0.006
	else:
		fixed = x1 - 0.006
	var prev: String = k.layer
	k.layer = "detail"
	for i in cnt:
		var a: float = (x1 if along_x else z1) + sl * (float(i) + 0.5)
		var pc: Vector3 = _wpos(along_x, a, fixed, (h - y_hi + y_lo) * 0.5)
		k.decal("plain", pc, n, Vector2(sl - 0.06, h - y_hi - y_lo), panel)
		var hc: Vector3 = _wpos(along_x, a, fixed + 0.004 * (n.x + n.z), h - y_hi - 0.1)
		k.decal("plain", hc, n, Vector2(minf(0.3, sl * 0.5), 0.025), GOLD)
	k.layer = prev


static func counter(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.85, top_mat: String = "steel", top_col: Color = STEEL, face: String = "+z", with_drawers: bool = true) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.cbox(Vector3(cx, h * 0.5, cz), Vector3(x2 - x1, h, z2 - z1))
	k.box("steel", Vector3(cx, (h - 0.06) * 0.5, cz), Vector3(x2 - x1, h - 0.06, z2 - z1), Color(0.88, 0.9, 0.94), false)
	k.box(top_mat, Vector3(cx, h - 0.03, cz), Vector3(x2 - x1 + 0.04, 0.06, z2 - z1 + 0.04), top_col, false)
	if with_drawers:
		drawers(k, x1, z1, x2, z2, h, face)


static func table(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.85, top_mat: String = "steel", top_col: Color = STEEL, leg_col: Color = STEEL_D, pedestal: bool = false) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.box(top_mat, Vector3(cx, h - 0.04, cz), Vector3(x2 - x1, 0.08, z2 - z1), top_col, true, 0.0, 1.0)
	if pedestal:
		k.box("steel", Vector3(cx, (h - 0.08) * 0.5, cz), Vector3(0.22, h - 0.08, 0.22), leg_col, true)
		k.box("steel", Vector3(cx, 0.03, cz), Vector3(0.6, 0.06, 0.6), leg_col, true)
		return
	var xs: Array = [x1 + 0.07, x2 - 0.07]
	var zs: Array = [z1 + 0.07, z2 - 0.07]
	if (x2 - x1) > 3.2:
		xs.append(cx)
	for px in xs:
		for pz in zs:
			k.box("steel", Vector3(px, (h - 0.08) * 0.5, pz), Vector3(0.07, h - 0.08, 0.07), leg_col, true)


static func fridge(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 2.1, face: String = "+z") -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.box("steel", Vector3(cx, h * 0.5, cz), Vector3(x2 - x1, h, z2 - z1), STEEL, true, 0.0, 1.0)
	var fr: Array = _front(face)
	var n: Vector3 = fr[0]
	var along_x: bool = fr[1]
	var fixed: float = z2 + 0.006 if face == "+z" else (z1 - 0.006 if face == "-z" else (x2 + 0.006 if face == "+x" else x1 - 0.006))
	var a: float = cx if along_x else cz
	var prev: String = k.layer
	k.layer = "detail"
	k.decal("plain", _wpos(along_x, a, fixed, h * 0.5), n, Vector2(2.0 * 0.5 * ((x2 - x1) if along_x else (z2 - z1)) - 0.08, h - 0.2), Color(0.8, 0.83, 0.88))
	k.decal("plain", _wpos(along_x, a, fixed, h * 0.62), n, Vector2((x2 - x1) if along_x else (z2 - z1), 0.02), Color(0.35, 0.37, 0.4))
	k.decal("plain", _wpos(along_x, a - 0.38 * (1.0 if along_x else -1.0), fixed, h * 0.78), n, Vector2(0.04, 0.5), GOLD)
	k.decal("plain", _wpos(along_x, a - 0.38 * (1.0 if along_x else -1.0), fixed, h * 0.35), n, Vector2(0.04, 0.5), GOLD)
	k.layer = prev


static func stove(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.85, face: String = "+z") -> void:
	counter(k, x1, z1, x2, z2, h, "steel", Color(0.55, 0.57, 0.6), face, false)
	var prev: String = k.layer
	k.layer = "detail"
	var w: float = x2 - x1
	var cx: float = (x1 + x2) * 0.5
	var bx: int = maxi(1, int(w / 0.62))
	for i in bx:
		var px: float = x1 + w * (float(i) + 0.5) / float(bx)
		for row in 2:
			var pz: float = lerpf(z1, z2, 0.3 + 0.4 * float(row))
			k.cyl("plain", Vector3(px, h + 0.015, pz), 0.15, 0.03, 8, Color(0.12, 0.12, 0.13))
			k.cyl("plain", Vector3(px, h + 0.032, pz), 0.07, 0.012, 8, Color(0.4, 0.4, 0.42))
	# puertas de horno con ventana
	var no: int = maxi(1, int(w / 1.2))
	for i in no:
		var px2: float = x1 + w * (float(i) + 0.5) / float(no)
		k.decal("plain", Vector3(px2, h * 0.5, z2 + 0.006), Vector3(0, 0, 1), Vector2(w / float(no) - 0.1, h - 0.2), Color(0.78, 0.8, 0.84))
		k.decal("plain", Vector3(px2, h * 0.5 - 0.02, z2 + 0.01), Vector3(0, 0, 1), Vector2(w / float(no) - 0.35, h * 0.4), Color(0.1, 0.1, 0.12))
		k.decal("plain", Vector3(px2, h - 0.17, z2 + 0.012), Vector3(0, 0, 1), Vector2(w / float(no) - 0.3, 0.03), GOLD)
	k.layer = prev


static func hood(k: MapKit, x1: float, z1: float, x2: float, z2: float, y0: float = 2.4, y1: float = 3.0) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.box("steel", Vector3(cx, (y0 + y1) * 0.5, cz), Vector3(x2 - x1, y1 - y0, z2 - z1), STEEL, true)
	k.box("steel", Vector3(cx, (y1 + 5.0) * 0.5, minf(z1 + 0.5, cz)), Vector3(0.8, 5.0 - y1, 0.8), Color(0.85, 0.88, 0.92), true)


static func sink(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.85, face: String = "+z") -> void:
	counter(k, x1, z1, x2, z2, h, "steel", STEEL, face, true)
	var prev: String = k.layer
	k.layer = "detail"
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	var w: float = x2 - x1
	var nb: int = maxi(1, int(w / 1.1))
	for i in nb:
		var px: float = x1 + w * (float(i) + 0.5) / float(nb)
		k.decal("plain", Vector3(px, h + 0.004, cz), Vector3.UP, Vector2(minf(0.8, w / float(nb) - 0.2), (z2 - z1) * 0.6), Color(0.35, 0.37, 0.4))
	k.cyl("plain", Vector3(cx, h + 0.17, z1 + 0.12), 0.02, 0.34, 6, GOLD)
	k.box("plain", Vector3(cx, h + 0.32, z1 + 0.22), Vector3(0.03, 0.03, 0.2), GOLD, false)
	k.layer = prev


# =========================================================================== almacén
static func crate(k: MapKit, x: float, z: float, size: float = 0.6, y0: float = 0.0, col: Color = PINE) -> void:
	k.box("wood", Vector3(x, y0 + size * 0.5, z), Vector3(size, size, size), col, true, 0.0, 1.0)


static func barrel(k: MapKit, x: float, z: float, r: float = 0.36, h: float = 0.95, col: Color = Color(0.72, 0.5, 0.36)) -> void:
	k.cyl("wood", Vector3(x, h * 0.5, z), r, h, 8, col, true)
	k.cyl("plain", Vector3(x, h * 0.2, z), r + 0.012, 0.05, 8, STEEL_D)
	k.cyl("plain", Vector3(x, h * 0.8, z), r + 0.012, 0.05, 8, STEEL_D)


static func sack(k: MapKit, x: float, z: float, y0: float = 0.0, col: Color = Color(0.93, 0.88, 0.76)) -> void:
	k.ellipsoid("plain", Vector3(x, y0 + 0.27, z), Vector3(0.34, 0.27, 0.25), 7, 4, col, true)
	k.box("plain", Vector3(x, y0 + 0.55, z), Vector3(0.12, 0.05, 0.08), col.darkened(0.15), false)


static func pallet(k: MapKit, x1: float, z1: float, x2: float, z2: float) -> void:
	k.box("wood", Vector3((x1 + x2) * 0.5, 0.07, (z1 + z2) * 0.5), Vector3(x2 - x1, 0.14, z2 - z1), Color(0.9, 0.78, 0.6), true, 0.0, 1.0)


static func bin(k: MapKit, x: float, z: float, r: float = 0.4, h: float = 0.9) -> void:
	k.cyl("steel", Vector3(x, h * 0.5, z), r, h, 8, STEEL, true)
	k.cyl("plain", Vector3(x, h + 0.04, z), r + 0.03, 0.08, 8, STEEL_D)


## Estantería metálica con hueco inferior (escondite). Colisión: bloque sólido desde `lift` hasta `h`.
static func shelf_unit(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 2.6, lift: float = 0.5, goods: bool = true) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.cbox(Vector3(cx, (lift + h) * 0.5, cz), Vector3(x2 - x1, h - lift, z2 - z1))
	for px in [x1 + 0.04, x2 - 0.04]:
		for pz in [z1 + 0.04, z2 - 0.04]:
			k.box("steel", Vector3(px, h * 0.5, pz), Vector3(0.07, h, 0.07), STEEL_D, false)
	for i in 4:
		var y: float = lift + float(i) * (h - lift) / 3.0
		if i == 3:
			y = h - 0.025
		k.box("wood", Vector3(cx, y, cz), Vector3(x2 - x1, 0.05, z2 - z1), PINE, false)
		if goods and i < 3:
			_goods(k, x1, z1, x2, z2, y + 0.025, (h - lift) / 3.0 - 0.08)


static func _goods(k: MapKit, x1: float, z1: float, x2: float, z2: float, y: float, maxh: float) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	var along_x: bool = (x2 - x1) >= (z2 - z1)
	var ln: float = (x2 - x1) if along_x else (z2 - z1)
	var n: int = maxi(2, int(ln / 0.55))
	for i in n:
		var t: float = (float(i) + 0.5) / float(n)
		var px: float = lerpf(x1, x2, t) if along_x else (x1 + x2) * 0.5
		var pz: float = (z1 + z2) * 0.5 if along_x else lerpf(z1, z2, t)
		var kind: int = k.rng.randi_range(0, 3)
		var hh: float = minf(maxh, k.rng.randf_range(0.2, 0.45))
		match kind:
			0:
				k.box("plain", Vector3(px, y + hh * 0.5, pz), Vector3(0.4, hh, 0.4), CARD.lerp(Color(1, 1, 1), k.rng.randf() * 0.3), false)
			1:
				k.cyl("plain", Vector3(px, y + hh * 0.5, pz), 0.14, hh, 6, Color(0.8 + k.rng.randf() * 0.2, 0.35 + k.rng.randf() * 0.4, 0.25))
			2:
				k.box("plain", Vector3(px, y + hh * 0.35, pz), Vector3(0.38, hh * 0.7, 0.34), Color(0.92, 0.88, 0.76), false)
			_:
				k.cyl("plain", Vector3(px, y + hh * 0.5, pz), 0.07, hh, 6, Color(0.2, 0.45 + k.rng.randf() * 0.3, 0.3))
	k.layer = prev


# =========================================================================== decoración (detalle / morralla)
static func food(k: MapKit, kind: String, x: float, y: float, z: float) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	match kind:
		"plate":
			k.cyl("plain", Vector3(x, y + 0.01, z), 0.14, 0.02, 8, Color(0.97, 0.97, 0.95))
		"bread":
			k.ellipsoid("plain", Vector3(x, y + 0.07, z), Vector3(0.2, 0.08, 0.1), 6, 3, Color(0.85, 0.6, 0.32))
		"tomato":
			k.ellipsoid("plain", Vector3(x, y + 0.06, z), Vector3(0.06, 0.055, 0.06), 6, 3, Color(0.9, 0.2, 0.15))
		"lettuce":
			k.ellipsoid("plain", Vector3(x, y + 0.08, z), Vector3(0.12, 0.08, 0.12), 6, 3, Color(0.5, 0.78, 0.3))
		"ham":
			k.box("plain", Vector3(x, y + 0.05, z), Vector3(0.2, 0.1, 0.12), Color(0.95, 0.6, 0.6), false)
		"cheese":
			k.box("plain", Vector3(x, y + 0.04, z), Vector3(0.15, 0.08, 0.12), Color(1.0, 0.85, 0.3), false)
		"bottle":
			k.cyl("plain", Vector3(x, y + 0.15, z), 0.04, 0.3, 6, Color(0.2, 0.45, 0.3))
		"pot":
			k.cyl("steel", Vector3(x, y + 0.12, z), 0.16, 0.24, 8, Color(0.55, 0.57, 0.6))
			k.box("plain", Vector3(x + 0.2, y + 0.2, z), Vector3(0.14, 0.025, 0.04), STEEL_D, false)
		"glass":
			k.cyl("glass", Vector3(x, y + 0.07, z), 0.035, 0.14, 6, W)
	k.layer = prev


static func crumbs(k: MapKit, x1: float, z1: float, x2: float, z2: float, y: float, n: int) -> void:
	var prev: String = k.layer
	k.layer = "clutter"
	for i in n:
		var s: float = k.rng.randf_range(0.02, 0.05)
		var c: Color = Color(0.88, 0.72, 0.46).darkened(k.rng.randf() * 0.25)
		k.box("plain", Vector3(k.rng.randf_range(x1, x2), y + 0.008, k.rng.randf_range(z1, z2)), Vector3(s, 0.015, s * 0.8), c, false)
	k.layer = prev


static func trash(k: MapKit, x: float, z: float) -> void:
	var prev: String = k.layer
	k.layer = "clutter"
	k.ellipsoid("plain", Vector3(x, 0.22, z), Vector3(0.3, 0.22, 0.26), 6, 3, Color(0.13, 0.14, 0.16))
	k.box("plain", Vector3(x + 0.45, 0.01, z + 0.1), Vector3(0.18, 0.02, 0.12), Color(0.9, 0.9, 0.85), false)
	k.layer = prev


static func flowers(k: MapKit, x1: float, z1: float, x2: float, z2: float, n: int) -> void:
	var prev: String = k.layer
	k.layer = "clutter"
	var cols: Array = [Color(1, 0.95, 0.5), Color(1, 0.6, 0.75), Color(0.95, 0.95, 1), Color(0.75, 0.55, 0.95)]
	for i in n:
		var p := Vector3(k.rng.randf_range(x1, x2), 0.0, k.rng.randf_range(z1, z2))
		k.box("plain", p + Vector3(0, 0.07, 0), Vector3(0.015, 0.14, 0.015), Color(0.3, 0.6, 0.25), false)
		k.box("plain", p + Vector3(0, 0.15, 0), Vector3(0.07, 0.05, 0.07), cols[k.rng.randi() % 4], false)
	k.layer = prev


static func lamp_shade(k: MapKit, x: float, z: float, y: float = 4.5, col: Color = Color(1.0, 0.97, 0.88)) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	k.cyl("plain", Vector3(x, y + 0.2, z), 0.015, 0.4, 4, STEEL_D)
	k.cyl("plain", Vector3(x, y - 0.1, z), 0.28, 0.2, 8, col)
	k.layer = prev


# =========================================================================== jardín
static func hedge(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 1.6, tunnels: Array = [], tint: Color = LEAF) -> void:
	var along_x: bool = (x2 - x1) >= (z2 - z1)
	var s0: float = x1 if along_x else z1
	var s1: float = x2 if along_x else z2
	var f: float = (z1 + z2) * 0.5 if along_x else (x1 + x2) * 0.5
	var thick: float = (z2 - z1) if along_x else (x2 - x1)
	var ts: Array = tunnels.duplicate()
	ts.sort()
	var spans: Array = []
	var cur: float = s0
	for t in ts:
		spans.append([cur, t - 0.5, 0.0, h])
		spans.append([t - 0.5, t + 0.5, 0.6, h])
		cur = t + 0.5
	spans.append([cur, s1, 0.0, h])
	for sp in spans:
		if sp[1] - sp[0] < 0.05:
			continue
		var mid: float = (sp[0] + sp[1]) * 0.5
		var c: Vector3 = _wpos(along_x, mid, f, (sp[2] + sp[3]) * 0.5)
		var sz: Vector3 = _wsize(along_x, sp[1] - sp[0], sp[3] - sp[2], thick)
		var tc: Color = tint.lerp(Color(0.2, 0.5, 0.22), k.rng.randf() * 0.4)
		k.box("plain", c, sz, tc, true, 0.0, 1.0)
		var nb: int = int((sp[1] - sp[0]) / 1.4)
		for i in nb:
			var bt: float = sp[0] + (float(i) + 0.5) * (sp[1] - sp[0]) / float(nb)
			var prev: String = k.layer
			k.layer = "detail"
			k.ellipsoid("plain", _wpos(along_x, bt, f, h), Vector3(0.7, 0.3, thick * 0.6) if along_x else Vector3(thick * 0.6, 0.3, 0.7), 6, 3, tc.lightened(0.1))
			k.layer = prev


static func tree(k: MapKit, x: float, z: float, h: float = 3.4, cr: float = 1.8, tint: Color = Color(0.3, 0.58, 0.28)) -> void:
	k.cyl("wood", Vector3(x, h * 0.5, z), 0.22, h, 6, Color(0.62, 0.5, 0.42), true)
	k.ellipsoid("plain", Vector3(x, h + 0.4, z), Vector3(cr, cr * 0.75, cr), 7, 4, tint)
	k.ellipsoid("plain", Vector3(x + cr * 0.55, h + 0.1, z + cr * 0.2), Vector3(cr * 0.6, cr * 0.5, cr * 0.6), 6, 3, tint.darkened(0.1))
	k.ellipsoid("plain", Vector3(x - cr * 0.5, h + 0.2, z - cr * 0.3), Vector3(cr * 0.55, cr * 0.5, cr * 0.55), 6, 3, tint.lightened(0.08))


static func bush(k: MapKit, x: float, z: float, r: float = 0.8, tint: Color = LEAF) -> void:
	k.ellipsoid("plain", Vector3(x, r * 0.55, z), Vector3(r, r * 0.65, r), 7, 4, tint.lerp(Color(0.2, 0.45, 0.2), k.rng.randf() * 0.4), true)


static func planter(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.6) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.box("stone", Vector3(cx, h * 0.5, cz), Vector3(x2 - x1, h, z2 - z1), STONE_T, true, 0.0, 1.0)
	k.ellipsoid("plain", Vector3(cx, h + 0.15, cz), Vector3((x2 - x1) * 0.42, 0.3, (z2 - z1) * 0.42), 6, 3, Color(0.3, 0.6, 0.3))
	k.layer = "clutter"
	for i in 3:
		k.box("plain", Vector3(cx + k.rng.randf_range(-0.3, 0.3) * (x2 - x1), h + 0.38, cz + k.rng.randf_range(-0.3, 0.3) * (z2 - z1)), Vector3(0.08, 0.08, 0.08), [Color(1, 0.6, 0.75), Color(1, 0.95, 0.5), Color(1, 0.4, 0.4)][i], false)
	k.layer = "main"


static func lowwall(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 0.85) -> void:
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	k.box("stone", Vector3(cx, (h - 0.06) * 0.5, cz), Vector3(x2 - x1, h - 0.06, z2 - z1), STONE_T, false, 0.0, 1.0)
	k.box("marble", Vector3(cx, h - 0.03, cz), Vector3(x2 - x1 + 0.06, 0.06, z2 - z1 + 0.06), W, false)
	k.cbox(Vector3(cx, h * 0.5, cz), Vector3(x2 - x1, h, z2 - z1))


static func lamp_post(k: MapKit, x: float, z: float, h: float = 2.5) -> void:
	k.cyl("plain", Vector3(x, h * 0.5, z), 0.06, h, 6, GOLD, true)
	k.cyl("plain", Vector3(x, 0.08, z), 0.16, 0.16, 6, STEEL_D)
	k.ellipsoid("plain", Vector3(x, h + 0.15, z), Vector3(0.2, 0.22, 0.2), 6, 3, Color(1.0, 0.95, 0.75))
	k.add_light(Vector3(x, h + 0.2, z), Color(1.0, 0.88, 0.62), 0.75, 7.0)


static func fountain(k: MapKit, cx: float, cz: float, radius: float = 3.0) -> void:
	var a: float = radius * cos(PI / 8.0)
	var t: float = 0.5
	var seg_len: float = 2.0 * a * tan(PI / 8.0) + t * 0.6
	k.cyl("stone", Vector3(cx, 0.01, cz), radius + 1.4, 0.02, 16, STONE_T)
	for i in 8:
		var th: float = TAU * float(i) / 8.0
		var d := Vector3(cos(th), 0.0, sin(th))
		var bx := Vector3(-sin(th), 0.0, cos(th))
		var bz: Vector3 = bx.cross(Vector3.UP)
		k.box("marble", Vector3(cx, 0.425, cz) + d * (a - t * 0.5), Vector3(seg_len, 0.85, t), W, true, 0.0, 1.0, Basis(bx, Vector3.UP, bz))
	k.cbox(Vector3(cx, 0.35, cz), Vector3((a - t) * 1.7, 0.7, (a - t) * 1.7))
	k.cyl("water", Vector3(cx, 0.69, cz), a - t, 0.03, 12, W)
	k.box("marble", Vector3(cx, 0.7 + 0.55, cz), Vector3(1.0, 1.1, 1.0), W, true, 0.0, 1.0)
	k.cyl("plain", Vector3(cx, 2.0, cz), 0.28, 0.9, 8, GOLD)
	k.ellipsoid("plain", Vector3(cx, 2.65, cz), Vector3(0.38, 0.38, 0.38), 7, 4, GOLD)
	k.cone("plain", Vector3(cx, 2.9, cz), 0.15, 0.5, 6, GOLD)
	for i in 4:
		var th2: float = TAU * float(i) / 4.0 + PI / 4.0
		k.cone("water", Vector3(cx + cos(th2) * 1.6, 0.7, cz + sin(th2) * 1.6), 0.1, 0.7, 5, Color(0.8, 0.95, 1.0))
	k.add_light(Vector3(cx, 2.2, cz), Color(0.9, 0.95, 1.0), 0.35, 6.0)


static func pergola(k: MapKit, x1: float, z1: float, x2: float, z2: float, h: float = 2.55) -> void:
	for px in [x1 + 0.15, x2 - 0.15]:
		for pz in [z1 + 0.15, z2 - 0.15]:
			k.box("wood", Vector3(px, (h - 0.2) * 0.5, pz), Vector3(0.3, h - 0.2, 0.3), WALNUT, true, 0.0, 1.0)
	var cx: float = (x1 + x2) * 0.5
	var cz: float = (z1 + z2) * 0.5
	for pz in [z1 + 0.25, z2 - 0.25]:
		k.box("wood", Vector3(cx, h - 0.1, pz), Vector3(x2 - x1, 0.2, 0.5), WALNUT, true, 0.0, 1.0)
	for px in [x1 + 0.25, x2 - 0.25]:
		k.box("wood", Vector3(px, h - 0.1, cz), Vector3(0.5, 0.2, z2 - z1 - 1.0), WALNUT, true, 0.0, 1.0)
	var n: int = int((x2 - x1) / 0.5)
	for i in n:
		var sx: float = x1 + (float(i) + 0.5) * (x2 - x1) / float(n)
		k.box("wood", Vector3(sx, h + 0.04, cz), Vector3(0.08, 0.08, z2 - z1), WALNUT.darkened(0.1), false)
	k.layer = "detail"
	for i in 10:
		var vx: float = k.rng.randf_range(x1 + 0.3, x2 - 0.3)
		var vz: float = k.rng.randf_range(z1 + 0.3, z2 - 0.3)
		k.ellipsoid("plain", Vector3(vx, h + 0.12, vz), Vector3(0.45, 0.14, 0.45), 6, 3, Color(0.28, 0.58, 0.28).lerp(LEAF, k.rng.randf()))
	k.layer = "main"


static func chair(k: MapKit, x: float, z: float, fx: float, fz: float) -> void:
	k.box("wood", Vector3(x, 0.48, z), Vector3(0.42, 0.04, 0.42), WALNUT, true, 0.0, 1.0)
	var bsz: Vector3 = Vector3(0.04, 0.46, 0.42) if absf(fx) > 0.5 else Vector3(0.42, 0.46, 0.04)
	k.box("wood", Vector3(x - fx * 0.19, 0.73, z - fz * 0.19), bsz, WALNUT, true, 0.0, 1.0)
	for lx in [-0.18, 0.18]:
		for lz in [-0.18, 0.18]:
			k.box("plain", Vector3(x + lx, 0.23, z + lz), Vector3(0.03, 0.46, 0.03), GOLD, false)


## Mesa de terraza de mármol con 4 sillas y servicio.
static func terrace_set(k: MapKit, cx: float, cz: float) -> void:
	table(k, cx - 0.5, cz - 0.5, cx + 0.5, cz + 0.5, 0.85, "marble", W, GOLD, true)
	chair(k, cx - 0.78, cz, 1, 0)
	chair(k, cx + 0.78, cz, -1, 0)
	chair(k, cx, cz - 0.78, 0, 1)
	chair(k, cx, cz + 0.78, 0, -1)
	food(k, "plate", cx - 0.2, 0.85, cz)
	food(k, "plate", cx + 0.2, 0.85, cz)
	food(k, "glass", cx, 0.85, cz - 0.2)
	food(k, "bottle", cx, 0.85, cz + 0.2)


## Tubería/ducto decorativo (sin colisión) entre dos puntos alineados con un eje.
static func pipe(k: MapKit, a: Vector3, b: Vector3, th: float = 0.07, col: Color = STEEL_D) -> void:
	var prev: String = k.layer
	k.layer = "detail"
	var s := Vector3(maxf(absf(b.x - a.x), th), maxf(absf(b.y - a.y), th), maxf(absf(b.z - a.z), th))
	k.box("plain", (a + b) * 0.5, s, col, false)
	k.layer = prev

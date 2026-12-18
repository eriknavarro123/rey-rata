extends RefCounted
## MapKit: acumula geometría de bajo coste (cajas, cilindros, elipsoides), hornea iluminación y
## oclusión ambiental en los colores de vértice y fusiona todo en pocas mallas por zona/capa.
## Las colisiones son cajas simples (formas compartidas) agrupadas en un único StaticBody3D por zona.

class Surf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var i := PackedInt32Array()
	var zone := ""
	var layer := ""
	var mat := ""

const OCC_CELL: float = 0.25
const OCC_N: int = 268
const OCC_ORIGIN: float = 33.5
## capa -> [nombre del nodo, grupo]
const LAYERS: Dictionary = {
	"main": ["Mesh", ""],
	"detail": ["Detail", "detail_medium"],
	"clutter": ["Clutter", "detail_high"],
	"ceiling": ["Ceiling", "ceiling"],
}

var mats: Dictionary = {}
var zone: String = "kitchen"
var layer: String = "main"
var zone_ambient: Dictionary = {}
var lights: Dictionary = {}
var rng := RandomNumberGenerator.new()
var markers: Array = []
var _surfs: Dictionary = {}
var _cols: Array = []
var _occ := PackedFloat32Array()
var _shapes: Dictionary = {}


func _init() -> void:
	_occ.resize(OCC_N * OCC_N)


# --------------------------------------------------------------------------- estado
func set_zone(z: String, ambient: Color) -> void:
	zone = z
	layer = "main"
	zone_ambient[z] = ambient


func add_light(pos: Vector3, col: Color, energy: float, rng_m: float) -> void:
	if not lights.has(zone):
		lights[zone] = []
	lights[zone].append([pos, col, energy, rng_m])


func marker(mname: String, pos: Vector3, group: String = "") -> void:
	markers.append([mname, pos, group])


# --------------------------------------------------------------------------- colisiones
func cbox(center: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	_cols.append([zone, Transform3D(basis, center), size])
	if basis == Basis.IDENTITY:
		_occ_mark(center, size)


func _occ_mark(c: Vector3, s: Vector3) -> void:
	var bottom: float = c.y - s.y * 0.5
	var top: float = c.y + s.y * 0.5
	var w: float = 0.0
	if bottom < 0.3 and top > 0.4:
		w = 1.0
	elif bottom >= 0.3 and bottom < 1.3:
		w = 0.5
	if w == 0.0:
		return
	var i0: int = clampi(int((c.x - s.x * 0.5 + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	var i1: int = clampi(int((c.x + s.x * 0.5 + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	var j0: int = clampi(int((c.z - s.z * 0.5 + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	var j1: int = clampi(int((c.z + s.z * 0.5 + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var idx: int = j * OCC_N + i
			if _occ[idx] < w:
				_occ[idx] = w


# --------------------------------------------------------------------------- primitivas
func _surf(mat: String) -> Surf:
	var key: String = zone + "|" + layer + "|" + mat
	var s: Surf = _surfs.get(key)
	if s == null:
		s = Surf.new()
		s.zone = zone
		s.layer = layer
		s.mat = mat
		_surfs[key] = s
	return s


func _uv(p: Vector3, n: Vector3) -> Vector2:
	var ax: float = absf(n.x)
	var ay: float = absf(n.y)
	var az: float = absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(p.x, p.z)
	if ax >= az:
		return Vector2(p.z, p.y)
	return Vector2(p.x, p.y)


## Cara plana subdividida en rejilla. u x v = n (sentido horario visto desde fuera, como exige Godot).
func _face(s: Surf, c0: Vector3, u: Vector3, v: Vector3, hu: float, hv: float, n: Vector3, col: Color, uvs: float, cell: float) -> void:
	var nu: int = 1
	var nv: int = 1
	if cell > 0.0:
		nu = clampi(ceili(2.0 * hu / cell), 1, 80)
		nv = clampi(ceili(2.0 * hv / cell), 1, 80)
	var base: int = s.v.size()
	for j in nv + 1:
		var fv: float = -1.0 + 2.0 * float(j) / float(nv)
		for i in nu + 1:
			var fu: float = -1.0 + 2.0 * float(i) / float(nu)
			var p: Vector3 = c0 + u * (hu * fu) + v * (hv * fv)
			s.v.append(p)
			s.n.append(n)
			s.c.append(col)
			s.uv.append(_uv(p, n) * uvs)
	for j in nv:
		for i in nu:
			var a: int = base + j * (nu + 1) + i
			var b: int = a + (nu + 1)
			s.i.append(a)
			s.i.append(b)
			s.i.append(b + 1)
			s.i.append(a)
			s.i.append(b + 1)
			s.i.append(a + 1)


func _poly(s: Surf, pts: Array, n: Vector3, col: Color, uvs: float) -> void:
	var cnt: int = pts.size()
	if cnt < 3:
		return
	var flip: bool = (pts[1] - pts[0]).cross(pts[2] - pts[0]).dot(n) > 0.0
	var base: int = s.v.size()
	for p in pts:
		s.v.append(p)
		s.n.append(n)
		s.c.append(col)
		s.uv.append(_uv(p, n) * uvs)
	for i in range(1, cnt - 1):
		if flip:
			s.i.append(base)
			s.i.append(base + i + 1)
			s.i.append(base + i)
		else:
			s.i.append(base)
			s.i.append(base + i)
			s.i.append(base + i + 1)


## skip: máscara de caras a omitir (1:+X 2:-X 4:+Y 8:-Y 16:+Z 32:-Z).
func box(mat: String, center: Vector3, size: Vector3, col: Color = Color.WHITE, solid: bool = true, cell: float = 0.0, uvs: float = 1.0, basis: Basis = Basis.IDENTITY, skip: int = 0) -> void:
	if solid:
		cbox(center, size, basis)
	var h: Vector3 = size * 0.5
	var s: Surf = _surf(mat)
	var ident: bool = basis == Basis.IDENTITY
	var hide_bottom: bool = ident and (center.y - h.y <= 0.011 or (not solid and size.y < 0.3))
	var bx: Vector3 = basis.x
	var by: Vector3 = basis.y
	var bz: Vector3 = basis.z
	if (skip & 1) == 0:
		_face(s, center + bx * h.x, by, bz, h.y, h.z, bx, col, uvs, cell)
	if (skip & 2) == 0:
		_face(s, center - bx * h.x, bz, by, h.z, h.y, -bx, col, uvs, cell)
	if (skip & 4) == 0:
		_face(s, center + by * h.y, bz, bx, h.z, h.x, by, col, uvs, cell)
	if (skip & 8) == 0 and not hide_bottom:
		_face(s, center - by * h.y, bx, bz, h.x, h.z, -by, col, uvs, cell)
	if (skip & 16) == 0:
		_face(s, center + bz * h.z, bx, by, h.x, h.y, bz, col, uvs, cell)
	if (skip & 32) == 0:
		_face(s, center - bz * h.z, by, bx, h.y, h.x, -bz, col, uvs, cell)


## Plano horizontal (cara superior) entre dos esquinas.
func plane(mat: String, x1: float, z1: float, x2: float, z2: float, y: float, col: Color = Color.WHITE, uvs: float = 1.0, cell: float = 0.0) -> void:
	var c := Vector3((x1 + x2) * 0.5, y, (z1 + z2) * 0.5)
	_face(_surf(mat), c, Vector3.BACK, Vector3.RIGHT, (z2 - z1) * 0.5, (x2 - x1) * 0.5, Vector3.UP, col, uvs, cell)


## Quad suelto orientado según su normal (detalles: juntas, ventanas, asas...).
func decal(mat: String, center: Vector3, normal: Vector3, size: Vector2, col: Color = Color.WHITE) -> void:
	var n: Vector3 = normal.normalized()
	var u: Vector3
	var v: Vector3
	if absf(n.y) > 0.9:
		v = Vector3.BACK
		u = v.cross(n).normalized()
	else:
		v = Vector3.UP
		u = v.cross(n).normalized()
	_face(_surf(mat), center, u, v, size.x * 0.5, size.y * 0.5, n, col, 1.0, 0.0)


func cyl(mat: String, center: Vector3, r: float, h: float, segs: int = 8, col: Color = Color.WHITE, solid: bool = false, rot: float = 0.0) -> void:
	if solid:
		cbox(center, Vector3(r * 1.7, h, r * 1.7))
	var s: Surf = _surf(mat)
	var y0: float = center.y - h * 0.5
	var y1: float = center.y + h * 0.5
	var top: Array = []
	var bot: Array = []
	for k in segs:
		var a0: float = TAU * float(k) / float(segs) + rot
		var a1: float = TAU * float(k + 1) / float(segs) + rot
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var p0 := Vector3(center.x + d0.x * r, y0, center.z + d0.z * r)
		var p1 := Vector3(center.x + d1.x * r, y0, center.z + d1.z * r)
		var n: Vector3 = (d0 + d1).normalized()
		_poly(s, [p0, p1, p1 + Vector3(0, h, 0), p0 + Vector3(0, h, 0)], n, col, 1.0)
		top.append(p0 + Vector3(0, h, 0))
		bot.append(p0)
	_poly(s, top, Vector3.UP, col, 1.0)
	if y0 > 0.011:
		_poly(s, bot, Vector3.DOWN, col, 1.0)


func cone(mat: String, base_center: Vector3, r: float, h: float, segs: int = 6, col: Color = Color.WHITE) -> void:
	var s: Surf = _surf(mat)
	var apex: Vector3 = base_center + Vector3(0, h, 0)
	for k in segs:
		var a0: float = TAU * float(k) / float(segs)
		var a1: float = TAU * float(k + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var dm: Vector3 = (d0 + d1).normalized()
		var n := Vector3(dm.x * h, r, dm.z * h).normalized()
		_poly(s, [base_center + d0 * r, base_center + d1 * r, apex], n, col, 1.0)


func ellipsoid(mat: String, center: Vector3, radii: Vector3, segs: int = 7, rings: int = 4, col: Color = Color.WHITE, solid: bool = false) -> void:
	if solid:
		cbox(Vector3(center.x, center.y - radii.y * 0.05, center.z), Vector3(radii.x * 1.8, radii.y * 1.8, radii.z * 1.8))
	var s: Surf = _surf(mat)
	var grid: Array = []
	for r in rings + 1:
		var th: float = -PI * 0.5 + PI * float(r) / float(rings)
		var row: Array = []
		for k in segs:
			var ph: float = TAU * float(k) / float(segs)
			row.append(center + Vector3(cos(ph) * cos(th) * radii.x, sin(th) * radii.y, sin(ph) * cos(th) * radii.z))
		grid.append(row)
	for r in rings:
		for k in segs:
			var k2: int = (k + 1) % segs
			var pts: Array = [grid[r][k], grid[r][k2], grid[r + 1][k2], grid[r + 1][k]]
			var uniq: Array = []
			for p in pts:
				if uniq.is_empty() or (uniq[uniq.size() - 1] as Vector3).distance_to(p) > 0.0001:
					uniq.append(p)
			if uniq.size() > 1 and (uniq[0] as Vector3).distance_to(uniq[uniq.size() - 1]) < 0.0001:
				uniq.pop_back()
			if uniq.size() < 3:
				continue
			var cen := Vector3.ZERO
			for p in uniq:
				cen += p
			cen /= float(uniq.size())
			var d: Vector3 = cen - center
			var n := Vector3(d.x / (radii.x * radii.x), d.y / (radii.y * radii.y), d.z / (radii.z * radii.z)).normalized()
			_poly(s, uniq, n, col, 1.0)


# --------------------------------------------------------------------------- iluminación horneada
func _occ_at(x: float, z: float) -> float:
	var i: int = clampi(int((x + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	var j: int = clampi(int((z + OCC_ORIGIN) / OCC_CELL), 0, OCC_N - 1)
	return _occ[j * OCC_N + i]


func _ao(p: Vector3, n: Vector3) -> float:
	if n.y > 0.7 and p.y < 0.06:
		var s: float = _occ_at(p.x + 0.45, p.z) + _occ_at(p.x - 0.45, p.z) + _occ_at(p.x, p.z + 0.45) + _occ_at(p.x, p.z - 0.45)
		s += _occ_at(p.x + 1.0, p.z) + _occ_at(p.x - 1.0, p.z) + _occ_at(p.x, p.z + 1.0) + _occ_at(p.x, p.z - 1.0)
		s = s * 0.125 + _occ_at(p.x, p.z) * 0.5
		return 1.0 - 0.5 * clampf(s, 0.0, 1.0)
	if n.y < -0.7 and p.y < 4.5:
		return 0.72
	if p.y < 0.3 and absf(n.y) < 0.5:
		return 0.86
	if p.y > 4.6 and absf(n.y) < 0.5:
		return 0.9
	return 1.0


# --------------------------------------------------------------------------- generación de nodos
func commit(root: Node3D) -> void:
	var znodes: Dictionary = {}
	var bodies: Dictionary = {}
	for e in _cols:
		var z: String = e[0]
		if not bodies.has(z):
			var body := StaticBody3D.new()
			body.name = "Collision"
			_zone_node(root, z, znodes).add_child(body)
			bodies[z] = body
		var cs := CollisionShape3D.new()
		cs.shape = _shape_for(e[2])
		cs.transform = e[1]
		(bodies[z] as StaticBody3D).add_child(cs)

	var groups: Dictionary = {}
	for s in _surfs.values():
		var key: String = s.zone + "|" + s.layer
		if not groups.has(key):
			groups[key] = []
		groups[key].append(s)
	for key in groups.keys():
		var parts: PackedStringArray = (key as String).split("|")
		var zname: String = parts[0]
		var lname: String = parts[1]
		var am := ArrayMesh.new()
		for s in groups[key]:
			_add_surface(am, s)
		if am.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.name = LAYERS[lname][0]
		mi.mesh = am
		var shadow_on: bool = lname == "main" or lname == "ceiling"
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow_on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if LAYERS[lname][1] != "":
			mi.add_to_group(LAYERS[lname][1])
		_zone_node(root, zname, znodes).add_child(mi)

	if not markers.is_empty():
		var mroot := Node3D.new()
		mroot.name = "Markers"
		root.add_child(mroot)
		for m in markers:
			var mk := Marker3D.new()
			mk.name = m[0]
			mk.position = m[1]
			if m[2] != "":
				mk.add_to_group(m[2])
			mroot.add_child(mk)
	_surfs.clear()
	_cols.clear()


func _zone_node(root: Node3D, z: String, cache: Dictionary) -> Node3D:
	if not cache.has(z):
		var n := Node3D.new()
		n.name = z.capitalize()
		root.add_child(n)
		cache[z] = n
	return cache[z]


func _shape_for(size: Vector3) -> BoxShape3D:
	var key: String = "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if not _shapes.has(key):
		var sh := BoxShape3D.new()
		sh.size = size
		_shapes[key] = sh
	return _shapes[key]


func _add_surface(am: ArrayMesh, s: Surf) -> void:
	if s.v.is_empty():
		return
	var amb: Color = zone_ambient.get(s.zone, Color(0.8, 0.8, 0.8))
	var zl: Array = lights.get(s.zone, [])
	var cols := PackedColorArray()
	cols.resize(s.v.size())
	for idx in s.v.size():
		var p: Vector3 = s.v[idx]
		var n: Vector3 = s.n[idx]
		var lr: float = amb.r
		var lg: float = amb.g
		var lb: float = amb.b
		for L in zl:
			var d: Vector3 = (L[0] as Vector3) - p
			var dist2: float = d.length_squared()
			var rg: float = L[3]
			if dist2 >= rg * rg:
				continue
			var dist: float = sqrt(dist2)
			var ndl: float = clampf(n.dot(d / maxf(dist, 0.001)) * 0.7 + 0.3, 0.0, 1.0)
			var f: float = 1.0 - dist / rg
			var w: float = (L[2] as float) * ndl * f * f
			var lc: Color = L[1]
			lr += lc.r * w
			lg += lc.g * w
			lb += lc.b * w
		var ao: float = _ao(p, n)
		var t: Color = s.c[idx]
		cols[idx] = Color(t.r * minf(lr * ao, 1.0), t.g * minf(lg * ao, 1.0), t.b * minf(lb * ao, 1.0), 1.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s.v
	arrays[Mesh.ARRAY_NORMAL] = s.n
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = s.uv
	arrays[Mesh.ARRAY_INDEX] = s.i
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(am.get_surface_count() - 1, mats[s.mat])

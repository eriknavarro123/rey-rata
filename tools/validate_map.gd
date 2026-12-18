extends SceneTree
## Validador de recorribilidad del mapa (herramienta de desarrollo).
## Uso: godot --headless --path . --script res://tools/validate_map.gd
## Muestrea la superficie del mapa en una rejilla, comprueba hueco libre para la cápsula de cada personaje
## (Rata 0.4, Gato 0.8, Dueño 1.8) y calcula qué puntos de interés (POI_*) son alcanzables desde su origen.

const CELL: float = 0.4
const X0: float = -33.0
const X1: float = 33.0
const Z0: float = -31.0
const Z1: float = 31.0
const PROFILES: Dictionary = {
	"Rata": {"h": 0.4, "r": 0.15, "step": 0.35, "jump": 0.8},
	"Gato": {"h": 0.8, "r": 0.25, "step": 0.35, "jump": 1.0},
	"Dueno": {"h": 1.8, "r": 0.35, "step": 0.3, "jump": 0.3},
}

var _space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	var m: Node3D = load("res://scenes/map.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await physics_frame
	await physics_frame
	_space = m.get_world_3d().direct_space_state
	var pois: Array = []
	for mk in m.get_node("Markers").get_children():
		if mk.name.begins_with("POI_"):
			pois.append(mk)
	var starts: Dictionary = {
		"Rata": m.get_node("Markers/RatSpawn_01").position,
		"Gato": m.get_node("Markers/OwnerSpawn").position,
		"Dueno": m.get_node("Markers/OwnerSpawn").position,
	}
	for pname in PROFILES.keys():
		_run(pname, PROFILES[pname], starts[pname], pois)
	quit()


func _surfaces(prof: Dictionary) -> Dictionary:
	var nodes: Dictionary = {}
	var nx: int = int((X1 - X0) / CELL)
	var nz: int = int((Z1 - Z0) / CELL)
	var cap := CapsuleShape3D.new()
	cap.radius = prof["r"]
	cap.height = prof["h"]
	var sq := PhysicsShapeQueryParameters3D.new()
	sq.shape = cap
	sq.collision_mask = 1
	for j in nz:
		for i in nx:
			# desplazamiento mínimo para no alinear las celdas con los bordes del diseño
			var x: float = X0 + (float(i) + 0.5) * CELL + 0.037
			var z: float = Z0 + (float(j) + 0.5) * CELL + 0.053
			var from := Vector3(x, 4.95, z)
			for layer in 8:
				var rq := PhysicsRayQueryParameters3D.create(from, Vector3(x, -0.6, z))
				var hit: Dictionary = _space.intersect_ray(rq)
				if hit.is_empty():
					break
				var p: Vector3 = hit["position"]
				var nrm: Vector3 = hit["normal"]
				from = Vector3(x, p.y - 0.04, z)
				if nrm.y < 0.7 or p.y > 4.6 or p.y < -0.05:
					continue
				sq.transform = Transform3D(Basis.IDENTITY, Vector3(x, p.y + prof["h"] * 0.5 + 0.08, z))
				if _space.intersect_shape(sq, 1).is_empty():
					nodes[Vector3i(i, j, layer)] = p
	return nodes


func _run(pname: String, prof: Dictionary, start: Vector3, pois: Array) -> void:
	var surf: Dictionary = _surfaces(prof)
	# agrupar por columna
	var cols: Dictionary = {}
	for key in surf.keys():
		var c := Vector2i(key.x, key.y)
		if not cols.has(c):
			cols[c] = []
		cols[c].append(key)
	var result: Dictionary = {}
	for mode in ["sin saltos", "con salto"]:
		var maxdy: float = prof["step"] if mode == "sin saltos" else prof["jump"]
		var visited: Dictionary = {}
		var s0: Vector3i = _nearest(surf, start)
		var queue: Array = [s0]
		visited[s0] = true
		var qi: int = 0
		var rq := PhysicsRayQueryParameters3D.new()
		rq.collision_mask = 1
		while qi < queue.size():
			var cur: Vector3i = queue[qi]
			qi += 1
			var cp: Vector3 = surf[cur]
			for dj in [-1, 0, 1]:
				for di in [-1, 0, 1]:
					if di == 0 and dj == 0:
						continue
					var c2 := Vector2i(cur.x + di, cur.y + dj)
					if not cols.has(c2):
						continue
					for nk in cols[c2]:
						if visited.has(nk):
							continue
						var np: Vector3 = surf[nk]
						if absf(np.y - cp.y) > maxdy:
							continue
						var hy: float = minf(0.2, prof["h"] * 0.5) + maxf(cp.y, np.y)
						rq.from = Vector3(cp.x, hy, cp.z)
						rq.to = Vector3(np.x, hy, np.z)
						if not _space.intersect_ray(rq).is_empty():
							continue
						visited[nk] = true
						queue.append(nk)
		result[mode] = visited
	var total: int = surf.size()
	print("%-6s superficie libre=%d | alcanzable: sin saltos=%d (%.0f%%), con salto=%d (%.0f%%)" % [pname, total, result["sin saltos"].size(), 100.0 * result["sin saltos"].size() / maxf(total, 1), result["con salto"].size(), 100.0 * result["con salto"].size() / maxf(total, 1)])
	var ok_w: PackedStringArray = []
	var ok_j: PackedStringArray = []
	var no: PackedStringArray = []
	for mk in pois:
		var n: Vector3i = _nearest(surf, mk.position, 0.8)
		var nm: String = (mk.name as String).trim_prefix("POI_")
		if n.z < 0:
			no.append(nm + "(sin superficie)")
		elif result["sin saltos"].has(n):
			ok_w.append(nm)
		elif result["con salto"].has(n):
			ok_j.append(nm)
		else:
			no.append(nm)
	print("   a pie: ", ", ".join(ok_w))
	print("   solo saltando: ", ", ".join(ok_j))
	print("   NO alcanzables: ", ", ".join(no))


func _nearest(surf: Dictionary, p: Vector3, maxd: float = 2.0) -> Vector3i:
	var best := Vector3i(-1, -1, -1)
	var bd: float = maxd * maxd
	for key in surf.keys():
		var q: Vector3 = surf[key]
		var d: float = (q.x - p.x) * (q.x - p.x) + (q.z - p.z) * (q.z - p.z) + (q.y - p.y) * (q.y - p.y) * 4.0
		if d < bd:
			bd = d
			best = key
	return best

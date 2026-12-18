extends SceneTree
## Busca los mayores espacios vacíos (sin obstáculos) del suelo para decidir dónde añadir decoración.
## Uso: godot --headless --path . --script res://tools/find_empty.gd

const CELL: float = 0.5


func _initialize() -> void:
	var m: Node3D = load("res://scenes/map.tscn").instantiate()
	root.add_child(m)
	await process_frame
	await physics_frame
	await physics_frame
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	var nx: int = int(64.0 / CELL)
	var nz: int = int(60.0 / CELL)
	var dist := PackedFloat32Array()
	dist.resize(nx * nz)
	var sq := PhysicsShapeQueryParameters3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(CELL * 0.98, 1.6, CELL * 0.98)
	sq.shape = bx
	sq.collision_mask = 1
	for j in nz:
		for i in nx:
			var x: float = -32.0 + (float(i) + 0.5) * CELL
			var z: float = -30.0 + (float(j) + 0.5) * CELL
			sq.transform = Transform3D(Basis.IDENTITY, Vector3(x, 0.95, z))
			var solid: bool = not space.intersect_shape(sq, 1).is_empty()
			var inside: bool = x > -32.0 and x < 32.0 and z > -30.0 and z < 30.0
			dist[j * nx + i] = 0.0 if (solid or not inside) else 999.0
	for n in 22:
		var best: float = 0.0
		var bi: int = -1
		var bj: int = -1
		for j in range(0, nz, 2):
			for i in range(0, nx, 2):
				if dist[j * nx + i] == 0.0:
					continue
				var d: float = 9.0
				var r: int = 18
				for dj in range(-r, r + 1, 1):
					var jj: int = j + dj
					if jj < 0 or jj >= nz:
						continue
					for di in range(-r, r + 1, 1):
						var ii: int = i + di
						if ii < 0 or ii >= nx:
							continue
						if dist[jj * nx + ii] == 0.0:
							var dd: float = sqrt(float(di * di + dj * dj)) * CELL
							if dd < d:
								d = dd
				if d > best:
					best = d
					bi = i
					bj = j
		if bi < 0 or best < 3.0:
			break
		var cx: float = -32.0 + (float(bi) + 0.5) * CELL
		var cz: float = -30.0 + (float(bj) + 0.5) * CELL
		print("hueco %2d: centro (%.1f, %.1f) radio libre %.1f m" % [n + 1, cx, cz, best])
		# marcar la zona como cubierta para encontrar el siguiente
		var rr: int = int(best / CELL)
		for dj in range(-rr, rr + 1):
			for di in range(-rr, rr + 1):
				var ii: int = bi + di
				var jj: int = bj + dj
				if ii >= 0 and ii < nx and jj >= 0 and jj < nz and sqrt(float(di * di + dj * dj)) <= float(rr):
					dist[jj * nx + ii] = 0.0
	quit()

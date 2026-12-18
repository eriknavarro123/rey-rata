extends SceneTree
## Comprueba que dos generaciones del mapa son idénticas (necesario para que todos los peers vean lo mismo)
## y que los niveles de calidad gráfica muestran/ocultan las capas de detalle.
## Uso: godot --headless --path . --script res://tools/test_determinism.gd

func _checksum(m: Node) -> int:
	var h: int = 17
	var stack: Array = [m]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mesh: ArrayMesh = n.mesh
			for s in mesh.get_surface_count():
				var arr: Array = mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				h = (h * 31 + v.size()) % 1000000007
				for i in range(0, v.size(), 17):
					h = (h * 31 + int(v[i].x * 1000.0) + int(v[i].y * 777.0) + int(v[i].z * 313.0)) % 1000000007
		if n is CollisionShape3D:
			h = (h * 31 + int(n.position.x * 100.0) + int(n.position.y * 70.0) + int(n.position.z * 30.0)) % 1000000007
	return h

func _initialize() -> void:
	var a: Node3D = load("res://scenes/map.tscn").instantiate()
	root.add_child(a)
	await process_frame
	var b: Node3D = load("res://scenes/map.tscn").instantiate()
	root.add_child(b)
	await process_frame
	var ca: int = _checksum(a)
	var cb: int = _checksum(b)
	print("checksum A=", ca, " B=", cb, " -> ", "IDÉNTICOS" if ca == cb else "DIFERENTES")
	var q: Node = load("res://scripts/graphics_quality.gd").new()
	q.persist = false
	root.add_child(q)
	await process_frame
	await process_frame
	for lvl in [0, 1, 2]:
		q.apply(lvl)
		var det: int = 0
		var clu: int = 0
		for n in get_nodes_in_group("detail_medium"):
			det += 1 if n.visible else 0
		for n in get_nodes_in_group("detail_high"):
			clu += 1 if n.visible else 0
		print("nivel ", lvl, ": mallas de detalle visibles=", det, " de ", get_nodes_in_group("detail_medium").size(), " | morralla visible=", clu, " de ", get_nodes_in_group("detail_high").size())
	quit()

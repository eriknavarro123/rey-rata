extends SceneTree
## Prueba física: una cápsula de rata sube cada rampa/escalera pensada para ella.
## Uso: godot --headless --path . --script res://tools/test_ramps.gd
var body: CharacterBody3D

func _initialize() -> void:
	var m: Node3D = load("res://scenes/map.tscn").instantiate()
	root.add_child(m)
	await process_frame
	body = CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.15
	cap.height = 0.4
	cs.shape = cap
	body.add_child(cs)
	root.add_child(body)
	await physics_frame
	# nombre, inicio, destino, y mínimo esperado al llegar (negativo = debe terminar en el suelo)
	var tests := [
		["Cocina: rampa a encimera norte", Vector3(-5.8, 0, -15.5), Vector3(-5.8, 0, -19.6), 0.8],
		["Cocina: rampa a encimera C1", Vector3(-15.8, 0, -15.5), Vector3(-15.8, 0, -19.6), 0.8],
		["Cocina: rampa a barra de pase", Vector3(-3.5, 0, -6.0), Vector3(-3.5, 0, -9.2), 0.8],
		["Cocina: escalera pared -> techo cámara", Vector3(-19.3, 0, -1.5), Vector3(-19.3, 0, -13.5), 3.3],
		["Cocina: rampa a repisa de ventanilla", Vector3(-16.5, 0, -4.0), Vector3(-16.5, 0, -0.9), 0.8],
		["Almacén: torre de rampas -> 3.4", Vector3(2.4, 0, -19.1), Vector3(14.0, 0, -19.1), 3.3],
		["Ala oeste: torre pegada al muro -> 3.4", Vector3(-31.2, 0, -1.5), Vector3(-31.2, 0, -13.0), 3.3],
		["Ala oeste: escalera a techo de cámara 2", Vector3(-17.0, 0, -27.5), Vector3(-27.6, 0, -27.5), 3.3],
		["Ala oeste: bajada mesa de paso -> suelo", Vector3(-22.2, 0.9, -4.7), Vector3(-22.2, 0, -2.0), -1.0],
		["Pasillo: rampa a la pasarela", Vector3(-11.5, 0, -29.2), Vector3(-3.4, 0, -29.2), 2.5],
		["Ala este: torre de rampas -> 3.4", Vector3(20.5, 0, -22.0), Vector3(31.3, 0, -22.0), 3.3],
		["Jardín: escalera pérgola -> 2.55", Vector3(-7.0, 0, 17.5), Vector3(-15.3, 0, 17.5), 2.5],
		["Jardín: rampa a muro bajo", Vector3(-17.5, 0, 5.0), Vector3(-17.5, 0, 8.0), 0.8],
		["Jardín: rampa a muro bajo oeste", Vector3(-28.0, 0, 5.0), Vector3(-28.0, 0, 8.0), 0.8],
		["Jardín: rampa a la fuente", Vector3(5.5, 0, 13.5), Vector3(2.5, 0, 13.5), 0.8],
		["Jardín: rampa al estanque", Vector3(-20.0, 0, 19.5), Vector3(-23.0, 0, 19.5), 0.6],
		["Jardín: bancal del huerto", Vector3(-15.0, 0, 19.8), Vector3(-15.0, 0, 22.0), 0.5],
		["Jardín: bancal del invernadero", Vector3(15.0, 0, 20.5), Vector3(15.0, 0, 22.8), 0.5],
		["Jardín: templete elevado", Vector3(10.0, 0, 24.5), Vector3(2.3, 0, 24.5), 2.4],
		["Jardín: tejado del cobertizo", Vector3(17.0, 0, 14.0), Vector3(24.7, 0, 14.0), 2.4],
		["Jardín: mesa ventanilla -> terraza", Vector3(-16.5, 0.9, 2.4), Vector3(-16.5, 0, 6.0), -1.0],
	]
	var fails: int = 0
	for t in tests:
		var s: Vector3 = t[1]
		body.global_position = Vector3(s.x, s.y + 0.25, s.z)
		body.velocity = Vector3.ZERO
		var dir: Vector3 = (t[2] - s)
		dir.y = 0
		var dist: float = dir.length()
		dir = dir.normalized()
		var steps: int = int(dist / 1.5 * 60.0) + 500
		for i in steps:
			var moving: bool = (Vector2(body.global_position.x - s.x, body.global_position.z - s.z).length() < dist)
			body.velocity.x = dir.x * 1.5 if moving else 0.0
			body.velocity.z = dir.z * 1.5 if moving else 0.0
			body.velocity.y -= 12.0 / 60.0
			body.move_and_slide()
			if body.is_on_floor():
				body.velocity.y = -0.2
			await physics_frame
		var p: Vector3 = body.global_position
		var floor_y: float = p.y - 0.2
		var ok: bool = (floor_y >= t[3]) if t[3] >= 0.0 else (floor_y < 0.3)
		if not ok:
			fails += 1
		print("%s  llegó a (%.1f, y=%.2f, %.1f)  %s" % [("OK  " if ok else "FALLA"), p.x, floor_y, p.z, t[0]])
	print("Resumen: %d de %d rutas correctas" % [tests.size() - fails, tests.size()])
	quit()

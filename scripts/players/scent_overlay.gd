extends Control
## Dibuja la estela de olor de las ratas como puntos 2D proyectados desde el mundo 3D.
## Se dibuja en una capa por encima del filtro en blanco y negro del gato, así la estela conserva su color.
## El gato (cat_player.gd) le pasa la cámara, los puntos visibles y la intensidad (0..1) de su concentración.

## xyz = posición en el mundo, w = instante de creación (segundos, mismo reloj que PlayerBase.now()).
var points: Array[Vector4] = []
var camera: Camera3D
var intensity: float = 0.0
var fade_time: float = 15.0

var _dot: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot = _make_dot()


func _process(_delta: float) -> void:
	if intensity > 0.01 or not points.is_empty():
		queue_redraw()


func _draw() -> void:
	if camera == null or intensity <= 0.01 or points.is_empty():
		return
	var t: float = Time.get_ticks_msec() * 0.001
	var cam_pos: Vector3 = camera.global_position
	var pulse: float = 0.85 + 0.15 * sin(t * 5.0)
	for p in points:
		var world: Vector3 = Vector3(p.x, p.y, p.z)
		if camera.is_position_behind(world):
			continue
		var screen: Vector2 = camera.unproject_position(world)
		var age: float = clampf((t - p.w) / fade_time, 0.0, 1.0)
		var dist: float = maxf(cam_pos.distance_to(world), 0.5)
		var radius: float = clampf(26.0 / dist, 3.0, 16.0) * lerpf(1.0, 0.5, age) * pulse
		var color: Color = Color(1.0, 0.88, 0.25).lerp(Color(1.0, 0.4, 0.15), age)
		color.a = (1.0 - age * 0.75) * intensity
		draw_texture_rect(_dot, Rect2(screen - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


static func _make_dot() -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	return tex

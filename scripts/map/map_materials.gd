extends RefCounted
@warning_ignore_start("integer_division")
## Materiales compartidos del mapa. Todas las texturas son procedurales de 64x64 (estilo estilizado,
## sin archivos externos). Todos los materiales usan color de vértice (iluminación horneada).

const SZ: int = 64


static func create() -> Dictionary:
	var m: Dictionary = {}
	m["tile_floor"] = _mat(_tex_tile_floor(), 0.45, 0.35)
	m["tile_wall"] = _mat(_tex_tile_wall(), 0.4, 0.4)
	m["steel"] = _mat(_tex_steel(), 0.32, 0.8)
	m["wood"] = _mat(_tex_wood(), 0.7, 0.2)
	m["marble"] = _mat(_tex_marble(), 0.2, 0.7)
	m["concrete"] = _mat(_tex_concrete(), 1.0, 0.0)
	m["stone"] = _mat(_tex_stone(), 0.9, 0.1)
	m["grass"] = _mat(_tex_grass(), 1.0, 0.0)
	m["plain"] = _mat(null, 0.85, 0.1)
	m["glass"] = _mat(null, 0.1, 0.8)
	(m["glass"] as StandardMaterial3D).albedo_color = Color(0.72, 0.88, 0.96, 0.3)
	(m["glass"] as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m["water"] = _mat(null, 0.1, 0.8)
	(m["water"] as StandardMaterial3D).albedo_color = Color(0.3, 0.6, 0.85, 0.72)
	(m["water"] as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _mat(tex: Texture2D, rough: float, spec: float) -> StandardMaterial3D:
	var mt := StandardMaterial3D.new()
	mt.vertex_color_use_as_albedo = true
	mt.roughness = rough
	mt.metallic_specular = spec
	mt.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT
	if spec <= 0.01:
		mt.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if tex != null:
		mt.albedo_texture = tex
		mt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mt


static func _finish(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _img() -> Image:
	return Image.create(SZ, SZ, false, Image.FORMAT_RGB8)


static func _rng(seed_v: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	return r


static func _noise_img(seed_v: int, freq: float) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	return n.get_seamless_image(SZ, SZ)


static func _tex_tile_floor() -> ImageTexture:
	var img: Image = _img()
	var r: RandomNumberGenerator = _rng(11)
	for y in SZ:
		for x in SZ:
			var grout: bool = (x % 32) < 2 or (y % 32) < 2
			var chk: int = (x / 32 + y / 32) % 2
			var b: float = 0.93 if chk == 0 else 0.8
			b += r.randf_range(-0.015, 0.015)
			img.set_pixel(x, y, Color(0.5, 0.52, 0.55) if grout else Color(b, b + 0.005, b + 0.02))
	return _finish(img)


static func _tex_tile_wall() -> ImageTexture:
	var img: Image = _img()
	var r: RandomNumberGenerator = _rng(12)
	for y in SZ:
		for x in SZ:
			var row: int = y / 16
			var xo: int = (x + (16 if row % 2 == 1 else 0)) % 32
			var grout: bool = (y % 16) < 1 or xo < 1
			var b: float = 0.97 + r.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, Color(0.72, 0.74, 0.76) if grout else Color(b, b, b))
	return _finish(img)


static func _tex_steel() -> ImageTexture:
	var img: Image = _img()
	var r: RandomNumberGenerator = _rng(13)
	var cols: Array = []
	for x in SZ:
		cols.append(r.randf_range(-0.05, 0.05))
	for y in SZ:
		for x in SZ:
			var b: float = 0.8 + cols[x] + r.randf_range(-0.012, 0.012) + 0.03 * sin(float(y) * 0.2)
			img.set_pixel(x, y, Color(b * 0.97, b, b * 1.04))
	return _finish(img)


static func _tex_wood() -> ImageTexture:
	var img: Image = _img()
	var r: RandomNumberGenerator = _rng(14)
	var shade: Array = []
	for p in 4:
		shade.append(r.randf_range(0.82, 1.0))
	for y in SZ:
		for x in SZ:
			var plank: int = x / 16
			var gap: bool = (x % 16) == 0
			var g: float = 0.04 * sin(float(y) * 0.45 + float(plank) * 2.3) + r.randf_range(-0.02, 0.02)
			var b: float = shade[plank] + g
			img.set_pixel(x, y, Color(0.3, 0.2, 0.12) if gap else Color(0.82 * b, 0.64 * b, 0.42 * b))
	return _finish(img)


static func _tex_marble() -> ImageTexture:
	var img: Image = _img()
	var n1: Image = _noise_img(21, 0.03)
	var n2: Image = _noise_img(22, 0.05)
	for y in SZ:
		for x in SZ:
			var v: float = n1.get_pixel(x, y).r
			var w: float = n2.get_pixel(x, y).r
			var vein: float = absf(v - 0.5)
			var b: float = 0.93 + (w - 0.5) * 0.08
			if vein < 0.025:
				b = 0.66 + vein * 4.0
			elif vein < 0.05:
				b -= 0.05
			img.set_pixel(x, y, Color(b, b, b * 1.02))
	return _finish(img)


static func _tex_concrete() -> ImageTexture:
	var img: Image = _img()
	var n1: Image = _noise_img(31, 0.06)
	var r: RandomNumberGenerator = _rng(32)
	for y in SZ:
		for x in SZ:
			var b: float = 0.66 + (n1.get_pixel(x, y).r - 0.5) * 0.18 + r.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(b, b, b * 1.02))
	return _finish(img)


static func _tex_stone() -> ImageTexture:
	var img: Image = _img()
	var r: RandomNumberGenerator = _rng(41)
	var cell: Array = []
	for k in 16:
		cell.append(r.randf_range(0.7, 0.95))
	for y in SZ:
		for x in SZ:
			var row: int = y / 16
			var xo: int = (x + (8 if row % 2 == 1 else 0)) % SZ
			var grout: bool = (y % 16) < 1 or (xo % 16) < 1
			var b: float = cell[row * 4 + (xo / 16)] + r.randf_range(-0.02, 0.02)
			img.set_pixel(x, y, Color(0.45, 0.43, 0.4) if grout else Color(b, b * 0.97, b * 0.92))
	return _finish(img)


static func _tex_grass() -> ImageTexture:
	var img: Image = _img()
	var n1: Image = _noise_img(51, 0.08)
	var r: RandomNumberGenerator = _rng(52)
	for y in SZ:
		for x in SZ:
			var v: float = n1.get_pixel(x, y).r
			var c := Color(0.36 + v * 0.14, 0.6 + v * 0.16, 0.26 + v * 0.08)
			var roll: float = r.randf()
			if roll < 0.012:
				c = Color(1.0, 0.95, 0.5)
			elif roll < 0.02:
				c = Color(0.98, 0.7, 0.8)
			elif roll < 0.15:
				c = c.darkened(0.08)
			img.set_pixel(x, y, c)
	return _finish(img)

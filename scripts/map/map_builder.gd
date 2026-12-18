extends Node3D
## Construye el restaurante de 5 estrellas (cocina, almacén y jardín) con geometría procedural determinista.
## Mapa de 64 x 60: núcleo (cocina + almacén), ala oeste, pasillo de servicio, ala este y jardín ampliado.
## Se usa siempre la misma semilla, así que todos los peers del multijugador obtienen el mismo mapa.
## Nodos generados: Kitchen/Storage/Garden (Collision, Mesh, Detail, Clutter, Ceiling) + Markers.

const MapKit = preload("res://scripts/map/map_kit.gd")
const MapMaterials = preload("res://scripts/map/map_materials.gd")
const Shell = preload("res://scripts/map/map_shell.gd")
const Kitchen = preload("res://scripts/map/zone_kitchen.gd")
const Storage = preload("res://scripts/map/zone_storage.gd")
const Garden = preload("res://scripts/map/zone_garden.gd")
const WingWest = preload("res://scripts/map/zone_wing_west.gd")
const WingEast = preload("res://scripts/map/zone_wing_east.gd")
const Corridor = preload("res://scripts/map/zone_corridor.gd")
const GardenExt = preload("res://scripts/map/zone_garden_ext.gd")
const Decor = preload("res://scripts/map/zone_decor.gd")

signal map_built

@export var seed_value: int = 20260301
@export var build_on_ready: bool = true

static var _mats: Dictionary = {}


func _ready() -> void:
	if build_on_ready:
		build()


func build() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	if _mats.is_empty():
		_mats = MapMaterials.create()
	var k := MapKit.new()
	k.rng.seed = seed_value
	k.mats = _mats
	Shell.build(k)
	Kitchen.build(k)
	Storage.build(k)
	WingWest.build(k)
	Corridor.build(k)
	WingEast.build(k)
	Garden.build(k)
	GardenExt.build(k)
	Decor.build(k)
	k.commit(self)
	map_built.emit()

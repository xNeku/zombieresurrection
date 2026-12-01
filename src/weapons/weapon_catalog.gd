class_name WeaponCatalog
extends Resource
## Lista de todas las armas del juego (para buscarlas por id en la red y para la caja).
## Para añadir un arma: crea su .tres en src/weapons/ y añádela a `weapon_catalog.tres`.

const PATH := "res://src/weapons/weapon_catalog.tres"

@export var weapons: Array[WeaponData] = []
## Capa extra que brilla en las armas mejoradas en la Forja.
@export var upgraded_material: Material

static var _loaded: WeaponCatalog
static var upgraded_overlay: Material:
	get:
		return _catalog().upgraded_material


static func _catalog() -> WeaponCatalog:
	if _loaded == null:
		_loaded = load(PATH) as WeaponCatalog
	return _loaded


static func find(id: String) -> WeaponData:
	for weapon in _catalog().weapons:
		if String(weapon.id) == id:
			return weapon
	return null


## Arma al azar de la caja (según `box_weight`), sin repetir `exclude` si se puede.
static func roll_box(exclude: String = "") -> WeaponData:
	var total := 0.0
	for weapon in _catalog().weapons:
		if String(weapon.id) != exclude:
			total += weapon.box_weight
	var pick := randf() * total
	for weapon in _catalog().weapons:
		if String(weapon.id) == exclude or weapon.box_weight <= 0.0:
			continue
		pick -= weapon.box_weight
		if pick <= 0.0:
			return weapon
	return _catalog().weapons[0]


static func box_pool() -> Array[WeaponData]:
	var pool: Array[WeaponData] = []
	for weapon in _catalog().weapons:
		if weapon.box_weight > 0.0:
			pool.append(weapon)
	return pool

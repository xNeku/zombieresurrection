class_name ZombieNav
extends RefCounted
## Caminos de los zombis (solo en el host): una rejilla del mapa (AStarGrid2D, celdas de `cell` metros) donde las
## paredes, vallas y puertas cerradas son celdas bloqueadas. Mucho más barato que un NavigationAgent por zombi.
## Al abrir una puerta se recalcula su trozo (`refresh_area`).

var astar := AStarGrid2D.new()
var cell := 1.0
var _space: PhysicsDirectSpaceState3D
var _shape := BoxShape3D.new()
var _origin := Vector2.ZERO


## `rect` = zona del mapa (x, z) en metros.
func build(space: PhysicsDirectSpaceState3D, rect: Rect2, cell_size: float = 1.0) -> void:
	_space = space
	cell = cell_size
	_origin = rect.position
	astar.region = Rect2i(0, 0, ceili(rect.size.x / cell), ceili(rect.size.y / cell))
	astar.cell_size = Vector2(cell, cell)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	_shape.size = Vector3(cell * 0.7, 1.0, cell * 0.7)
	_scan(astar.region)


func _scan(region: Rect2i) -> void:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _shape
	query.collision_mask = 1
	for x in range(region.position.x, region.end.x):
		for y in range(region.position.y, region.end.y):
			if not astar.is_in_boundsv(Vector2i(x, y)):
				continue
			query.transform = Transform3D(Basis.IDENTITY, Vector3(_origin.x + (x + 0.5) * cell, 1.2, _origin.y + (y + 0.5) * cell))
			astar.set_point_solid(Vector2i(x, y), not _space.intersect_shape(query, 1).is_empty())


## Vuelve a mirar las celdas que tapa `node` (una puerta recién abierta).
func refresh_area(node: Node3D) -> void:
	var at := to_cell(node.global_position)
	await node.get_tree().physics_frame
	_scan(Rect2i(at - Vector2i(6, 6), Vector2i(13, 13)))


func to_cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x - _origin.x) / cell), floori((p.z - _origin.y) / cell))


func to_world(c: Vector2i, y: float) -> Vector3:
	return Vector3(_origin.x + (c.x + 0.5) * cell, y, _origin.y + (c.y + 0.5) * cell)


func is_free(p: Vector3) -> bool:
	var c := to_cell(p)
	return astar.is_in_boundsv(c) and not astar.is_point_solid(c)


## ¿Se puede ir en línea recta? (mirando la rejilla cada media celda).
func clear_line(a: Vector3, b: Vector3) -> bool:
	var flat := Vector2(b.x - a.x, b.z - a.z)
	var steps := ceili(flat.length() / (cell * 0.5))
	for i in range(1, steps):
		var p := a.lerp(b, float(i) / steps)
		var c := to_cell(p)
		if astar.is_in_boundsv(c) and astar.is_point_solid(c):
			return false
	return true


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := _nearest_free(to_cell(from))
	var b := _nearest_free(to_cell(to))
	var result := PackedVector3Array()
	if a == Vector2i(-1, -1) or b == Vector2i(-1, -1):
		return result
	for c in astar.get_id_path(a, b, true):
		result.append(to_world(c, from.y))
	return result


func _nearest_free(c: Vector2i) -> Vector2i:
	if astar.is_in_boundsv(c) and not astar.is_point_solid(c):
		return c
	for r in range(1, 4):
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if astar.is_in_boundsv(n) and not astar.is_point_solid(n):
					return n
	return Vector2i(-1, -1)

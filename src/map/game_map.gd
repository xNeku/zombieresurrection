class_name GameMap
extends Node3D
## Raíz de un mapa: dice dónde aparecen los jugadores y qué zona cubre la rejilla de caminos de los zombis.
## Todo lo demás (edificios, puertas, cajas, bebidas, barricadas, ZombieSpawn) son nodos dentro.

## Zona (x, z) del mapa para los caminos de los zombis.
@export var nav_rect := Rect2(-70, -70, 140, 140)
@export var player_spawns: Node3D


func spawn_point(index: int) -> Vector3:
	var points := player_spawns.get_children()
	return (points[index % points.size()] as Node3D).global_position

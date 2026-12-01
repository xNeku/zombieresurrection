class_name GroundFog
extends Node3D
## Niebla del suelo: unas capas planas (hijas) que siguen a lo que mira la cámara. El ruido va en coordenadas del
## mundo (ground_fog.gdshader), así que al moverse la niebla no "viaja" con la cámara.

@export var camera: Camera3D


func _process(_delta: float) -> void:
	if camera:
		var focus := camera.global_position - camera.global_basis.z * (camera.global_position.y / maxf(0.1, camera.global_basis.z.y))
		global_position = Vector3(focus.x, 0.0, focus.z)

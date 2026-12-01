class_name Shockwave
extends Node3D
## Anillo de onda expansiva que crece por el suelo (golpes de élite y del jefe). Solo visual.

@export var speed := 11.0

var _radius := 0.0
var _max := 4.0


func play(at: Vector3, max_radius: float) -> void:
	global_position = at + Vector3(0, 0.1, 0)
	_max = max_radius


func _process(delta: float) -> void:
	_radius += speed * delta
	scale = Vector3(_radius, 1.0, _radius)
	if _radius >= _max:
		queue_free()

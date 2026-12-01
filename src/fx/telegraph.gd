class_name Telegraph
extends MeshInstance3D
## Aviso rojo en el suelo de un ataque de élite o jefe: círculo (0) o franja (1) que se llena y desaparece.

var _time := 0.0
var _duration := 1.0
var _material: ShaderMaterial


func show_warning(kind: int, at: Vector3, dir: Vector3, size: float, duration: float) -> void:
	_duration = duration
	_material = (material_override as ShaderMaterial).duplicate()
	material_override = _material
	_material.set_shader_parameter(&"shape", kind)
	global_position = at + Vector3(0, 0.06, 0)
	if kind == 0:
		scale = Vector3(size * 2.0, 1, size * 2.0)
	else:
		scale = Vector3(2.4, 1, size)
		rotation.y = atan2(dir.x, dir.z)
		global_position += dir * size * 0.5


func _process(delta: float) -> void:
	_time += delta
	_material.set_shader_parameter(&"progress", _time / _duration)
	if _time > _duration:
		queue_free()

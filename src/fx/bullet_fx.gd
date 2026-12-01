class_name BulletFX
extends MeshInstance3D
## Trazos de las balas: una ImmediateMesh que se rehace cada frame con los disparos vivos (una llamada de dibujo).

@export var life := 0.07

var _shots: Array = [] # [origen, fin, color, ancho, vida]
var _mesh := ImmediateMesh.new()


func _ready() -> void:
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))


func add(origin: Vector3, ends: PackedVector3Array, color: Color, width: float) -> void:
	for end in ends:
		_shots.append([origin, end, color, width, life])


func _process(delta: float) -> void:
	_mesh.clear_surfaces()
	if _shots.is_empty():
		return
	for i in range(_shots.size() - 1, -1, -1):
		_shots[i][4] -= delta
		if _shots[i][4] <= 0.0:
			_shots.remove_at(i)
	if _shots.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	var view := camera.global_basis.z if camera else Vector3.UP
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for shot: Array in _shots:
		var a: Vector3 = shot[0]
		var b: Vector3 = shot[1]
		var side := (b - a).cross(view).normalized() * float(shot[3])
		var c: Color = shot[2]
		# la cola se acerca a la punta mientras se apaga
		var tail := a.lerp(b, 1.0 - float(shot[4]) / life)
		_mesh.surface_set_color(c)
		for v in [tail - side, b - side, b + side, tail - side, b + side, tail + side]:
			_mesh.surface_add_vertex(v)
	_mesh.surface_end()

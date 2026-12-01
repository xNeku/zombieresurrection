class_name Gore
extends Node3D
## Simulación de partículas propia para la sangre y los trozos (solo visual, cada peer la suya):
##   - gotas y trozos vuelan con gravedad y rebotan; las gotas que tocan el suelo dejan una MANCHA que se queda
##     (anillo de `max_decals`: las más viejas se reciclan)
##   - astillas (tablas), chispas (balas en paredes), polvo y tierra (zombis saliendo), ascuas (lava)
## Todo en tres MultiMesh (partículas, trozos y manchas): tres llamadas de dibujo aunque haya miles.

@export var max_particles := 1500
@export var max_decals := 1800
@export var gravity := 16.0
@export var particle_material: Material
@export var chunk_material: Material
@export var decal_material: Material

enum Kind { BLOOD, CHUNK, SPLINTER, SPARK, DUST, DIRT, EMBER }

const COLORS := {
	Kind.BLOOD: Color(0.45, 0.02, 0.02), Kind.CHUNK: Color(0.3, 0.04, 0.04), Kind.SPLINTER: Color(0.35, 0.24, 0.13),
	Kind.SPARK: Color(2.5, 1.6, 0.6), Kind.DUST: Color(0.3, 0.27, 0.25), Kind.DIRT: Color(0.2, 0.15, 0.1),
	Kind.EMBER: Color(3.0, 1.0, 0.2),
}

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _size := PackedFloat32Array()
var _kind := PackedInt32Array()
var _floor := PackedFloat32Array()
var _count := 0
var _particles: MultiMeshInstance3D
var _chunks: MultiMeshInstance3D
var _decals: MultiMeshInstance3D
var _decal_next := 0
var _decal_buffer := PackedFloat32Array()
var _decals_dirty := false


func _ready() -> void:
	_pos.resize(max_particles)
	_vel.resize(max_particles)
	_life.resize(max_particles)
	_size.resize(max_particles)
	_kind.resize(max_particles)
	_floor.resize(max_particles)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	_particles = _multimesh(quad, particle_material, max_particles, true)
	var cube := BoxMesh.new()
	_chunks = _multimesh(cube, chunk_material, max_particles, true)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	_decals = _multimesh(plane, decal_material, max_decals, true)
	_decal_buffer.resize(max_decals * 20)
	_decals.multimesh.visible_instance_count = 0


func _multimesh(mesh: Mesh, material: Material, count: int, custom: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = custom
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


# --- Emisores ---------------------------------------------------------------

## Sangre: `amount` gotas y `chunks` trozos de carne saliendo hacia `dir`.
func spray(at: Vector3, dir: Vector3, amount: int, chunks: int) -> void:
	var ground := _ground_below(at)
	for i in amount:
		var v := (dir.normalized() * randf_range(1.5, 5.5) + Vector3(randf_range(-2, 2), randf_range(1, 4), randf_range(-2, 2)))
		_emit(Kind.BLOOD, at, v, randf_range(0.6, 1.4), randf_range(0.05, 0.11), ground)
	for i in chunks:
		var v := Vector3(randf_range(-4, 4), randf_range(3, 7), randf_range(-4, 4)) + dir * 2.0
		_emit(Kind.CHUNK, at, v, randf_range(2.5, 4.0), randf_range(0.08, 0.2), ground)


## Charco grande bajo un cadáver.
func pool(at: Vector3, size: float) -> void:
	_add_decal(Vector3(at.x, _ground_below(at + Vector3.UP), at.z), size * randf_range(1.0, 1.5), 1.0)


func splinters(at: Vector3, dir: Vector3) -> void:
	for i in 8:
		_emit(Kind.SPLINTER, at, dir * randf_range(2, 4) + Vector3(randf_range(-1.5, 1.5), randf_range(1, 3), randf_range(-1.5, 1.5)),
				randf_range(1.5, 2.5), randf_range(0.05, 0.12), _ground_below(at))


func sparks(at: Vector3, normal: Vector3) -> void:
	for i in 5:
		_emit(Kind.SPARK, at, normal * randf_range(2, 4) + Vector3(randf_range(-2, 2), randf_range(0, 3), randf_range(-2, 2)),
				randf_range(0.15, 0.3), 0.05, _ground_below(at))


func dust(at: Vector3, amount: int) -> void:
	for i in amount:
		var a := randf() * TAU
		_emit(Kind.DUST, at + Vector3(0, 0.1, 0), Vector3(cos(a), 0.3, sin(a)) * randf_range(1.5, 3.5), randf_range(0.4, 0.8),
				randf_range(0.15, 0.3), at.y - 10.0)


func dirt(at: Vector3, amount: int) -> void:
	for i in amount:
		_emit(Kind.DIRT, at + Vector3(randf_range(-0.4, 0.4), 0.1, randf_range(-0.4, 0.4)),
				Vector3(randf_range(-1.5, 1.5), randf_range(3, 6), randf_range(-1.5, 1.5)), randf_range(0.6, 1.2), randf_range(0.06, 0.14), at.y)


func embers(at: Vector3, amount: int) -> void:
	for i in amount:
		_emit(Kind.EMBER, at + Vector3(randf_range(-0.3, 0.3), 0.1, randf_range(-0.3, 0.3)),
				Vector3(randf_range(-0.5, 0.5), randf_range(1.5, 3.5), randf_range(-0.5, 0.5)), randf_range(0.5, 1.0), 0.05, at.y - 10.0)


func _emit(kind: Kind, at: Vector3, velocity: Vector3, life: float, size: float, ground: float) -> void:
	if _count >= max_particles:
		return
	_pos[_count] = at
	_vel[_count] = velocity
	_life[_count] = life
	_size[_count] = size
	_kind[_count] = kind
	_floor[_count] = ground
	_count += 1


func _ground_below(at: Vector3) -> float:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 6.0, 1))
	return (hit.position as Vector3).y if not hit.is_empty() else at.y - 1.2


# --- Simulación -------------------------------------------------------------

func _process(delta: float) -> void:
	var i := 0
	while i < _count:
		_life[i] -= delta
		var kind := _kind[i]
		var v := _vel[i]
		if kind == Kind.DUST:
			v *= 1.0 - 3.0 * delta
			v.y += 0.6 * delta
		elif kind == Kind.EMBER:
			v.y -= 1.0 * delta
		else:
			v.y -= gravity * delta
		var p := _pos[i] + v * delta
		if p.y <= _floor[i]:
			p.y = _floor[i]
			if kind == Kind.BLOOD:
				if randf() < 0.55:
					_add_decal(p, randf_range(0.25, 0.7), 0.0)
				_life[i] = 0.0
			elif kind in [Kind.CHUNK, Kind.SPLINTER, Kind.DIRT]:
				v = Vector3(v.x * 0.4, -v.y * 0.3, v.z * 0.4)
				if absf(v.y) < 0.5:
					v = Vector3.ZERO
				if kind == Kind.CHUNK and randf() < 0.1:
					_add_decal(p, randf_range(0.2, 0.4), 0.0)
			else:
				_life[i] = 0.0
		_vel[i] = v
		_pos[i] = p
		if _life[i] <= 0.0:
			_count -= 1
			_pos[i] = _pos[_count]
			_vel[i] = _vel[_count]
			_life[i] = _life[_count]
			_size[i] = _size[_count]
			_kind[i] = _kind[_count]
			_floor[i] = _floor[_count]
			continue
		i += 1
	_draw_particles()
	if _decals_dirty:
		_decals_dirty = false
		RenderingServer.multimesh_set_buffer(_decals.multimesh.get_rid(), _decal_buffer)


func _draw_particles() -> void:
	_upload(_particles, _build(false))
	_upload(_chunks, _build(true))


## Buffer del MultiMesh con las partículas planas (false) o los trozos con volumen (true). [buffer, cuántas]
func _build(solid: bool) -> Array:
	var buffer := PackedFloat32Array()
	buffer.resize(max_particles * 20)
	var n := 0
	for i in _count:
		var kind := _kind[i]
		if (kind in [Kind.CHUNK, Kind.SPLINTER, Kind.DIRT]) != solid:
			continue
		var s := _size[i]
		var p := _pos[i]
		var c: Color = COLORS[kind]
		var sx := s * (2.5 if kind == Kind.SPLINTER else 1.0)
		var spin := float(i) * 1.7 + _life[i] * 6.0
		var cs := cos(spin)
		var sn := sin(spin)
		var o := n * 20
		buffer[o] = sx * cs; buffer[o + 2] = -s * sn; buffer[o + 3] = p.x
		buffer[o + 5] = s; buffer[o + 7] = p.y
		buffer[o + 8] = sx * sn; buffer[o + 10] = s * cs; buffer[o + 11] = p.z
		buffer[o + 12] = c.r; buffer[o + 13] = c.g; buffer[o + 14] = c.b; buffer[o + 15] = clampf(_life[i] * 3.0, 0.0, 1.0)
		n += 1
	return [buffer, n]


func _upload(mmi: MultiMeshInstance3D, built: Array) -> void:
	var n: int = built[1]
	if n > 0:
		RenderingServer.multimesh_set_buffer(mmi.multimesh.get_rid(), built[0])
	mmi.multimesh.visible_instance_count = n


## Mancha de sangre en el suelo (se queda). `big` 1 = charco (más oscuro y redondo).
func _add_decal(at: Vector3, size: float, big: float) -> void:
	var o := _decal_next * 20
	var a := randf() * TAU
	var c := cos(a) * size
	var s := sin(a) * size
	_decal_buffer[o] = c; _decal_buffer[o + 1] = 0; _decal_buffer[o + 2] = -s; _decal_buffer[o + 3] = at.x
	_decal_buffer[o + 4] = 0; _decal_buffer[o + 5] = 1; _decal_buffer[o + 6] = 0; _decal_buffer[o + 7] = at.y + 0.02 + randf() * 0.01
	_decal_buffer[o + 8] = s; _decal_buffer[o + 9] = 0; _decal_buffer[o + 10] = c; _decal_buffer[o + 11] = at.z
	_decal_buffer[o + 12] = 1; _decal_buffer[o + 13] = 1; _decal_buffer[o + 14] = 1; _decal_buffer[o + 15] = 1
	_decal_buffer[o + 16] = randf() * 100.0; _decal_buffer[o + 17] = big; _decal_buffer[o + 18] = 0; _decal_buffer[o + 19] = 0
	_decal_next = (_decal_next + 1) % max_decals
	_decals.multimesh.visible_instance_count = mini(max_decals, maxi(_decals.multimesh.visible_instance_count, _decal_next if _decal_next > 0 else max_decals))
	_decals_dirty = true

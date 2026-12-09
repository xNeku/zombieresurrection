class_name ZombieRenderer
extends Node3D
## Dibuja TODOS los zombis con su modelo 3D horneado a VAT (zombie_vat.gdshader): dos MultiMesh por tipo, una
## llamada de dibujo cada uno aunque haya miles.
##   - Solo los que salen en pantalla (más un margen).
##   - Los `detailed_max` más cercanos al centro con el modelo completo y sombra; el resto con el ligero y sin sombra.
## Lee la horda (ZombieHorde: tablas, sin nodos) y los élites y jefes (nodos Zombie).

@export var capacity := 2600
@export var vat_material: ShaderMaterial
@export var director: RoundDirector
@export var horde: ZombieHorde
@export var camera: Camera3D
## Segundos de mezcla al cambiar de animación.
@export var blend_time := 0.18
## Cuántos zombis como mucho con el modelo completo (y sombra).
@export var detailed_max := 250
## Margen (m) fuera de la pantalla que también se dibuja.
@export var screen_margin := 3.0

var _detail_radius := 30.0
var _sets := {} # ZombieType -> [MultiMeshInstance3D completo, ligero]


func _make(type: ZombieType, lod: bool) -> MultiMeshInstance3D:
	var scene := type.vat_lod_scene if lod else type.vat_scene
	var source := scene.instantiate()
	var mesh := (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	source.free()
	var material := vat_material.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"pos_hi", type.vat_lod_pos_hi if lod else type.vat_pos_hi)
	material.set_shader_parameter(&"pos_lo", type.vat_lod_pos_lo if lod else type.vat_pos_lo)
	material.set_shader_parameter(&"normals", type.vat_lod_normals if lod else type.vat_normals)
	material.set_shader_parameter(&"bounds_min", type.vat_lod_min if lod else type.vat_min)
	material.set_shader_parameter(&"bounds_max", type.vat_lod_max if lod else type.vat_max)
	material.set_shader_parameter(&"tint", type.tint)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	# con colores por instancia (blancos): sin ellos, en Compatibility el color del vértice llega mal
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if lod else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)
	return mmi


func _set_for(type: ZombieType) -> Array:
	if not _sets.has(type):
		var hi := PackedFloat32Array()
		var lo := PackedFloat32Array()
		hi.resize(capacity * 20)
		lo.resize(capacity * 20)
		_sets[type] = [_make(type, false), _make(type, true), hi, lo, 0, 0]
	return _sets[type]


func _process(_delta: float) -> void:
	if director == null or camera == null:
		return
	# rectángulo de la pantalla en el suelo (coordenadas de cámara)
	var right := camera.global_basis.x
	var up := camera.global_basis.y
	var eye := camera.global_position
	var view := get_viewport().get_visible_rect().size
	var half_w := camera.size * view.x / maxf(1.0, view.y) * 0.5 + screen_margin
	var half_h := camera.size * 0.5 + screen_margin
	var center_r := eye.dot(right)
	var center_u := eye.dot(up)
	var focus := eye - camera.global_basis.z * (eye.y / maxf(0.1, camera.global_basis.z.y))
	for type: ZombieType in _sets:
		var set: Array = _sets[type]
		var hi: PackedFloat32Array = set[2]
		var lo: PackedFloat32Array = set[3]
		if hi.size() != capacity * 20:
			hi.resize(capacity * 20)
			lo.resize(capacity * 20)
		set[4] = 0
		set[5] = 0
	var detailed := 0
	var r2 := _detail_radius * _detail_radius
	var now := horde.now if horde else 0.0
	if horde:
		for k in horde.active.size():
			var i := horde.active[k]
			var x := horde.px[i]
			var y := horde.py[i]
			var z := horde.pz[i]
			var p := Vector3(x, y, z)
			if absf(p.dot(right) - center_r) > half_w or absf(p.dot(up) - center_u) > half_h + 2.0:
				continue
			var type := horde.type_of(i)
			var near := (x - focus.x) * (x - focus.x) + (z - focus.z) * (z - focus.z) < r2
			if near:
				detailed += 1
			var flags := (2.0 if horde.burn_until[i] > now else 0.0) + (0.99 if horde.flash_until[i] > now else 0.0)
			var a := horde.anim[i]
			var pa := horde.prev_anim[i]
			_put(_set_for(type), near, type, p.x, p.y - horde.rise_of(i) * 1.9 * type.scale, p.z, horde.yaw[i],
					type.vat_frame(a, horde.anim_time(i)), type.vat_frame(pa, horde.prev_time(i)),
					clampf((now - horde.switch_t[i]) / blend_time, 0.0, 1.0), roundf(horde.alpha_of(i) * 10.0) * 4.0 + flags)
	for zombie: Zombie in director.zombies.values():
		if is_instance_valid(zombie) and zombie.type.vat_scene:
			var p := zombie.get_global_transform_interpolated().origin
			var type := zombie.type
			_put(_set_for(type), true, type, p.x, p.y - zombie.rise * 1.9 * type.scale, p.z, zombie.yaw,
					type.vat_frame(zombie.anim, zombie.anim_time), type.vat_frame(zombie.prev_anim, zombie.prev_time),
					clampf(zombie.blend / blend_time, 0.0, 1.0),
					roundf(zombie.alpha * 10.0) * 4.0 + (2.0 if zombie.burning > 0.0 else 0.0) + minf(zombie.flash, 0.99))
	for type: ZombieType in _sets:
		var set: Array = _sets[type]
		for lod in 2:
			var mmi: MultiMeshInstance3D = set[lod]
			var n: int = set[4 + lod]
			if n > 0:
				RenderingServer.multimesh_set_buffer(mmi.multimesh.get_rid(), set[2 + lod])
			mmi.multimesh.visible_instance_count = n
	# el radio de detalle se ajusta solo para que haya unos `detailed_max` zombis con el modelo completo
	_detail_radius = clampf(_detail_radius * (0.95 if detailed > detailed_max else 1.02), 6.0, 60.0)


func _put(set: Array, near: bool, type: ZombieType, x: float, y: float, z: float, yaw: float, frame: float, prev: float,
		blend: float, w: float) -> void:
	var lod := 0 if near else 1
	var n: int = set[4 + lod]
	if n >= capacity:
		return
	var buffer: PackedFloat32Array = set[2 + lod]
	var s := type.scale
	var c := cos(yaw) * s
	var si := sin(yaw) * s
	var o := n * 20
	buffer[o] = c; buffer[o + 1] = 0.0; buffer[o + 2] = si; buffer[o + 3] = x
	buffer[o + 4] = 0.0; buffer[o + 5] = s; buffer[o + 6] = 0.0; buffer[o + 7] = y
	buffer[o + 8] = -si; buffer[o + 9] = 0.0; buffer[o + 10] = c; buffer[o + 11] = z
	buffer[o + 12] = 1.0; buffer[o + 13] = 1.0; buffer[o + 14] = 1.0; buffer[o + 15] = 1.0
	buffer[o + 16] = frame; buffer[o + 17] = prev; buffer[o + 18] = blend; buffer[o + 19] = w
	set[4 + lod] = n + 1

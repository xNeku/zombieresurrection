class_name ZombieRenderer
extends Node3D
## Dibuja TODOS los zombis con sprites: un MultiMesh por hoja de sprites (una llamada de dibujo por tipo de zombi,
## da igual que haya 10 o 300) y otro para las sombras redondas. Cada frame copia de cada zombi su posición,
## fotograma, destello y opacidad (ver zombie_sprite.gdshader).

## Zombis por hoja como máximo.
@export var capacity := 320
@export var sprite_material: ShaderMaterial
@export var shadow_material: Material
@export var director: RoundDirector
@export var camera: GroupCamera3D

var _sheets := {} # Texture2D -> MultiMeshInstance3D
var _shadows: MultiMeshInstance3D


func _ready() -> void:
	_shadows = _make_multimesh(_shadow_mesh(), shadow_material, false, false)


func _make_multimesh(mesh: Mesh, material: Material, custom: bool, colors: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	mm.custom_aabb = AABB(Vector3(-2000, -50, -2000), Vector3(4000, 100, 4000))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _shadow_mesh() -> Mesh:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 0.7)
	return plane


func _sheet(type: ZombieType) -> MultiMeshInstance3D:
	if not _sheets.has(type.sheet):
		var quad := QuadMesh.new()
		var material := sprite_material.duplicate() as ShaderMaterial
		material.set_shader_parameter(&"sheet", type.sheet)
		material.set_shader_parameter(&"grid", Vector2(type.layout.columns(), type.layout.rows()))
		material.set_shader_parameter(&"frame_meters", Vector2(type.layout.frame_size) / type.layout.pixels_per_meter)
		material.set_shader_parameter(&"feet_v", type.layout.feet_v)
		_sheets[type.sheet] = _make_multimesh(quad, material, true, true)
	return _sheets[type.sheet]


func _process(_delta: float) -> void:
	if director == null:
		return
	var cam_yaw := deg_to_rad(camera.yaw_degrees) if camera else deg_to_rad(45.0)
	var by_sheet := {}
	for zombie: Zombie in director.zombies.values():
		if is_instance_valid(zombie) and zombie.type.sheet:
			if not by_sheet.has(zombie.type.sheet):
				by_sheet[zombie.type.sheet] = []
			(by_sheet[zombie.type.sheet] as Array).append(zombie)
	var shadows := PackedFloat32Array()
	shadows.resize(capacity * 12)
	var shadow_count := 0
	for sheet: Texture2D in _sheets:
		if not by_sheet.has(sheet):
			(_sheets[sheet] as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	for sheet: Texture2D in by_sheet:
		var list: Array = by_sheet[sheet]
		var mmi := _sheet((list[0] as Zombie).type)
		var buffer := PackedFloat32Array()
		buffer.resize(capacity * 20)
		var n := 0
		for zombie: Zombie in list:
			if n >= capacity:
				break
			var p := zombie.get_global_transform_interpolated().origin
			var s := zombie.type.scale
			var layout := zombie.type.layout
			var anim := layout.anims[zombie.anim]
			var frame := int(zombie.anim_time * anim.fps)
			frame = frame % anim.frames if anim.loop else mini(frame, anim.frames - 1)
			var rel := rad_to_deg(zombie.yaw - cam_yaw)
			var dir := posmod(roundi((180.0 - rel) / (360.0 / layout.directions)), layout.directions)
			var o := n * 20
			buffer[o] = s; buffer[o + 3] = p.x
			buffer[o + 5] = s; buffer[o + 7] = p.y
			buffer[o + 10] = s; buffer[o + 11] = p.z
			var tint := zombie.type.tint
			buffer[o + 12] = tint.r; buffer[o + 13] = tint.g; buffer[o + 14] = tint.b; buffer[o + 15] = 1.0 - clampf(zombie.burning, 0.0, 1.0)
			buffer[o + 16] = (zombie.anim * layout.directions + dir) * layout.columns() + frame
			buffer[o + 17] = zombie.flash; buffer[o + 18] = zombie.alpha; buffer[o + 19] = zombie.rise
			n += 1
			if zombie.alpha > 0.5 and zombie.rise < 0.5 and shadow_count < capacity:
				var so := shadow_count * 12
				var ss := s * 1.1
				shadows[so] = ss; shadows[so + 5] = 1.0; shadows[so + 10] = ss
				shadows[so + 3] = p.x; shadows[so + 7] = p.y + 0.03; shadows[so + 11] = p.z
				shadow_count += 1
		RenderingServer.multimesh_set_buffer(mmi.multimesh.get_rid(), buffer)
		mmi.multimesh.visible_instance_count = n
	if shadow_count > 0:
		RenderingServer.multimesh_set_buffer(_shadows.multimesh.get_rid(), shadows)
	_shadows.multimesh.visible_instance_count = shadow_count

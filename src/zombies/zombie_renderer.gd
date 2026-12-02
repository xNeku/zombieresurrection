class_name ZombieRenderer
extends Node3D
## Dibuja TODOS los zombis: un MultiMesh por tipo de zombi con su modelo 3D horneado a VAT (zombie_vat.gdshader),
## una llamada de dibujo por tipo aunque haya 300. Cada frame copia de cada zombi su posición, giro, tamaño, fotograma
## (y el de la animación anterior para mezclarlas), destello, fuego y opacidad.

## Zombis por tipo como máximo.
@export var capacity := 320
@export var vat_material: ShaderMaterial
@export var director: RoundDirector
## Segundos de mezcla al cambiar de animación.
@export var blend_time := 0.18

var _multimeshes := {} # ZombieType -> MultiMeshInstance3D


func _multimesh(type: ZombieType) -> MultiMeshInstance3D:
	if _multimeshes.has(type):
		return _multimeshes[type]
	var source := type.vat_scene.instantiate()
	var mesh := (source.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
	source.free()
	var material := vat_material.duplicate() as ShaderMaterial
	material.set_shader_parameter(&"pos_hi", type.vat_pos_hi)
	material.set_shader_parameter(&"pos_lo", type.vat_pos_lo)
	material.set_shader_parameter(&"normals", type.vat_normals)
	material.set_shader_parameter(&"bounds_min", type.vat_min)
	material.set_shader_parameter(&"bounds_max", type.vat_max)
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
	add_child(mmi)
	_multimeshes[type] = mmi
	return mmi


func _process(_delta: float) -> void:
	if director == null:
		return
	var by_type := {}
	for zombie: Zombie in director.zombies.values():
		if is_instance_valid(zombie) and zombie.type.vat_scene:
			if not by_type.has(zombie.type):
				by_type[zombie.type] = []
			(by_type[zombie.type] as Array).append(zombie)
	for type: ZombieType in _multimeshes:
		if not by_type.has(type):
			(_multimeshes[type] as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	for type: ZombieType in by_type:
		var list: Array = by_type[type]
		var mmi := _multimesh(type)
		var buffer := PackedFloat32Array()
		buffer.resize(capacity * 20)
		var n := 0
		for zombie: Zombie in list:
			if n >= capacity:
				break
			var p := zombie.get_global_transform_interpolated().origin
			var s := type.scale
			var c := cos(zombie.yaw) * s
			var si := sin(zombie.yaw) * s
			var o := n * 20
			# giro en Y y tamaño; se hunde en el suelo al salir (`rise`)
			buffer[o] = c; buffer[o + 1] = 0.0; buffer[o + 2] = si; buffer[o + 3] = p.x
			buffer[o + 4] = 0.0; buffer[o + 5] = s; buffer[o + 6] = 0.0; buffer[o + 7] = p.y - zombie.rise * 1.9 * s
			buffer[o + 8] = -si; buffer[o + 9] = 0.0; buffer[o + 10] = c; buffer[o + 11] = p.z
			buffer[o + 12] = 1.0; buffer[o + 13] = 1.0; buffer[o + 14] = 1.0; buffer[o + 15] = 1.0
			buffer[o + 16] = type.vat_frame(zombie.anim, zombie.anim_time)
			buffer[o + 17] = type.vat_frame(zombie.prev_anim, zombie.prev_time)
			buffer[o + 18] = clampf(zombie.blend / blend_time, 0.0, 1.0)
			buffer[o + 19] = roundf(zombie.alpha * 10.0) * 4.0 + (2.0 if zombie.burning > 0.0 else 0.0) + minf(zombie.flash, 0.99)
			n += 1
		RenderingServer.multimesh_set_buffer(mmi.multimesh.get_rid(), buffer)
		mmi.multimesh.visible_instance_count = n

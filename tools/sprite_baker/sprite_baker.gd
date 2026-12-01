extends Node3D
## Horneador de sprites: renderiza cada modelo 3D de zombi con todas las animaciones de `layout` en 8 direcciones,
## vistos desde la cámara del juego (30° desde el suelo), y guarda una hoja PNG por modelo.
## Así cientos de zombis cuestan como cientos de rectángulos (ver ZombieRenderer).
##
## Uso (necesita pantalla, en un servidor con xvfb-run):
##   godot --path . --rendering-driver opengl3 res://tools/sprite_baker/sprite_baker.tscn
## Al acabar sale solo. Vuelve a hornear si cambias un modelo, la ropa o `zombie_layout.tres`.

@export var layout: SpriteSheetLayout
## Nombre del PNG -> modelo 3D.
@export var models := {}
@export_dir var output_dir := "res://assets/sprites/zombies"
## Ángulo de la cámara del juego (FollowCamera).
@export var pitch_degrees := 30.0

var _preview_arms := Vector3.INF

@onready var viewport: SubViewport = $Viewport
@onready var camera: Camera3D = $Viewport/Camera
@onready var holder: Node3D = $Viewport/Holder


func _ready() -> void:
	viewport.size = layout.frame_size
	var height := layout.frame_size.y / layout.pixels_per_meter
	camera.size = height
	var pitch := deg_to_rad(pitch_degrees)
	# los pies (origen) tienen que caer en feet_v del fotograma
	var look := Vector3(0, (layout.feet_v - 0.5) * height / cos(pitch), 0)
	camera.look_at_from_position(look + Vector3(0, sin(pitch), cos(pitch)) * 20.0, look, Vector3.UP)
	RenderingServer.global_shader_parameter_set(&"light_bands", 3.0)
	await get_tree().process_frame
	# `-- --preview=x,y,z` prueba un giro de brazos: hornea solo "walk" del primer modelo en preview.png
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preview="):
			var v := arg.trim_prefix("--preview=").split_floats(",")
			_preview_arms = Vector3(v[0], v[1], v[2])
			var anims: Array[SpriteAnim] = [layout.anims[1]]
			layout = layout.duplicate()
			layout.anims = anims
			await _bake("preview", models.values()[0])
			get_tree().quit()
			return
	for sheet_name: String in models:
		await _bake(sheet_name, models[sheet_name])
	get_tree().quit()


func _bake(sheet_name: String, scene: PackedScene) -> void:
	var model := scene.instantiate() as Avatar3D
	holder.add_child(model)
	await get_tree().process_frame
	var poser := model.find_children("*", "ZombiePoser", true, false)
	var zombie_poser: ZombiePoser = poser[0] if not poser.is_empty() else null
	if zombie_poser:
		zombie_poser.sway_degrees = 0.0
		if _preview_arms != Vector3.INF:
			zombie_poser.bone_offsets["LeftUpperArm"] = _preview_arms
			zombie_poser.bone_offsets["RightUpperArm"] = _preview_arms * Vector3(1, -1, -1)
	var size := layout.frame_size
	var sheet := Image.create_empty(size.x * layout.columns(), size.y * layout.rows(), false, Image.FORMAT_RGBA8)
	var player := model.animation_player
	for a in layout.anims.size():
		var anim := layout.anims[a]
		if not player.has_animation(anim.clip):
			push_error("Falta la animación %s" % anim.clip)
			continue
		var clip := player.get_animation(anim.clip)
		if zombie_poser:
			zombie_poser.strength = anim.zombie_pose
		for dir in layout.directions:
			# dirección 0 = mirando a la cámara; sentido horario visto desde arriba
			model.rotation.y = -dir * TAU / layout.directions
			for f in anim.frames:
				var t := lerpf(anim.clip_start, anim.clip_end, float(f) / (anim.frames if anim.loop else maxi(1, anim.frames - 1)))
				player.play(anim.clip)
				player.seek(t * clip.length, true)
				player.pause()
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				var image := viewport.get_texture().get_image()
				image.convert(Image.FORMAT_RGBA8)
				sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(f * size.x, (a * layout.directions + dir) * size.y))
	var path := output_dir.path_join(sheet_name + ".png")
	sheet.save_png(ProjectSettings.globalize_path(path))
	print("Hoja horneada: ", path, " ", sheet.get_size())
	model.queue_free()
	await get_tree().process_frame

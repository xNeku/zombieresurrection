extends Node
## Captura de pantalla del juego para revisar el aspecto (no es parte del juego).
##   godot --path . res://tools/capture/capture.tscn -- --out=/ruta/foto.png [--zombies=40] [--at=x,z] [--wait=6]

const GAME := preload("res://src/game/game.tscn")


func _ready() -> void:
	var args := {"out": "user://capture.png", "zombies": "40", "at": "0,4", "wait": "6", "round": "3"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	Net.mode = Net.Mode.SOLO
	var game := GAME.instantiate() as Game
	if args.has("map"): # --map=res://src/map/lugo/lugo.tscn
		game.use_map(load(args.map) as PackedScene)
	add_child(game)
	if args.has("zoom"): # alto visible en metros
		game.camera.zoom_default = float(args.zoom)
		game.camera.zoom_max = maxf(game.camera.zoom_max, float(args.zoom))
		game.camera.size = float(args.zoom)
	game.director._timer = 0.3
	await get_tree().create_timer(1.0).timeout
	var player := game.players_root.get_child(0) as Player
	var at: PackedFloat64Array = (args.at as String).split_floats(",")
	player.global_position = Vector3(at[0], 0.2, at[1])
	player.max_health = 1e9 # que no muera mientras se hace la foto
	player._recompute_stats()
	player.health = player.health_max
	game.director.round_number = int(args.round) - 1
	game.director._timer = 0.1
	if args.has("city_height"): # escala de altura de la ciudad (pruebas de Lugo)
		(game.map.get_node(^"City") as Node3D).scale.y = float(args.city_height)
	if args.has("start"): # empieza esa ronda de verdad (cantidad, vida, marea...)
		game.director._begin_round()
	await get_tree().create_timer(0.5).timeout
	for i in int(args.zombies):
		var ring := args.has("ring")
		var angle := (TAU * i / int(args.zombies)) if ring else randf() * TAU
		var p := player.global_position + Vector3(cos(angle), 0, sin(angle)) * (5.0 if ring else randf_range(4.0, 11.0))
		game.horde.spawn(randi() % 3, p, 99999.0, randf_range(1.0, 3.5), -1)
	if int(args.zombies) > 0 and not args.has("ring"):
		game.director._spawn_zombie(8999, 3, player.global_position + Vector3(6, 0, -6), 99999.0, 2.0, NodePath()) # élite (nodo)
	if args.has("offer"):
		var pool: Array[BuffData] = game.director.mythic_buff_pool if args.offer == "mythic" else game.director.buff_pool
		player.offer_buffs(game.director._pick_buffs(pool, player.buffs, 3))
	await get_tree().create_timer(float(args.wait)).timeout
	for i in (0 if args.has("ring") else 6):
		player.aim_dir = Vector3(-1, 0, -0.3).normalized()
		player._fire_cooldown = 0.0
		player._shoot(player.current_weapon())
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args.out)
	print("CAPTURA ", args.out)
	get_tree().quit()

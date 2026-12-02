extends Node
## Rendimiento: N zombis persiguiendo al jugador por el mapa (IA, caminos, física y dibujo VAT).
##   godot --headless --path . --fixed-fps 60 res://tests/perf_test.tscn -- --zombies=150
## Imprime el tiempo de CPU por frame (proceso + física). Con pantalla (sin --headless) mide también el dibujo.

const GAME := preload("res://src/game/game.tscn")


func _ready() -> void:
	var count := 150
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--zombies="):
			count = int(arg.trim_prefix("--zombies="))
	Net.mode = Net.Mode.SOLO
	var game := GAME.instantiate() as Game
	add_child(game)
	game.director.phase = RoundDirector.Phase.WAITING # sin rondas: solo los que creamos aquí
	await get_tree().create_timer(0.5).timeout
	var player := game.players_root.get_child(0) as Player
	player.max_health = 1e9
	player._recompute_stats()
	player.health = player.health_max
	game.director.round_number = 12
	for i in count:
		# dentro de la plaza (la zona de inicio), como en una partida
		game.director._spawn_zombie(i + 1, randi() % 3, Vector3(randf_range(-20, 20), 0, randf_range(-20, 20)),
				500.0, randf_range(1.2, 5.0), NodePath())
	for z in game.director.alive_zombies():
		z.rise = 0.0
		z.state = Zombie.State.CHASE
	await get_tree().create_timer(1.0).timeout
	if "--no-shape" in OS.get_cmdline_user_args():
		for z in game.director.alive_zombies():
			z.get_node("Collision").disabled = true
			PhysicsServer3D.body_set_space(z.get_rid(), RID())
	if "--frozen" in OS.get_cmdline_user_args():
		for z in game.director.alive_zombies():
			z.set_physics_process(false)
	if "--no-player" in OS.get_cmdline_user_args():
		player.set_physics_process(false)
	var total := 0.0
	var physics := 0.0
	var frames := 300
	var t0 := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		total += Performance.get_monitor(Performance.TIME_PROCESS)
		physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("  frame real: %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0 / frames))
	print("PERF zombis=%d  proceso=%.2f ms  física=%.2f ms  dibujos=%d" % [game.director.alive_zombies().size(), total / frames * 1000.0,
			physics / frames * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("  objetos activos=%d  pares=%d  islas=%d  nodos=%d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	get_tree().quit()

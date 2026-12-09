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
	var horde := game.horde
	for i in count:
		# repartidos por la plaza y alrededores (zonas abiertas y cerradas: el campo de rumbos llega a todas)
		horde.spawn(randi() % 3, Vector3(randf_range(-40, 40), 0, randf_range(-40, 40)), 500.0, randf_range(1.2, 5.0), -1)
	await get_tree().create_timer(1.6).timeout
	for k in horde.active.size():
		horde.state[horde.active[k]] = ZombieHorde.State.CHASE
	await get_tree().create_timer(1.0).timeout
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
	print("PERF zombis=%d  proceso=%.2f ms  física=%.2f ms  dibujos=%d" % [game.director.alive_count(), total / frames * 1000.0,
			physics / frames * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("  objetos activos=%d  pares=%d  islas=%d  nodos=%d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS),
			Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT),
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	get_tree().quit()

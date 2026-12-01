extends Node
## Test de red: dos copias del juego (host y cliente) en el mismo ordenador.
##   godot --headless --path . res://tests/net_test.tscn -- --role=host --port=7795 &
##   godot --headless --path . res://tests/net_test.tscn -- --role=client --port=7795
## El cliente ve los zombis del host, les dispara, recibe puntos y compra una puerta que se abre en los dos.

const GAME := preload("res://src/game/game.tscn")

var role := "host"
var port := 7795


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--port="):
			port = int(arg.trim_prefix("--port="))
	Net.mode = Net.Mode.HOST if role == "host" else Net.Mode.JOIN
	Net.port = port
	Net.address = "127.0.0.1"
	var game := GAME.instantiate() as Game
	add_child(game)
	game.director.first_delay = 1.0
	game.director._timer = 1.0
	if role == "host":
		await _host(game)
	else:
		await _client(game)


func _host(game: Game) -> void:
	var door := game.map.get_node("Interact/Door2") as BuyDoor
	for i in 600:
		await get_tree().create_timer(0.1).timeout
		if door.is_open and game.players_root.get_child_count() == 2:
			await get_tree().create_timer(3.0).timeout # que el cliente termine antes de cerrar
			print("NET HOST OK")
			get_tree().quit(0)
			return
	print("NET HOST FAIL (jugadores %d, puerta %s)" % [game.players_root.get_child_count(), door.is_open])
	get_tree().quit(1)


func _client(game: Game) -> void:
	var me: Player = null
	for i in 200:
		await get_tree().create_timer(0.1).timeout
		me = game.players_root.get_node_or_null("%d_0" % multiplayer.get_unique_id()) as Player
		if me and game.players_root.get_child_count() == 2:
			break
	if me == null:
		_fail("no aparece mi jugador")
		return
	print("  ok   mi jugador y el del host")
	for i in 150:
		await get_tree().create_timer(0.1).timeout
		if not game.director.alive_zombies().is_empty():
			break
	if game.director.alive_zombies().is_empty():
		_fail("no llegan zombis")
		return
	print("  ok   llegan los zombis del host (%d)" % game.director.alive_zombies().size())
	var zombie := game.director.alive_zombies()[0]
	var start := zombie.global_position
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(zombie) and zombie.global_position.distance_to(start) < 0.05 and zombie.rise <= 0.0:
		print("  aviso: el zombi no se ha movido")
	var points := me.points
	for i in 40:
		if game.director.alive_zombies().is_empty():
			await get_tree().create_timer(0.2).timeout
			continue
		var target := game.director.alive_zombies()[0]
		var to := target.global_position - me.global_position
		to.y = 0.0
		target.request_hit(30.0, String(me.name), to.normalized(), 0.1, Zombie.HIT_BULLET)
		await get_tree().create_timer(0.1).timeout
		if me.points > points:
			break
	if me.points <= points:
		_fail("disparar no da puntos (%d)" % me.points)
		return
	print("  ok   el host da puntos por los golpes (%d)" % me.points)
	me.points = 5000
	var door := game.map.get_node("Interact/Door2") as BuyDoor
	door.interact(me)
	for i in 50:
		await get_tree().create_timer(0.1).timeout
		if door.is_open:
			break
	if not door.is_open:
		_fail("la puerta no se abre")
		return
	print("  ok   la puerta se abre en los dos")
	print("NET CLIENT OK")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit(0)


func _fail(why: String) -> void:
	print("NET CLIENT FAIL: " + why)
	get_tree().quit(1)

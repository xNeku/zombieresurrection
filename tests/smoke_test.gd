extends Node
## Test de humo: carga la partida en solo y comprueba lo básico de punta a punta.
##   godot --headless --path . res://tests/smoke_test.tscn     -> "SMOKE OK"

const GAME := preload("res://src/game/game.tscn")

var _failed := false


func _ready() -> void:
	Net.mode = Net.Mode.SOLO
	var game := GAME.instantiate() as Game
	add_child(game)
	game.director.first_delay = 0.5
	game.director._timer = 0.5
	await _frames(10)
	var player := game.players_root.get_child(0) as Player
	_check(player != null, "hay jugador")
	_check(player.current_weapon() != null and player.current_weapon().data.id == &"pistol", "empieza con pistola")
	_check(player.points == 500, "empieza con 500 puntos")
	# ronda 1: salen zombis
	await _seconds(4.0)
	_check(game.director.round_number == 1, "empieza la ronda 1 (ronda %d)" % game.director.round_number)
	var horde := game.horde
	_check(horde.count > 0, "salen zombis (%d)" % horde.count)
	# disparar a un zombi que está delante (la horda: sin nodos)
	var slot := horde.active[0]
	var before := horde.health[slot]
	for i in 8:
		if not horde.is_alive(slot):
			break
		horde.px[slot] = player.global_position.x
		horde.pz[slot] = player.global_position.z - 4.0
		horde.state[slot] = ZombieHorde.State.CHASE
		await _frames(1)
		player._fire_cooldown = 0.0
		player.aim_dir = Vector3(0, 0, -1)
		player._shoot(player.current_weapon())
		await _frames(1)
	_check(not horde.is_alive(slot) or horde.health[slot] < before, "las balas hacen daño")
	_check(player.points > 500, "dar a zombis da puntos (%d)" % player.points)
	# cuchillo
	await _seconds(1.0)
	if horde.count > 0:
		var other := -1
		for k in horde.active.size():
			if horde.is_alive(horde.active[k]):
				other = horde.active[k]
				break
		if other >= 0:
			horde.px[other] = player.global_position.x
			horde.pz[other] = player.global_position.z - 1.2
			await _frames(2) # la horda recoloca su rejilla al empezar su frame
			var hp := horde.health[other]
			player.aim_dir = Vector3(0, 0, -1)
			player._melee()
			await _frames(1)
			_check(not horde.is_alive(other) or horde.health[other] < hp, "el cuchillo hace daño")
	# comprar una puerta
	player.points = 20000
	var door := game.map.get_node("Interact/Door1") as BuyDoor
	door.interact(player)
	await _frames(3)
	_check(door.is_open, "se abre la puerta")
	_check(game.director._zones.has("calle"), "se abre la zona")
	# bebida (Segundo Aliento no necesita corriente)
	var machine: PerkMachine = null
	for node in game.map.get_node("Interact").get_children():
		if node is PerkMachine and not (node as PerkMachine).perk.needs_power:
			machine = node
	machine.interact(player)
	_check(player.perks.size() == 1, "se bebe la bebida")
	# corriente y una bebida que la necesita
	game.director.set_power(true)
	for node in game.map.get_node("Interact").get_children():
		if node is PerkMachine and (node as PerkMachine).perk.id == &"toro":
			node.interact(player)
	_check(player.health_max > 200.0, "Sangre de Toro sube la vida (%d)" % player.health_max)
	# caja
	var box: MysteryBox = null
	for node in game.get_tree().get_nodes_in_group(&"box_spots"):
		if (node as MysteryBox).active:
			box = node
	_check(box != null, "hay una caja activa")
	box.interact(player)
	await _seconds(box.roll_time + 0.4)
	_check(box.phase in [MysteryBox.Phase.OFFER, MysteryBox.Phase.SKULL], "la caja da un arma")
	if box.phase == MysteryBox.Phase.OFFER:
		box.interact(player)
		_check(player.weapons.size() == 2, "coges el arma de la caja")
	# bufos
	player.offer_buffs(game.director._pick_buffs(game.director.buff_pool, player.buffs, 3))
	_check(player.offer.size() == 3, "se ofrecen 3 bufos")
	player.choose_buff(0)
	_check(player.buffs.size() == 1 and player.offer.is_empty(), "se elige un bufo")
	# Forja: dejas el arma, se forja y la recoges mejorada
	var forge: UpgradeForge = null
	for node in game.map.get_node("Interact").get_children():
		if node is UpgradeForge:
			forge = node
	player.points = 20000
	var forged_id := player.current_weapon().data.id
	forge.interact(player)
	_check(forge.phase == UpgradeForge.Phase.FORGING, "la Forja se pone a trabajar")
	await _seconds(4.2)
	_check(forge.phase == UpgradeForge.Phase.READY, "la Forja termina")
	forge.interact(player)
	_check(player.has_weapon(WeaponCatalog.find(String(forged_id))) and player.has_weapon(WeaponCatalog.find(String(forged_id))).upgraded, "recoges el arma forjada")
	# bufo mítico: doble bala (más balas por disparo)
	player.offer_buffs(game.director._pick_buffs(game.director.mythic_buff_pool, player.buffs, 3))
	_check(player.offer.size() == 3 and player.offer[0].rarity == BuffData.Rarity.MYTHIC, "se ofrecen bufos míticos")
	player.offer = [load("res://src/buffs/mythic/lluvia.tres")]
	player.choose_buff(0)
	_check(player.stat("extra_bullets") == 2.0, "Lluvia de Plomo: dos balas más")
	_check(game.director.difficulty.bonus(5) > 0 and game.director.difficulty.bonus(4) == 0, "botín cada 5 rondas")
	# granada
	player.grenades = 1
	player._throw_grenade()
	await _seconds(2.0)
	# caer y morir: fin de partida en solo (sin Segundo Aliento)
	player.perks.clear()
	player.buffs.clear() # sin bufos al azar que den autorrevivir
	player._phoenix = 0
	player._recompute_stats()
	player._invulnerable = 0.0
	player.take_damage(9999.0, player.global_position)
	_check(player.state == Player.State.DOWNED, "el jugador cae")
	player.bleed_left = 0.01
	await _seconds(0.3)
	_check(player.state == Player.State.DEAD, "se desangra (estado %d, sangre %.2f, autorrevivir %d)" % [player.state, player.bleed_left, player._self_revives])
	await _frames(5)
	_check(game.director.phase == RoundDirector.Phase.GAME_OVER, "fin de partida")
	print("SMOKE FAIL" if _failed else "SMOKE OK")
	get_tree().quit(1 if _failed else 0)


func _check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FALLO ") + what)
	if not ok:
		_failed = true


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(t: float) -> void:
	await get_tree().create_timer(t).timeout

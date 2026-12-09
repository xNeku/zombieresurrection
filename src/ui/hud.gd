class_name HUD
extends CanvasLayer
## Interfaz de la partida (estilo Diablo 2): ronda arriba a la izquierda, marcador a la derecha, avisos en el
## centro y un panel por cada jugador de este ordenador abajo (orbe de vida, munición, puntos, bebidas, bufos).

@export var panel_scene: PackedScene
@export var offer_scene: PackedScene
@export var card_scene: PackedScene
@export var director: RoundDirector

@onready var round_label: Label = %Round
@onready var effects: Label = %Effects
@onready var scoreboard: VBoxContainer = %Scoreboard
@onready var announce_label: Label = %Announce
@onready var announce_player: AnimationPlayer = %AnnouncePlayer
@onready var panels: HBoxContainer = %Panels
@onready var boss_box: Control = %BossBox
@onready var boss_name: Label = %BossName
@onready var boss_bar: ProgressBar = %BossBar
@onready var vote_box: Control = %VoteBox
@onready var vote_cards: HBoxContainer = %VoteCards
@onready var vote_timer: Label = %VoteTimer
@onready var offers: VBoxContainer = %Offers
@onready var flash_rect: ColorRect = %Flash
@onready var game_over: Control = %GameOver
@onready var game_over_label: Label = %GameOverLabel
@onready var pause_menu: Control = %PauseMenu
@onready var join_hint: Label = %JoinHint
## Datos de rendimiento (F3): FPS, tiempos, dibujo, luces y zombis.
@onready var debug_label: Label = %Debug
@export var light_culler: LightCuller

var _refresh := 0.0
var _round_shown := -1


func _ready() -> void:
	Events.local_player_added.connect(_add_panel)
	Events.announce.connect(announce)
	Events.round_started.connect(func(_r: int) -> void: _round_shown = -1)
	%Resume.pressed.connect(func() -> void: pause_menu.visible = false)
	%Leave.pressed.connect(func() -> void: Net.leave())
	%BackToMenu.pressed.connect(func() -> void: Net.leave())
	flash_rect.color.a = 0.0


func _add_panel(player: Player) -> void:
	var panel := panel_scene.instantiate() as PlayerPanel
	panels.add_child(panel)
	panel.set_player(player)
	player.tree_exited.connect(panel.queue_free)
	var offer := offer_scene.instantiate() as OfferPanel
	offers.add_child(offer)
	offer.set_player(player)
	player.tree_exited.connect(offer.queue_free)


## El ratón está encima de algo de la interfaz (una tarjeta): no se dispara.
func pointer_over_ui() -> bool:
	return get_viewport().gui_get_hovered_control() != null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"debug_overlay"):
		debug_label.visible = not debug_label.visible
	if event.is_action_pressed(&"pause_menu") or (event is InputEventJoypadButton and event.pressed \
			and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START and pause_menu.visible):
		pause_menu.visible = not pause_menu.visible


func announce(text: String, color: Color) -> void:
	announce_label.text = text
	announce_label.add_theme_color_override(&"font_color", color)
	announce_player.stop()
	announce_player.play(&"show")


func flash(color: Color) -> void:
	flash_rect.color = Color(color, 0.7)
	create_tween().tween_property(flash_rect, ^"color:a", 0.0, 0.6)


func show_game_over(round_number: int) -> void:
	game_over.visible = true
	game_over_label.text = "HAS SOBREVIVIDO %d RONDA%s" % [round_number, "" if round_number == 1 else "S"]


func _process(delta: float) -> void:
	_refresh -= delta
	if _refresh > 0.0:
		return
	_refresh = 0.1 # el texto no hace falta cambiarlo a cada frame
	if director.round_number != _round_shown:
		_round_shown = director.round_number
		round_label.text = _roman(director.round_number) if director.round_number > 0 else ""
	var parts := PackedStringArray()
	if director.insta_kill > 0.0:
		parts.append("MATANZA %d" % ceili(director.insta_kill))
	if director.double_points > 0.0:
		parts.append("PUNTOS x2 %d" % ceili(director.double_points))
	if director.fire_sale > 0.0:
		parts.append("LIQUIDACIÓN %d" % ceili(director.fire_sale))
	if director.power_on:
		parts.append("CORRIENTE")
	effects.text = "   ·   ".join(parts)
	_update_scoreboard()
	if debug_label.visible:
		debug_label.text = "FPS %d   (%.1f ms)\nCPU proceso %.1f ms · física %.1f ms\nDibujo: %d llamadas · %d objetos · %dk triángulos\nLuces del mapa encendidas: %s\nZombis vivos: %d" % [
			Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second()),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, str(light_culler.active_lights) if light_culler else "?",
			director.alive_zombies().size()]
	_update_boss()
	_update_vote()
	join_hint.visible = panels.get_child_count() < 4 and not Input.get_connected_joypads().is_empty()


## Números romanos para la ronda (estilo gótico). A partir de 40, cifras.
func _roman(n: int) -> String:
	if n >= 40:
		return str(n)
	var result := ""
	for pair: Array in [[10, "X"], [9, "IX"], [5, "V"], [4, "IV"], [1, "I"]]:
		while n >= pair[0]:
			result += pair[1]
			n -= pair[0]
	return result


func _update_scoreboard() -> void:
	var players := director.players()
	while scoreboard.get_child_count() < players.size():
		var label := Label.new()
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		scoreboard.add_child(label)
	for i in scoreboard.get_child_count():
		var label := scoreboard.get_child(i) as Label
		label.visible = i < players.size()
		if i < players.size():
			var p := players[i]
			var state := "" if p.is_alive() else ("  CAÍDO" if p.state == Player.State.DOWNED else "  MUERTO")
			label.text = "%s   %d%s" % [p.display_name(), p.points, state]
			label.add_theme_color_override(&"font_color", PlayerPanel.COLORS[(p.player_number - 1) % 4])


func _update_boss() -> void:
	var boss: Zombie = null
	for zombie in director.alive_zombies():
		if zombie.type.elite:
			boss = zombie
			if zombie is Boss:
				break
	boss_box.visible = boss != null
	if boss:
		boss_name.text = boss.type.display_name.to_upper()
		boss_bar.max_value = boss.max_health
		boss_bar.value = boss.health


var _vote_shown: Array[BuffData] = []


func _update_vote() -> void:
	vote_box.visible = director.is_voting()
	if not director.is_voting():
		_vote_shown = []
		return
	if director.vote_options != _vote_shown:
		_vote_shown = director.vote_options.duplicate()
		for child in vote_cards.get_children():
			child.queue_free()
		for i in _vote_shown.size():
			var card := card_scene.instantiate() as BuffCard
			vote_cards.add_child(card)
			card.set_buff(_vote_shown[i], str(i + 1), 0)
			card.picked.connect(_vote_click.bind(i))
	var tally := [0, 0, 0]
	for index: int in director.votes.values():
		tally[index] += 1
	for i in vote_cards.get_child_count():
		var card := vote_cards.get_child(i) as BuffCard
		if card.is_node_ready():
			card.key_label.text = "%d   ·   %d voto%s" % [i + 1, tally[i], "" if tally[i] == 1 else "s"]
	vote_timer.text = "%d s" % ceili(director.vote_left)


## Clic en una tarjeta de la votación: vota el jugador de teclado de este ordenador.
func _vote_click(index: int) -> void:
	for player in director.players():
		if player.is_local() and player.input and player.input.is_keyboard() and not director.votes.has(String(player.name)):
			director.cast_vote(player, index)

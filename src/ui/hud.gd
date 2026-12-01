class_name HUD
extends CanvasLayer
## Interfaz de la partida (estilo Diablo 2): ronda arriba a la izquierda, marcador a la derecha, avisos en el
## centro y un panel por cada jugador de este ordenador abajo (orbe de vida, munición, puntos, bebidas, bufos).

@export var panel_scene: PackedScene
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
@onready var vote_options: Label = %VoteOptions
@onready var flash_rect: ColorRect = %Flash
@onready var game_over: Control = %GameOver
@onready var game_over_label: Label = %GameOverLabel
@onready var pause_menu: Control = %PauseMenu
@onready var join_hint: Label = %JoinHint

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


func _unhandled_input(event: InputEvent) -> void:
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
		boss_bar.value = boss.health if multiplayer.is_server() else boss.max_health


func _update_vote() -> void:
	vote_box.visible = director.is_voting()
	if not director.is_voting():
		return
	var tally := [0, 0, 0]
	for index: int in director.votes.values():
		tally[index] += 1
	var lines := PackedStringArray()
	for i in director.vote_options.size():
		var buff := director.vote_options[i]
		lines.append("[%d] %s  (%d)\n      %s" % [i + 1, buff.display_name, tally[i], buff.description])
	vote_options.text = "\n".join(lines) + "\n\n%d s" % ceili(director.vote_left)

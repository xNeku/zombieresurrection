class_name PlayerPanel
extends PanelContainer
## Panel de un jugador local (abajo): orbe de vida (rojo) y de aguante (azul) como en Diablo 2, arma y munición,
## puntos, granadas, esquivas, bebidas, el aviso de compra y los 3 bufos a elegir al acabar la ronda.

const COLORS := [Color(0.85, 0.25, 0.2), Color(0.35, 0.6, 0.9), Color(0.45, 0.8, 0.35), Color(0.9, 0.75, 0.3)]

@export var card_scene: PackedScene

@onready var health_orb: ColorRect = %HealthOrb
@onready var stamina_orb: ColorRect = %StaminaOrb
@onready var name_label: Label = %PlayerName
@onready var points_label: Label = %Points
@onready var weapon_label: Label = %Weapon
@onready var ammo_label: Label = %Ammo
@onready var extras_label: Label = %Extras
@onready var perks_box: HBoxContainer = %Perks
@onready var prompt_label: RichTextLabel = %Prompt
@onready var prompt_bar: ProgressBar = %PromptBar
@onready var offer_box: HBoxContainer = %Offer
@onready var downed_label: Label = %Downed

var player: Player
var _shown_points := 0.0


func set_player(new_player: Player) -> void:
	player = new_player
	player.changed.connect(_refresh)
	player.prompt_changed.connect(_on_prompt)
	name_label.text = player.display_name()
	name_label.add_theme_color_override(&"font_color", COLORS[(player.player_number - 1) % 4])
	health_orb.material = health_orb.material.duplicate()
	stamina_orb.material = stamina_orb.material.duplicate()
	_shown_points = player.points
	_refresh()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	(health_orb.material as ShaderMaterial).set_shader_parameter(&"fill", player.health / player.health_max)
	var stamina_max := player.stamina * (1.0 + player.stat("stamina"))
	(stamina_orb.material as ShaderMaterial).set_shader_parameter(&"fill", player.stamina_left / stamina_max)
	# los puntos suben contando, como una caja registradora
	_shown_points = move_toward(_shown_points, player.points, maxf(40.0, absf(player.points - _shown_points) * 8.0) * delta)
	points_label.text = str(roundi(_shown_points))
	downed_label.visible = player.state != Player.State.ALIVE
	if player.state == Player.State.DOWNED:
		downed_label.text = "CAÍDO · %d s" % ceili(player.bleed_left)
	elif player.state == Player.State.DEAD:
		downed_label.text = "MUERTO · vuelves la próxima ronda"
	var slot := player.current_weapon()
	if slot:
		ammo_label.text = "%d / %d" % [slot.mag, slot.reserve]
		ammo_label.modulate = Color(1, 0.35, 0.25) if slot.mag == 0 else Color.WHITE


func _refresh() -> void:
	if player == null:
		return
	var slot := player.current_weapon()
	weapon_label.text = slot.data.name_for(slot.upgraded) if slot else "—"
	weapon_label.add_theme_color_override(&"font_color", Color(0.95, 0.35, 0.2) if slot and slot.upgraded else Color(0.84, 0.77, 0.58))
	var dashes := player._dash_charges_left
	extras_label.text = "Granadas %d    Esquiva %s" % [player.grenades, "◆".repeat(dashes) + "◇".repeat(maxi(0, player.dash_charges + int(player.stat("dash_charges")) - dashes))]
	for child in perks_box.get_children():
		child.queue_free()
	for perk in player.perks:
		var glyph := Label.new()
		glyph.text = perk.glyph
		glyph.tooltip_text = perk.display_name
		glyph.add_theme_color_override(&"font_color", perk.color)
		glyph.add_theme_font_size_override(&"font_size", 18)
		perks_box.add_child(glyph)
	for child in offer_box.get_children():
		child.queue_free()
	for i in player.offer.size():
		var card := card_scene.instantiate() as BuffCard
		offer_box.add_child(card)
		card.set_buff(player.offer[i], player.key_label(StringName("buff_%d" % (i + 1))), player.buff_stacks(player.offer[i]))
	offer_box.visible = not player.offer.is_empty()


func _on_prompt(text: String, progress: float) -> void:
	prompt_label.visible = text != ""
	prompt_label.text = "[center]" + text + "[/center]"
	prompt_bar.visible = progress > 0.0
	prompt_bar.value = progress

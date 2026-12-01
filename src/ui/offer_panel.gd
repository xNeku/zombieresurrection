class_name OfferPanel
extends VBoxContainer
## Panel lateral con los 3 bufos a elegir de un jugador (sin parar el juego ni tapar la pantalla).
## Entra deslizándose (animación "in" de su AnimationPlayer). Clic, 1-2-3 o la cruceta del mando.

@export var card_scene: PackedScene

@onready var header: Label = %Header
@onready var cards: VBoxContainer = %Cards
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var player: Player
var _shown: Array[BuffData] = []


func set_player(new_player: Player) -> void:
	player = new_player
	player.changed.connect(_refresh)
	header.add_theme_color_override(&"font_color", PlayerPanel.COLORS[(player.player_number - 1) % 4])
	_refresh()


func _refresh() -> void:
	if player == null or not is_instance_valid(player):
		return
	visible = not player.offer.is_empty()
	if player.offer == _shown:
		return
	_shown = player.offer.duplicate()
	for child in cards.get_children():
		child.queue_free()
	if _shown.is_empty():
		return
	var mythic := _shown[0].rarity == BuffData.Rarity.MYTHIC
	header.text = ("BOTÍN DEL JEFE · " if mythic else "BENDICIÓN · ") + player.display_name()
	for i in _shown.size():
		var card := card_scene.instantiate() as BuffCard
		cards.add_child(card)
		card.set_buff(_shown[i], player.key_label(StringName("buff_%d" % (i + 1))), player.buff_stacks(_shown[i]))
		card.picked.connect(player.choose_buff.bind(i))
	animation_player.play(&"in")

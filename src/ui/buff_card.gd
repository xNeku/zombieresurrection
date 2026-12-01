class_name BuffCard
extends PanelContainer
## Tarjeta de un bufo a elegir: tecla, nombre (color de rareza) y qué hace.

@onready var key_label: Label = %Key
@onready var title: Label = %Title
@onready var description: Label = %Description


func set_buff(buff: BuffData, key: String, stacks: int) -> void:
	key_label.text = "[%s]" % key
	title.text = buff.display_name + (" (%d)" % (stacks + 1) if stacks > 0 else "")
	title.add_theme_color_override(&"font_color", buff.rarity_color())
	description.text = buff.description

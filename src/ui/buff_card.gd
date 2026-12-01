class_name BuffCard
extends PanelContainer
## Tarjeta de un bufo como un objeto de Diablo 2: nombre del color de su rareza, rareza, estadísticas en azul y una
## frase en dorado. Se elige con clic (señal `picked`) o con su tecla.

signal picked

@onready var key_label: Label = %Key
@onready var title: Label = %Title
@onready var rarity_label: Label = %Rarity
@onready var stats_label: Label = %Stats
@onready var description: Label = %Description

var _style: StyleBoxFlat
var _color := Color.WHITE


func _ready() -> void:
	mouse_entered.connect(func() -> void: _highlight(true))
	mouse_exited.connect(func() -> void: _highlight(false))


func set_buff(buff: BuffData, key: String, stacks: int) -> void:
	_color = buff.rarity_color()
	key_label.text = key
	title.text = buff.display_name
	title.add_theme_color_override(&"font_color", _color)
	rarity_label.text = buff.rarity_name() + ("   ·   nivel %d" % (stacks + 1) if stacks > 0 else "")
	stats_label.text = "\n".join(buff.stat_lines())
	description.text = buff.description
	_style = (get_theme_stylebox(&"panel") as StyleBoxFlat).duplicate()
	add_theme_stylebox_override(&"panel", _style)
	_highlight(false)


func _highlight(on: bool) -> void:
	if _style:
		_style.border_color = _color if on else _color.darkened(0.55)
		_style.bg_color = Color(0.09, 0.06, 0.05, 0.96) if on else Color(0.02, 0.015, 0.015, 0.9)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		picked.emit()

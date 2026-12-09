extends Control
## Menú principal: solo, crear partida (host) o unirse por IP. El coop local se hace dentro de la partida
## (START en un mando).

@onready var address: LineEdit = %Address
@onready var error_label: Label = %Error


func _ready() -> void:
	%Solo.pressed.connect(func() -> void: Net.play(Net.Mode.SOLO))
	%Host.pressed.connect(func() -> void: Net.play(Net.Mode.HOST))
	%Join.pressed.connect(func() -> void: Net.play(Net.Mode.JOIN, address.text.strip_edges()))
	%Quit.pressed.connect(func() -> void: get_tree().quit())
	error_label.text = Net.last_error
	var map_choice := %MapChoice as OptionButton
	for i in Net.MAPS.size():
		map_choice.set_item_text(i, "Mapa: " + Net.MAPS.keys()[i])
		if Net.MAPS.values()[i] == Net.map_path:
			map_choice.select(i)
	map_choice.item_selected.connect(func(i: int) -> void: Net.map_path = Net.MAPS.values()[i])
	%Solo.grab_focus()

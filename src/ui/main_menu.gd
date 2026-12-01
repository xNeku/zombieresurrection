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
	%Solo.grab_focus()

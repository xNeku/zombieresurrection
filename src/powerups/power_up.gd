class_name PowerUp
extends Node3D
## Potenciador en el suelo: flota, gira y brilla; parpadea antes de desaparecer. Lo coge el host (RoundDirector).

@export var lifetime := 25.0

var data: PowerUpData
var taken := false
var _time := 0.0

@onready var label: Label3D = $Glyph
@onready var light: OmniLight3D = $Light


func _ready() -> void:
	label.text = data.glyph
	label.modulate = data.color
	light.light_color = data.color


func _process(delta: float) -> void:
	_time += delta
	label.position.y = sin(_time * 3.0) * 0.12
	rotation.y += delta * 1.5
	if _time > lifetime - 6.0:
		visible = fmod(_time, 0.3) < 0.18
	if _time > lifetime and multiplayer.is_server() and not taken:
		taken = true
		_vanish.rpc()


@rpc("authority", "call_local", "reliable")
func _vanish() -> void:
	queue_free()

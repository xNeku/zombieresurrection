class_name FlickerLight
extends OmniLight3D
## Luz de fuego que parpadea (bidones, lava, hogueras). Rompe la oscuridad con vida.

## Cuánto varía la energía (proporción) y lo rápido que cambia.
@export var amount := 0.35
@export var speed := 9.0

var _base := 1.0
var _seed := 0.0


func _ready() -> void:
	_base = light_energy
	_seed = randf() * 100.0


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001 * speed + _seed
	light_energy = _base * (1.0 + amount * (sin(t) * 0.5 + sin(t * 2.7) * 0.3 + sin(t * 6.1) * 0.2))

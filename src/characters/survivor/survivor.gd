class_name Survivor
extends Avatar3D
## Superviviente (jugador): un Avatar3D con un AnimationTree que separa piernas y tronco, para correr en una
## dirección mientras se apunta y dispara en otra (twin-stick).
##   - `set_legs()`: animación de piernas (parado, andar, correr, de lado, de espaldas...)
##   - `set_upper()`: animación del tronco y los brazos (apuntar, disparar, recargar, cuchillo...)
##   - `set_full_body()`: una animación para todo el cuerpo (rodar, caer al suelo, beber, morir)
## Los nombres de animación pasan por `clip_aliases` igual que en Avatar3D.

@onready var animation_tree: AnimationTree = $AnimationTree

var _legs := ""
var _upper := ""
var _full := false


func _ready() -> void:
	super._ready()
	# el árbol es un recurso compartido entre todas las copias de la escena: cada personaje necesita el suyo
	animation_tree.tree_root = animation_tree.tree_root.duplicate(true)
	animation_tree.active = true


func set_legs(clip: String, speed: float = 1.0) -> void:
	clip = clip_aliases.get(clip, clip)
	animation_tree.set(&"parameters/legs_speed/scale", speed)
	if clip == _legs or not animation_player.has_animation(clip):
		return
	_legs = clip
	(animation_tree.tree_root.get_node(&"legs") as AnimationNodeAnimation).animation = clip
	animation_tree.set(&"parameters/legs_seek/seek_request", 0.0)


func set_upper(clip: String, speed: float = 1.0, restart: bool = false) -> void:
	clip = clip_aliases.get(clip, clip)
	animation_tree.set(&"parameters/upper_speed/scale", speed)
	if (clip == _upper and not restart) or not animation_player.has_animation(clip):
		return
	_upper = clip
	(animation_tree.tree_root.get_node(&"upper") as AnimationNodeAnimation).animation = clip
	animation_tree.set(&"parameters/upper_seek/seek_request", 0.0)


## Todo el cuerpo con la animación de piernas (`clip`); `false` vuelve a separar tronco y piernas.
func set_full_body(full: bool) -> void:
	if full == _full:
		return
	_full = full
	animation_tree.set(&"parameters/mix/blend_amount", 0.0 if full else 1.0)

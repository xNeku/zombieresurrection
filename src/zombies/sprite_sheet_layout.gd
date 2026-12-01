class_name SpriteSheetLayout
extends Resource
## Cómo está ordenada una hoja de sprites horneada: una fila por animación y dirección, una columna por fotograma.
## fila = índice_animación * directions + dirección (0 = mirando a la cámara, sentido horario).

@export var frame_size := Vector2i(64, 72)
## Píxeles por metro al hornear (el juego dibuja el sprite a este tamaño).
@export var pixels_per_meter := 32.0
@export var directions := 8
## Dónde caen los pies dentro del fotograma (0..1 desde arriba).
@export var feet_v := 0.92
@export var anims: Array[SpriteAnim] = []


func columns() -> int:
	var most := 1
	for anim in anims:
		most = maxi(most, anim.frames)
	return most


func rows() -> int:
	return anims.size() * directions


var _indices := {}


func index_of(anim_name: StringName) -> int:
	if _indices.is_empty():
		for i in anims.size():
			_indices[anims[i].name] = i
	return _indices.get(anim_name, 0)

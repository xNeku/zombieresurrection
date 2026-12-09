class_name ZombieType
extends Resource
## Un tipo de zombi: aspecto (modelo 3D horneado a VAT), vida, velocidad, daño y habilidades.
## Los normales, el élite de las rondas 5, 15, 25... y el jefe de las 10, 20... son .tres de src/zombies/types/.
## El aspecto lo hornea tools/blender/bake_zombies.py; los campos "vat_*" los rellena tools/zombie_types.py con su JSON.

## Animaciones de todos los zombis (mismo orden y nombres que CLIPS en bake_zombies.py). Por red viaja el índice.
const ANIMS: Array[StringName] = [&"idle", &"walk", &"run", &"attack", &"hit", &"death", &"tear", &"slam", &"roar", &"charge", &"sprint"]

@export var id: StringName
@export var display_name := ""
## Tamaño en el mundo (1 = como se horneó).
@export var scale := 1.0
## Color que multiplica el modelo (élites).
@export var tint := Color.WHITE

@export_group("Modelo (VAT)")
@export var vat_scene: PackedScene
@export var vat_pos_hi: Texture2D
@export var vat_pos_lo: Texture2D
@export var vat_normals: Texture2D
@export var vat_min := Vector3.ZERO
@export var vat_max := Vector3.ONE
## Versión ligera (LOD) para los lejanos o cuando hay muchos: mismas filas de animación.
@export var vat_lod_scene: PackedScene
@export var vat_lod_pos_hi: Texture2D
@export var vat_lod_pos_lo: Texture2D
@export var vat_lod_normals: Texture2D
@export var vat_lod_min := Vector3.ZERO
@export var vat_lod_max := Vector3.ONE
## Animación -> [primera fila, fotogramas, fotogramas por segundo, en bucle, m/s que avanza (0 = en el sitio)].
@export var vat_clips := {}

@export_group("Vida")
## Multiplica la vida de la ronda.
@export var health_multiplier := 1.0
## Vida extra por jugador en la partida (jefes).
@export var health_per_player := 0.0

@export_group("Movimiento")
## Velocidad (m/s) andando y corriendo; la ronda decide cuántos corren.
@export var walk_speed := Vector2(1.1, 1.6)
@export var run_speed := Vector2(3.2, 4.2)
@export var sprint_speed := Vector2(4.8, 5.6)
## Radio de la cápsula.
@export var radius := 0.35

@export_group("Ataque")
@export var damage := 40.0
@export var attack_range := 1.3
## Segundos del zarpazo y momento (0..1) en que hace daño.
@export var attack_time := 0.9
@export var attack_hit := 0.55

@export_group("Puntos y botín")
@export var points_kill := 60
## Probabilidad de soltar un potenciador.
@export var drop_chance := 0.025

@export_group("Habilidades (élite y jefes)")
@export var elite := false
@export var can_charge := false
@export var can_slam := false
@export var can_roar := false
@export var slam_radius := 3.5
@export var slam_damage := 55.0
@export var ability_cooldown := Vector2(3.0, 6.0)


static func anim_index(anim_name: StringName) -> int:
	return maxi(0, ANIMS.find(anim_name))


## Segundos que dura una animación horneada.
func anim_length(index: int) -> float:
	var clip: Array = vat_clips.get(String(ANIMS[index]), [0, 10, 15.0, true])
	return float(clip[1]) / float(clip[2])


## Lo que avanza una animación de andar o correr a velocidad 1 (m/s), ya con el tamaño del zombi.
func stride(index: int) -> float:
	var clip: Array = vat_clips.get(String(ANIMS[index]), [])
	return (float(clip[4]) if clip.size() > 4 and float(clip[4]) > 0.0 else 1.0) * scale


## Fotograma (fila de la textura, con decimales para interpolar) de una animación en un momento.
func vat_frame(index: int, time: float) -> float:
	var clip: Array = vat_clips.get(String(ANIMS[index]), [0, 1, 15.0, true])
	var frames := float(clip[1])
	var f := time * float(clip[2])
	if clip[3]:
		f = fmod(f, frames)
	else:
		f = minf(f, frames - 1.001)
	return float(clip[0]) + f

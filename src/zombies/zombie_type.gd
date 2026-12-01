class_name ZombieType
extends Resource
## Un tipo de zombi: aspecto (hoja de sprites), vida, velocidad, daño y habilidades.
## Los normales, el élite de las rondas 5, 15, 25... y el jefe de las 10, 20... son .tres de src/zombies/types/.

@export var id: StringName
@export var display_name := ""
@export var sheet: Texture2D
@export var layout: SpriteSheetLayout
## Tamaño en el mundo (1 = como se horneó).
@export var scale := 1.0
## Color que multiplica el sprite.
@export var tint := Color.WHITE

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

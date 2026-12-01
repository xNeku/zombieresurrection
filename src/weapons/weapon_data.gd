class_name WeaponData
extends Resource
## Un arma de fuego: todos sus números de balance. Cada arma es un .tres en src/weapons/ (se edita en el inspector).
## La mejora de la Forja no es otro .tres: multiplica estos valores (grupo "Mejora").

enum FireMode { SEMI, AUTO, BURST }
## Cómo la sujeta el personaje (qué animaciones usa).
enum Hold { PISTOL, RIFLE }

@export var id: StringName
@export var display_name := ""
## Modelo que se pega a la mano (escena con el origen en la empuñadura).
@export var model: PackedScene
@export var hold := Hold.PISTOL

@export_group("Disparo")
@export var fire_mode := FireMode.SEMI
## Daño de cada bala (perdigón en escopetas).
@export var damage := 40.0
## Balas por disparo (escopetas: varias).
@export var pellets := 1
## Dispersión (grados, a cada lado) sin apuntar.
@export var spread_degrees := 3.0
## Multiplicador de la dispersión al apuntar (clic derecho / gatillo izquierdo).
@export var aim_spread_multiplier := 0.4
@export var rounds_per_minute := 300.0
## Balas por ráfaga (modo BURST).
@export var burst_count := 3
@export var max_range := 28.0
## Zombis que atraviesa cada bala (0 = se queda en el primero).
@export var pierce := 0
## Empujón al zombi.
@export var knockback := 0.4
## Temblor de cámara por disparo.
@export var kick := 0.06

@export_group("Explosivo")
## Si dispara un proyectil que explota en vez de balas instantáneas.
@export var explosive := false
@export var projectile_speed := 22.0
@export var explosion_radius := 3.5
@export var explosion_damage := 300.0

@export_group("Munición")
@export var mag_size := 8
## Balas de reserva (además del cargador).
@export var reserve := 80
@export var reload_time := 1.6

@export_group("Compra")
## Precio en la pared (0 = no se vende en paredes).
@export var wall_cost := 0
## Peso en la caja (0 = no sale en la caja).
@export var box_weight := 0.0

@export_group("Mejora")
@export var upgraded_name := ""
@export var upgrade_damage := 2.0
@export var upgrade_mag := 1.5
@export var upgrade_reserve := 1.6
@export var upgrade_tracer_color := Color(1.0, 0.25, 0.1)

@export_group("Efecto")
@export var tracer_color := Color(1.0, 0.85, 0.5)
## Grosor del trazo de la bala (metros).
@export var tracer_width := 0.05


func ammo_cost() -> int:
	return int(wall_cost / 2.0)


func name_for(upgraded: bool) -> String:
	return upgraded_name if upgraded and upgraded_name != "" else display_name

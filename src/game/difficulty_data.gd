class_name DifficultyData
extends Resource
## Curva de dificultad: cuántos zombis, cuánta vida, cuántos corren y lo rápido que llegan, ronda a ronda.
## Sube poco a poco pero sin parar: los bufos son fuertes, pero si no te mueves bien la horda te come.

@export_group("Cantidad por ronda")
@export var count_base := 7.0
@export var count_per_round := 2.6
@export var count_squared := 0.2
## Más zombis por cada jugador además del primero (proporción).
@export var count_per_extra_player := 0.7
## En las rondas del jefe salen menos normales.
@export var boss_round_factor := 0.5

@export_group("Vida")
@export var health_start := 150.0
@export var health_per_round := 100.0
## Hasta esta ronda la vida sube en línea; luego multiplica por `health_growth` cada ronda.
@export var linear_until := 9
@export var health_growth := 1.1

@export_group("Velocidad")
## Desde qué ronda empiezan a correr, cuánto sube por ronda y el máximo (proporción de la horda).
@export var run_start := 3
@export var run_per_round := 0.12
@export var run_max := 0.9
@export var sprint_start := 8
@export var sprint_per_round := 0.07
@export var sprint_max := 0.75
## Todos van un poco más rápido cada ronda (hasta el máximo).
@export var speed_growth := 0.012
@export var speed_growth_max := 0.35

@export_group("Daño")
@export var damage_growth := 0.03
@export var damage_growth_from := 8

@export_group("Ritmo de salida")
@export var spawn_interval := 1.6
@export var spawn_decay := 0.92
@export var spawn_min := 0.12
@export var max_alive_base := 24
@export var max_alive_per_player := 6
@export var max_alive_per_round := 3
@export var max_alive_cap := 150

@export_group("Marea (rondas de horda)")
## Cada cuántas rondas llega una marea (si no toca élite ni jefe). 0 = nunca.
@export var tide_every := 7
## Multiplica la cantidad de zombis de la ronda.
@export var tide_count_factor := 8.0
## Multiplica la vida: en la marea son muchos pero más flojos.
@export var tide_health_factor := 0.45
## Cuántos salen de golpe en cada tanda y máximo de vivos a la vez durante la marea.
@export var tide_batch := 12
@export var tide_max_alive := 2000

@export_group("Botín")
## Cada cuántas rondas hay dinero extra para todos (para bebidas, armas y la Forja).
@export var bonus_every := 5
@export var bonus_points := 1500
@export var bonus_growth := 500


func count(r: int, players: int) -> int:
	var n := count_base + count_per_round * r + count_squared * r * r
	n *= 1.0 + count_per_extra_player * (players - 1)
	if r % 10 == 0:
		n *= boss_round_factor
	if is_tide(r):
		n *= tide_count_factor
	return mini(roundi(n), tide_max_alive * 3)


## Ronda de marea: muchísimos zombis a la vez.
func is_tide(r: int) -> bool:
	return tide_every > 0 and r % tide_every == 0 and r % 5 != 0


func health(r: int) -> float:
	var h := _base_health(r)
	return h * tide_health_factor if is_tide(r) else h


func _base_health(r: int) -> float:
	if r <= linear_until:
		return health_start + health_per_round * (r - 1)
	return (health_start + health_per_round * (linear_until - 1)) * pow(health_growth, r - linear_until)


func run_chance(r: int) -> float:
	return clampf((r - run_start + 1) * run_per_round, 0.0, run_max) if r >= run_start else 0.0


func sprint_chance(r: int) -> float:
	return clampf((r - sprint_start + 1) * sprint_per_round, 0.0, sprint_max) if r >= sprint_start else 0.0


func speed_multiplier(r: int) -> float:
	return 1.0 + minf(speed_growth_max, speed_growth * (r - 1))


func damage_multiplier(r: int) -> float:
	return 1.0 + damage_growth * maxi(0, r - damage_growth_from)


## Cuántos salen en cada tanda.
func batch(r: int) -> int:
	return tide_batch if is_tide(r) else 1


func interval(r: int, players: int) -> float:
	if is_tide(r):
		return spawn_min
	return maxf(spawn_min, spawn_interval * pow(spawn_decay, r - 1)) / (1.0 + 0.3 * (players - 1))


func max_alive(r: int, players: int) -> int:
	if is_tide(r):
		return tide_max_alive
	return mini(max_alive_cap, max_alive_base + max_alive_per_player * players + max_alive_per_round * r)


func bonus(r: int) -> int:
	if bonus_every <= 0 or r % bonus_every != 0:
		return 0
	return bonus_points + bonus_growth * (r / bonus_every - 1)

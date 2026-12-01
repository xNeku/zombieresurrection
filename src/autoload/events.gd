extends Node
## Bus de eventos global. Los sistemas se conectan aquí en vez de llamarse entre sí.

## Petición de vibración de cámara.
signal camera_shake_requested(strength: float, duration: float)
## Petición de "hitstop" (congelar el juego unos milisegundos para dar peso al golpe).
signal hitstop_requested(duration: float)
## Un jugador de ESTE ordenador ha entrado (o salido) del mundo: HUD y cámara se enganchan a él.
signal local_player_added(player: Player)
signal local_player_removed(player: Player)
## Un zombi ha muerto (en todos los peers). `killer` = nombre del nodo del jugador (o "").
signal zombie_died(zombie: Zombie, killer: String)
## Rondas (en todos los peers).
signal round_started(round_number: int)
signal round_ended(round_number: int)
## Texto grande en el centro de la pantalla (en todos los peers).
signal announce(text: String, color: Color)
## Ha cambiado algo de los potenciadores activos (muerte instantánea, puntos dobles...).
signal team_effects_changed
## Se ha encendido la corriente del mapa.
signal power_changed(on: bool)

class_name GamepadBindings
extends Resource
## Botones del mando para los jugadores locales (los de teclado usan el Mapa de Entrada del proyecto).
## Los nombres son las acciones del juego; los gatillos se tratan como botones al pasar de `trigger_threshold`.

@export var buttons := {
	&"reload": JOY_BUTTON_X,
	&"interact": JOY_BUTTON_X,
	&"melee": JOY_BUTTON_B,
	&"switch_weapon": JOY_BUTTON_Y,
	&"jump": JOY_BUTTON_A,
	&"grenade": JOY_BUTTON_RIGHT_SHOULDER,
	&"dash": JOY_BUTTON_LEFT_SHOULDER,
	&"sprint": JOY_BUTTON_LEFT_STICK,
	&"buff_1": JOY_BUTTON_DPAD_LEFT,
	&"buff_2": JOY_BUTTON_DPAD_UP,
	&"buff_3": JOY_BUTTON_DPAD_RIGHT,
	&"pause_menu": JOY_BUTTON_START,
}
## Acción -> eje de gatillo.
@export var triggers := {
	&"fire": JOY_AXIS_TRIGGER_RIGHT,
	&"aim": JOY_AXIS_TRIGGER_LEFT,
}
@export var trigger_threshold := 0.4
@export var stick_deadzone := 0.22
## Nombre de cada acción en los textos ("[X] Comprar").
@export var labels := {
	&"interact": "X", &"reload": "X", &"buff_1": "◄", &"buff_2": "▲", &"buff_3": "►", &"melee": "B",
}

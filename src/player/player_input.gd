class_name PlayerInput
extends RefCounted
## Entrada de UN jugador: teclado y ratón (`device` = KEYBOARD) o un mando concreto (su id).
## Así varios jugadores juegan en el mismo ordenador. Hay que llamar a `update()` una vez por frame de física.

const KEYBOARD := -1
const ACTIONS: Array[StringName] = [&"fire", &"aim", &"reload", &"interact", &"melee", &"grenade", &"switch_weapon",
		&"jump", &"sprint", &"dash", &"buff_1", &"buff_2", &"buff_3", &"weapon_next", &"weapon_prev"]
const KEY_LABELS := {&"interact": "E", &"reload": "R", &"buff_1": "1", &"buff_2": "2", &"buff_3": "3", &"melee": "F"}

var device := KEYBOARD
var bindings: GamepadBindings
var _now := {}
var _before := {}


func _init(input_device: int, gamepad: GamepadBindings) -> void:
	device = input_device
	bindings = gamepad


func update() -> void:
	_before = _now
	_now = {}
	for action in ACTIONS:
		_now[action] = _raw(action)


func pressed(action: StringName) -> bool:
	return _now.get(action, false)


func just_pressed(action: StringName) -> bool:
	if device == KEYBOARD:
		return Input.is_action_just_pressed(action)
	return _now.get(action, false) and not _before.get(action, false)


func is_keyboard() -> bool:
	return device == KEYBOARD


## Dirección de movimiento (x = derecha, y = abajo en pantalla), largo 0..1.
func move() -> Vector2:
	if device == KEYBOARD:
		return Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	return _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)


## Stick derecho del mando (apuntar). Vector2.ZERO si no se toca o es teclado.
func aim_stick() -> Vector2:
	if device == KEYBOARD:
		return Vector2.ZERO
	return _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)


## Texto de la tecla/botón de una acción para los avisos ("E", "X"...).
func label(action: StringName) -> String:
	if device == KEYBOARD:
		return KEY_LABELS.get(action, String(action))
	return bindings.labels.get(action, String(action))


func _stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(device, axis_x), Input.get_joy_axis(device, axis_y))
	if v.length() < bindings.stick_deadzone:
		return Vector2.ZERO
	return v.limit_length(1.0)


func _raw(action: StringName) -> bool:
	if device == KEYBOARD:
		if action in [&"weapon_next", &"weapon_prev"]:
			return false # la rueda solo existe como "recién pulsado"
		return Input.is_action_pressed(action)
	if bindings.triggers.has(action):
		return Input.get_joy_axis(device, bindings.triggers[action]) > bindings.trigger_threshold
	if bindings.buttons.has(action):
		return Input.is_joy_button_pressed(device, bindings.buttons[action])
	return false

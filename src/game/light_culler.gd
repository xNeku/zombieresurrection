class_name LightCuller
extends Node
## Rendimiento: el renderer Compatibility dibuja cada objeto otra vez por cada luz que le toca (hasta 8), y las
## partículas se calculan aunque no se vean. Este nodo enciende solo las luces y partículas del mapa cercanas a lo
## que mira la cámara (las `max_lights` más cercanas) y apaga el resto. Las de los jugadores no las toca.

@export var camera: Camera3D
## Dónde buscar luces y partículas (el mapa).
@export var root: Node
@export var max_lights := 10
## Distancia (m) al centro de la vista para encender luces y partículas.
@export var radius := 26.0
## Cada cuánto se revisa (s).
@export var interval := 0.25

var active_lights := 0
var _lights: Array[Light3D] = []
var _particles: Array[GPUParticles3D] = []
var _timer := 0.0


func _ready() -> void:
	_collect.call_deferred()


func _collect() -> void:
	for node in root.find_children("*", "OmniLight3D", true, false):
		var light := node as OmniLight3D
		if light.visible: # las que el mapa deja apagadas (p. ej. la lava sin luz) se quedan así
			_lights.append(light)
	for node in root.find_children("*", "GPUParticles3D", true, false):
		_particles.append(node as GPUParticles3D)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or camera == null:
		return
	_timer = interval
	var focus := camera.global_position - camera.global_basis.z * (camera.global_position.y / maxf(0.1, camera.global_basis.z.y))
	focus.y = 0.0
	var near: Array = []
	for light in _lights:
		if is_instance_valid(light):
			var d := Vector2(light.global_position.x - focus.x, light.global_position.z - focus.z).length()
			if d < radius + light.omni_range:
				near.append([d, light])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var on := {}
	for i in mini(max_lights, near.size()):
		on[near[i][1]] = true
	for light in _lights:
		if is_instance_valid(light):
			light.visible = on.has(light)
	active_lights = on.size()
	for p in _particles:
		if is_instance_valid(p):
			var show := Vector2(p.global_position.x - focus.x, p.global_position.z - focus.z).length() < radius
			if p.emitting != show:
				p.emitting = show
				p.visible = show

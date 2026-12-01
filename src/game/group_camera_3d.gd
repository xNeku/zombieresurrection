class_name GroupCamera3D
extends Camera3D
## Cámara isométrica (estilo Diablo) que encuadra a TODOS los jugadores de este ordenador (coop local en pantalla
## compartida): sigue su centro y se aleja si se separan, hasta `zoom_max`. Más allá, los jugadores no pueden
## alejarse más (`leash`). Ortográfica y pegada a la rejilla de píxeles (PixelView mueve la imagen el resto).

@export_group("Vista")
## Girada 45° y a 30° del suelo (las líneas del suelo salen 2:1, como el pixel art). Los sprites de los zombis
## están horneados con este ángulo: si lo cambias, vuelve a hornearlos.
@export var yaw_degrees := 45.0
@export_range(20.0, 90.0) var pitch_degrees := 30.0
@export var distance := 60.0

@export_group("Zoom")
## Alto visible en metros. 16.875 = 32 píxeles por metro, el tamaño al que se hornearon los sprites.
@export var zoom_default := 16.875
@export var zoom_max := 26.0
## Margen (m) alrededor de los jugadores al encuadrar a varios.
@export var frame_margin := 5.0

@export_group("Seguimiento")
@export var follow_speed := 8.0
## Cuánto se adelanta hacia donde apunta el jugador con ratón (m).
@export var aim_lead := 2.0
@export var pixel_snap := true

var snap_offset := Vector2.ZERO
var targets: Array[Player] = []

var _shake := 0.0
var _shake_time := 0.0
var _focus := Vector3.ZERO
var _has_focus := false


func _ready() -> void:
	size = zoom_default
	Events.local_player_added.connect(func(player: Player) -> void: targets.append(player))
	Events.local_player_removed.connect(func(player: Player) -> void: targets.erase(player))
	Events.camera_shake_requested.connect(func(strength: float, duration: float) -> void:
		_shake = maxf(_shake, strength)
		_shake_time = maxf(_shake_time, duration))


func _process(delta: float) -> void:
	var alive := targets.filter(func(p: Player) -> bool: return is_instance_valid(p) and p.state != Player.State.DEAD)
	if alive.is_empty():
		alive = targets.filter(func(p: Player) -> bool: return is_instance_valid(p))
	if alive.is_empty():
		return
	var center := Vector3.ZERO
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for player: Player in alive:
		var p := player.get_global_transform_interpolated().origin
		center += p
		var s := _screen(p)
		lo = lo.min(s)
		hi = hi.max(s)
	center /= alive.size()
	if alive.size() == 1:
		var only: Player = alive[0]
		if only.input and only.input.is_keyboard():
			center += only.aim_dir * aim_lead
	# zoom para que quepan todos
	var aspect := get_viewport().get_visible_rect().size.aspect() if get_viewport() else 16.0 / 9.0
	var need := maxf((hi.y - lo.y) + frame_margin * 2.0, ((hi.x - lo.x) + frame_margin * 2.0) / aspect)
	var wanted := clampf(need, zoom_default, zoom_max) if alive.size() > 1 else zoom_default
	size = lerpf(size, wanted, minf(1.0, delta * 3.0))
	if not _has_focus:
		_has_focus = true
		_focus = center
	_focus = _focus.lerp(center, minf(1.0, follow_speed * delta))
	RenderingServer.global_shader_parameter_set(&"occlusion_point", center)
	_place(delta)


## Coordenadas de pantalla (m) de un punto, para encuadrar.
func _screen(p: Vector3) -> Vector2:
	var yaw := deg_to_rad(yaw_degrees)
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	return Vector2(p.dot(right), p.dot(fwd) * sin(deg_to_rad(pitch_degrees)))


## Recorta el movimiento de un jugador local para que no se salga del encuadre máximo.
func leash(player: Player, wish: Vector3) -> Vector3:
	if targets.size() < 2 or wish == Vector3.ZERO:
		return wish
	var others := Vector3.ZERO
	var count := 0
	for other in targets:
		if other != player and is_instance_valid(other) and other.state != Player.State.DEAD:
			others += other.global_position
			count += 1
	if count == 0:
		return wish
	others /= count
	var away := player.global_position - others
	away.y = 0.0
	if away.length() < zoom_max * 0.75:
		return wish
	var out := away.normalized()
	var along := wish.dot(out)
	return wish - out * along if along > 0.0 else wish


func _place(delta: float) -> void:
	var yaw := deg_to_rad(yaw_degrees)
	var pitch := deg_to_rad(pitch_degrees)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	var eye := _focus + offset
	look_at_from_position(eye, _focus + Vector3(0, 0.8, 0), Vector3.UP)
	snap_offset = Vector2.ZERO
	var height := float(get_viewport().get_visible_rect().size.y)
	if pixel_snap and height > 0.0:
		var texel := size / height
		var right := global_basis.x
		var up := global_basis.y
		var p := Vector2(eye.dot(right), eye.dot(up))
		var snapped := (p / texel).round() * texel
		global_position = eye + right * (snapped.x - p.x) + up * (snapped.y - p.y)
		snap_offset = Vector2(snapped.x - p.x, -(snapped.y - p.y)) / texel
	if _shake_time > 0.0:
		_shake_time -= delta
		h_offset = randf_range(-1.0, 1.0) * _shake * 0.3
		v_offset = randf_range(-1.0, 1.0) * _shake * 0.3
	else:
		h_offset = 0.0
		v_offset = 0.0

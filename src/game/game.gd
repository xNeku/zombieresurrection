class_name Game
extends Node
## La partida. Arranca la red (solo / host / unirse), crea los jugadores y da acceso a los sistemas del mundo.
##
## RED:
##   - Los jugadores los crea el HOST con el MultiplayerSpawner "PlayerSpawner" y cada uno manda sobre el suyo.
##   - Coop LOCAL: cada peer puede tener hasta 4 jugadores; un mando se une pulsando START. Nombre del nodo:
##     "peer_índice" (p. ej. "1_0", "1_1"). Todos los del mismo ordenador comparten peer.
##   - Un cliente, al conectar, pide su jugador con _request_spawn().
## El mundo 3D vive dentro de PixelView/World (SubViewport pixelado); el HUD va fuera.

static var current: Game

@export var player_scene: PackedScene
@export var explosion_scene: PackedScene
@export var max_local_players := 4

@onready var pixel_view: PixelView = %PixelView
@onready var world: SubViewport = %World
@onready var camera: GroupCamera3D = %Camera
@onready var map: GameMap = %Map
@onready var players_root: Node3D = %Players
@onready var director: RoundDirector = %Director
@onready var horde: ZombieHorde = %Horde
@onready var gore: Gore = %Gore
@onready var bullets: BulletFX = %Bullets
@onready var fx_root: Node3D = %FX
@onready var spawner: MultiplayerSpawner = %PlayerSpawner
@onready var hud: HUD = %HUD

var _devices := {PlayerInput.KEYBOARD: true}
var _local_count := 1


## Cambia el mapa que trae la escena por otro (antes de entrar en el árbol; lo llama `Net.play`).
func use_map(scene: PackedScene) -> void:
	var old := get_node(^"PixelView/World/Map")
	if old.scene_file_path == scene.resource_path:
		return
	var parent := old.get_parent()
	var index := old.get_index()
	parent.remove_child(old)
	old.free()
	var new_map := scene.instantiate() as GameMap
	new_map.name = &"Map"
	parent.add_child(new_map)
	parent.move_child(new_map, index)
	new_map.owner = self
	new_map.unique_name_in_owner = true
	(get_node(^"LightCuller") as LightCuller).root = new_map


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null


func _ready() -> void:
	spawner.spawn_function = _spawn_player
	horde.setup(director.zombie_types, map) # en todos: los clientes también llevan la horda (para dibujarla)
	if Net.start() != OK:
		return
	if multiplayer.is_server():
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		_add_player(1, 0, PlayerInput.KEYBOARD)
		director.start(map)
	else:
		multiplayer.connected_to_server.connect(func() -> void: _request_spawn.rpc_id(1, 0, PlayerInput.KEYBOARD))


## START en un mando nuevo = otro jugador en este ordenador.
func _input(event: InputEvent) -> void:
	var button := event as InputEventJoypadButton
	if button and button.pressed and button.button_index == JOY_BUTTON_START and not _devices.has(button.device):
		if _local_count < max_local_players:
			_devices[button.device] = true
			var index := _local_count
			_local_count += 1
			if multiplayer.is_server():
				_add_player(1, index, button.device)
			else:
				_request_spawn.rpc_id(1, index, button.device)
		get_viewport().set_input_as_handled()


@rpc("any_peer", "call_remote", "reliable")
func _request_spawn(index: int, device: int) -> void:
	if multiplayer.is_server():
		_add_player(multiplayer.get_remote_sender_id(), index, device)


func _add_player(peer_id: int, index: int, device: int) -> void:
	var player_name := "%d_%d" % [peer_id, index]
	if players_root.has_node(player_name) or players_root.get_child_count() >= 8:
		return
	var number := players_root.get_child_count() + 1
	spawner.spawn({"peer": peer_id, "index": index, "device": device, "number": number, "pos": map.spawn_point(number - 1)})


## Corre en TODOS los peers al crear un jugador (así todos le ponen el mismo dueño).
func _spawn_player(data: Dictionary) -> Node:
	var player := player_scene.instantiate() as Player
	player.name = "%d_%d" % [data.peer, data.index]
	player.position = data.pos
	player.local_index = data.index
	player.device = data.device
	player.player_number = data.number
	player.look_index = data.number - 1
	player.set_multiplayer_authority(data.peer)
	return player


func _on_peer_disconnected(peer_id: int) -> void:
	for player in players_root.get_children():
		if player.get_multiplayer_authority() == peer_id:
			player.queue_free()


func find_player(player_name: String) -> Player:
	return players_root.get_node_or_null(player_name) as Player


## Punto del suelo (a la altura `height`) bajo el ratón, o null.
func mouse_on_plane(height: float) -> Variant:
	var mouse := pixel_view.get_global_transform().affine_inverse() * pixel_view.get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var normal := camera.project_ray_normal(mouse)
	if absf(normal.y) < 0.001:
		return null
	return origin + normal * ((height - origin.y) / normal.y)


## Explosión visual (la ven todos; el daño lo hace quien la causa).
func explode(at: Vector3, radius: float) -> void:
	var boom := explosion_scene.instantiate() as Explosion
	fx_root.add_child(boom)
	boom.global_position = at
	boom.play(radius)
	gore.dust(at, 16)
	gore.sparks(at, Vector3.UP)
	Events.camera_shake_requested.emit(0.35, 0.25)
	Events.hitstop_requested.emit(0.03)


func flash_screen(color: Color) -> void:
	hud.flash(color)


func show_game_over(round_number: int) -> void:
	hud.show_game_over(round_number)

class_name PerkMachine
extends Interactable
## Máquina de bebida: da su PerkData. Casi todas necesitan la corriente.
## La luz y el brillo de la máquina se encienden con la corriente (`lights_on`).

@export var perk: PerkData
## Nodos que se ven solo con la corriente encendida (luces, letrero).
@export var lights_on: Array[Node3D] = []
## Frontal de la máquina (se pinta del color de la bebida y brilla con la corriente).
@export var panel: MeshInstance3D
@export var glyph_label: Label3D
@export var light: OmniLight3D

var sign_material: ShaderMaterial


func _ready() -> void:
	prompt = "Beber " + perk.display_name
	cost = perk.cost
	if panel:
		sign_material = (panel.material_override as ShaderMaterial).duplicate()
		sign_material.set_shader_parameter(&"albedo_color", perk.color)
		sign_material.set_shader_parameter(&"emission_color", perk.color)
		panel.material_override = sign_material
	if glyph_label:
		glyph_label.text = perk.glyph
		glyph_label.modulate = perk.color.lightened(0.3)
	if light:
		light.light_color = perk.color
	Events.power_changed.connect(func(_on: bool) -> void: _refresh())
	_refresh.call_deferred()


func _powered() -> bool:
	return not perk.needs_power or (Game.current != null and Game.current.director.power_on)


func _refresh() -> void:
	for node in lights_on:
		node.visible = _powered()
	if sign_material:
		sign_material.set_shader_parameter(&"emission_energy", 2.0 if _powered() else 0.0)


func is_available(player: Player) -> bool:
	return not player.has_perk(perk)


func get_prompt(player: Player) -> String:
	if not _powered():
		return "Necesita corriente"
	if player.perks.size() >= player.perk_slots():
		return "No te caben más bebidas"
	return super.get_prompt(player) + "\n[font_size=10]" + perk.description + "[/font_size]"


func interact(player: Player) -> void:
	if not _powered() or player.perks.size() >= player.perk_slots():
		return
	super.interact(player)


func _used(player: Player) -> void:
	player.add_perk(perk)

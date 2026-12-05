class_name XPOrb
extends Area2D

## How much XP this orb grants.
@export var value: int = 1
## Distance at which the orb starts flying toward the player.
@export var attract_radius: float = 150.0
@export var speed: float = 650.0
## Orbs disappear after this many seconds so they cannot pile up forever.
@export var lifetime: float = 20.0

var _player: Player
var _age := 0.0


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as Player


func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	if not is_instance_valid(_player):
		return
	var to_player := _player.global_position - global_position
	var distance := to_player.length()
	if distance < 14.0:
		_player.add_xp(value)
		queue_free()
		return
	if distance < attract_radius:
		global_position += to_player.normalized() * speed * delta


func _draw() -> void:
	draw_circle(Vector2.ZERO, 5.0, Color("8bd450"))

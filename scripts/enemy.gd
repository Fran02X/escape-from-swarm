class_name Enemy
extends CharacterBody2D

signal died(enemy_position: Vector2, xp_value: int)

enum Kind { CHASER, RUNNER, TANK }

const KIND_DATA := {
	Kind.CHASER: {
		"speed": 120.0,
		"health": 3,
		"radius": 10.0,
		"color": Color("e06c75"),
		"xp": 1,
	},
	Kind.RUNNER: {
		"speed": 205.0,
		"health": 2,
		"radius": 7.0,
		"color": Color("e5a44c"),
		"xp": 1,
	},
	Kind.TANK: {
		"speed": 72.0,
		"health": 10,
		"radius": 16.0,
		"color": Color("a07ce0"),
		"xp": 3,
	},
}

## Set by set_kind().
@export var speed: float = 120.0
@export var health: int = 3

var kind: Kind = Kind.CHASER
var xp_value := 1

var _radius := 10.0
var _color := Color("e06c75")

var player: Node2D

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	player = get_tree().get_first_node_in_group("player")


## Applies the base stats and look for a kind. Call after the enemy is in the tree.
func set_kind(new_kind: Kind) -> void:
	kind = new_kind
	var data: Dictionary = KIND_DATA[kind]
	speed = data["speed"]
	health = data["health"]
	_radius = data["radius"]
	_color = data["color"]
	xp_value = data["xp"]

	var shape := (collision_shape.shape as CircleShape2D).duplicate() as CircleShape2D
	shape.radius = _radius
	collision_shape.shape = shape

	queue_redraw()


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(player):
		return

	var direction := (player.global_position - global_position).normalized()

	velocity = direction * speed
	move_and_slide()


func take_damage(amount: int) -> void:
	health -= amount
	if health <= 0:
		Audio.play_death()
		died.emit(global_position, xp_value)
		queue_free()
	else:
		Audio.play_hit()
		_flash()


func _flash() -> void:
	var tween := create_tween()
	tween.tween_property(self, "modulate", Color(2.5, 2.5, 2.5), 0.05)
	tween.tween_property(self, "modulate", Color.WHITE, 0.12)


func _draw() -> void:
	draw_circle(Vector2.ZERO, _radius, _color)

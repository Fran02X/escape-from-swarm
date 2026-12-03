class_name Player
extends CharacterBody2D

signal died
signal damaged
signal leveled_up(new_level: int)

## Movement speed in pixels per second.
@export var speed: float = 300.0
## Seconds between shots.
@export var fire_interval: float = 0.4
@export var max_health: int = 3
@export var contact_damage: int = 1

const BULLET_SCENE := preload("res://scenes/bullet.tscn")
const INVULNERABLE_TIME := 1.0
const INVULNERABLE_ALPHA := 0.35
const BLINK_RATE := 10.0
const XP_BASE := 5
const XP_GROWTH := 4

var health: int
var bullet_damage := 1
var bullet_speed := 500.0
var bullet_pierce := 0
var level := 1
var xp := 0
var xp_to_next := XP_BASE

var _fire_cooldown := 0.0
var _invulnerable_time := 0.0

@onready var hurtbox: Area2D = $Hurtbox
@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	health = max_health
	hurtbox.body_entered.connect(_on_hurtbox_body_entered)


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		xp_to_next = XP_BASE + (level - 1) * XP_GROWTH
		leveled_up.emit(level)


func gain_max_health() -> void:
	max_health += 1
	health += 1


func _physics_process(delta: float) -> void:
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	
	velocity = direction * speed
	move_and_slide()
	
	_fire_cooldown -= delta
	if _fire_cooldown <= 0.0:
		var target := _find_nearest_enemy()
		if is_instance_valid(target):
			_shoot_at(target)
			_fire_cooldown = fire_interval
	
	if _invulnerable_time > 0.0:
		_invulnerable_time -= delta
		modulate.a = INVULNERABLE_ALPHA if int(_invulnerable_time * BLINK_RATE) % 2 == 0 else 1.0
		if _invulnerable_time <= 0.0:
			collision_shape.set_deferred("disabled", false)
			modulate.a = 1.0
	else:
		modulate.a = 1.0


func take_damage(amount: int) -> void:
	if _invulnerable_time > 0.0:
		return
	health -= amount
	_invulnerable_time = INVULNERABLE_TIME
	collision_shape.set_deferred("disabled", true)
	damaged.emit()
	if health <= 0:
		_die()


func _die() -> void:
	hide()
	set_physics_process(false)
	hurtbox.set_deferred("monitoring", false)
	died.emit()


func _on_hurtbox_body_entered(body: Node2D) -> void:
	if body.is_in_group("enemies"):
		take_damage(contact_damage)


func _find_nearest_enemy() -> Node2D:
	var nearest: Node2D = null
	var nearest_distance := INF
	
	for enemy in get_tree().get_nodes_in_group("enemies"):
		var distance := global_position.distance_squared_to(enemy.global_position)
		
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = enemy
	
	return nearest


func _shoot_at(target: Node2D) -> void:
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	
	bullet.global_position = global_position
	bullet.direction = (target.global_position - global_position).normalized()
	bullet.damage = bullet_damage
	bullet.speed = bullet_speed
	bullet.pierce = bullet_pierce
	get_tree().current_scene.add_child(bullet)
	Audio.play_shoot()


func _draw() -> void:
	draw_circle(Vector2.ZERO, 12.0, Color("4ec9b0"))

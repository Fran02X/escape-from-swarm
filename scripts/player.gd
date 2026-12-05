class_name Player
extends CharacterBody2D

signal died
signal damaged
signal leveled_up(new_level: int)

enum DodgeType { ROLL, DASH }

## Movement speed in pixels per second.
@export var speed: float = 300.0
## Seconds between shots.
@export var fire_interval: float = 0.4
@export var max_health: int = 3
@export var contact_damage: int = 1

@export var dodge_type: DodgeType = DodgeType.ROLL
@export var roll_distance := 130.0
@export var roll_duration := 0.2
@export var roll_cooldown := 1.2
@export var dash_distance := 260.0
@export var dash_duration := 0.16
@export var dash_cooldown := 1.6

const BULLET_SCENE := preload("res://scenes/bullet.tscn")
const INVULNERABLE_TIME := 1.0
const INVULNERABLE_ALPHA := 0.35
const BLINK_RATE := 10.0
const XP_BASE := 5
const XP_GROWTH := 4
const ROLL_SHOCKWAVE_RADIUS := 70.0

var health: int
var bullet_damage := 1
var bullet_speed := 500.0
var bullet_pierce := 0
var level := 1
var xp := 0
var xp_to_next := XP_BASE

var roll_damage := 0
var dash_shots := 0
var dodge_cooldown_scale := 1.0

var _fire_cooldown := 0.0
var _invulnerable_time := 0.0

var _is_dodging := false
var _dodge_time_left := 0.0
var _dodge_cooldown_left := 0.0
var _dodge_direction := Vector2.RIGHT
var _dodge_speed := 0.0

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


func dodge_name() -> String:
	return "roll" if dodge_type == DodgeType.ROLL else "dash"


func _physics_process(delta: float) -> void:
	_dodge_cooldown_left = maxf(_dodge_cooldown_left - delta, 0.0)

	if _is_dodging:
		_update_dodge(delta)
		return

	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")

	velocity = direction * speed
	move_and_slide()

	if Input.is_action_just_pressed("dodge"):
		_start_dodge(direction)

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
	if _is_dodging and dodge_type == DodgeType.ROLL:
		return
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
	var bullet := BULLET_SCENE.instantiate() as Bullet

	bullet.global_position = global_position
	bullet.direction = (target.global_position - global_position).normalized()
	bullet.damage = bullet_damage
	bullet.speed = bullet_speed
	bullet.pierce = bullet_pierce
	get_tree().current_scene.add_child(bullet)
	Audio.play_shoot()


func _start_dodge(input_direction: Vector2) -> void:
	if _dodge_cooldown_left > 0.0:
		return

	var dir := input_direction
	if dir == Vector2.ZERO:
		dir = Vector2.RIGHT
	_dodge_direction = dir.normalized()

	_is_dodging = true
	modulate.a = 1.0

	var is_roll := dodge_type == DodgeType.ROLL
	_dodge_time_left = roll_duration if is_roll else dash_duration
	_dodge_cooldown_left = (roll_cooldown if is_roll else dash_cooldown) * dodge_cooldown_scale
	var distance := roll_distance if is_roll else dash_distance
	_dodge_speed = distance / _dodge_time_left

	if is_roll:
		collision_shape.set_deferred("disabled", true)
	elif dash_shots > 0:
		_fire_side_shots()

	queue_redraw()


func _update_dodge(delta: float) -> void:
	_dodge_time_left -= delta
	velocity = _dodge_direction * _dodge_speed
	move_and_slide()

	if _dodge_time_left <= 0.0:
		_is_dodging = false
		if dodge_type == DodgeType.ROLL:
			collision_shape.set_deferred("disabled", false)
			if roll_damage > 0:
				_roll_shockwave()
		queue_redraw()


func _roll_shockwave() -> void:
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if global_position.distance_to(enemy.global_position) <= ROLL_SHOCKWAVE_RADIUS:
			enemy.take_damage(roll_damage)
	add_shake_feedback()


func _fire_side_shots() -> void:
	for side in [-1.0, 1.0]:
		var bullet := BULLET_SCENE.instantiate() as Bullet
		bullet.global_position = global_position
		bullet.direction = _dodge_direction.rotated(PI * 0.5 * side)
		bullet.damage = bullet_damage
		bullet.speed = bullet_speed
		bullet.pierce = bullet_pierce
		get_tree().current_scene.add_child(bullet)
	Audio.play_shoot()


## Small screen kick without reaching into the main scene.
func add_shake_feedback() -> void:
	var scene := get_tree().current_scene
	if scene != null and scene.has_method("add_shake"):
		scene.add_shake(3.0)


func _draw() -> void:
	var color := Color("b8f5e6") if _is_dodging else Color("4ec9b0")
	draw_circle(Vector2.ZERO, 12.0, color)

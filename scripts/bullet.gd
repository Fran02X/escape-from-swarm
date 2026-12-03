class_name Bullet
extends Area2D

@export var lifetime: float = 3.0
@export var damage: int = 1
@export var speed: float = 500.0
@export var pierce: int = 0

var direction := Vector2.RIGHT

var _age := 0.0
var _hit_ids: Array[int] = []


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("enemies"):
		return
	
	# Track by instance id: a freed node can no longer be trusted as a key.
	var id := body.get_instance_id()
	if id in _hit_ids:
		return
	_hit_ids.append(id)
	
	body.take_damage(damage)
	if pierce > 0:
		pierce -= 1
	else:
		queue_free()

func _draw() -> void:
	draw_circle(Vector2.ZERO, 3.0, Color("ffd866"))

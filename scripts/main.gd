extends Node2D

const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const XP_ORB_SCENE := preload("res://scenes/xp_orb.tscn")

## Spawn enemies slightly outside the screen so they walk in.
const SPAWN_MARGIN := 40.0
const WAVE_DURATION := 20.0
const BASE_SPAWN_INTERVAL := 1.2
const MIN_SPAWN_INTERVAL := 0.25
const SPAWN_INTERVAL_STEP := 0.08
const SPEED_GROWTH_PER_WAVE := 0.06
const HEALTH_PER_WAVES := 3

## Enemy mix. Runners arrive from wave 4, tanks from wave 9.
const RUNNER_FROM_WAVE := 4
const RUNNER_CHANCE := 0.45
const TANK_FROM_WAVE := 9
const TANK_CHANCE := 0.18

const SAVE_PATH := "user://save.cfg"
const SAVE_SECTION := "progress"
const SAVE_KEY := "high_score"

@onready var spawn_timer: Timer = $SpawnTimer
@onready var player: Player = $Player
@onready var score_label: Label = $HUD/ScoreLabel
@onready var health_label: Label = $HUD/HealthLabel
@onready var wave_label: Label = $HUD/WaveLabel
@onready var game_over_label: Label = $HUD/GameOverLabel
@onready var best_label: Label = $HUD/BestLabel
@onready var level_label: Label = $HUD/LevelLabel
@onready var upgrade_screen: UpgradeScreen = $UpgradeScreen

@export var shake_decay: float = 25.0

var score := 0
var high_score := 0
var wave := 1
var game_over := false
var _wave_time_left := WAVE_DURATION
var _shake_strength := 0.0
var _low_hp_tween: Tween
var _upgrade_pool: Array[Dictionary] = []
var _pending_upgrades := 0
var _choosing_dodge := false


func _ready() -> void:
	spawn_timer.timeout.connect(_spawn_enemy)
	player.damaged.connect(_on_player_damaged)
	player.died.connect(_on_player_died)
	player.leveled_up.connect(_on_player_leveled_up)

	high_score = _load_high_score()
	best_label.text = "Best: %d" % high_score
	_update_hud()
	_apply_wave_difficulty()

	await get_tree().process_frame
	health_label.pivot_offset = health_label.size * 0.5
	level_label.pivot_offset = level_label.size * 0.5

	upgrade_screen.card_chosen.connect(_on_upgrade_chosen)
	_build_upgrade_pool()
	_begin_run()


func _build_upgrade_pool() -> void:
	_upgrade_pool = [
		{
			"title": "Damage +1",
			"desc": "Each bullet deals 1 more damage.",
			"apply": func() -> void: player.bullet_damage += 1,
		},
		{
			"title": "Fire rate +15%",
			"desc": "Shoot 15% faster.",
			"apply": func() -> void: player.fire_interval *= 0.85,
		},
		{
			"title": "Move speed +10%",
			"desc": "Move 10% faster.",
			"apply": func() -> void: player.speed *= 1.1,
		},
		{
			"title": "Max HP +1",
			"desc": "Gain one more heart and heal 1 HP.",
			"apply": func() -> void: player.gain_max_health(),
		},
		{
			"title": "Heal 1 HP",
			"desc": "Restore one health point.",
			"apply": func() -> void: player.health = mini(player.health + 1, player.max_health),
		},
		{
			"title": "Bullet speed +20%",
			"desc": "Bullets travel faster.",
			"apply": func() -> void: player.bullet_speed *= 1.2,
		},
		{
			"title": "Pierce +1",
			"desc": "Bullets pass through one more enemy.",
			"apply": func() -> void: player.bullet_pierce += 1,
		},
		{
			"title": "Roll shockwave",
			"desc": "Rolling ends with a burst that damages nearby enemies.",
			"requires": "roll",
			"apply": func() -> void: player.roll_damage += 1,
		},
		{
			"title": "Dash shots",
			"desc": "Dashing fires a bullet to each side.",
			"requires": "dash",
			"apply": func() -> void: player.dash_shots = 1,
		},
		{
			"title": "Agile",
			"desc": "Dodge cooldown reduced by 20%.",
			"apply": func() -> void: player.dodge_cooldown_scale *= 0.8,
		},
	]


func _begin_run() -> void:
	_choosing_dodge = true
	get_tree().paused = true
	upgrade_screen.show_cards("Choose your dodge", [
		{
			"title": "Roll",
			"desc": "Short dodge. Invulnerable and passes through enemies.",
			"apply": func() -> void: player.dodge_type = Player.DodgeType.ROLL,
		},
		{
			"title": "Dash",
			"desc": "Long dodge. No invulnerability, still takes contact damage.",
			"apply": func() -> void: player.dodge_type = Player.DodgeType.DASH,
		},
	])


func _process(delta: float) -> void:
	_update_shake(delta)
	_update_low_hp_pulse()
	health_label.text = "HP: %d" % maxi(player.health, 0)
	level_label.text = "Lv %d (%d/%d)" % [player.level, player.xp, player.xp_to_next]

	if not game_over and _pending_upgrades > 0 and not get_tree().paused:
		_show_upgrades()
		return

	if game_over:
		return

	_wave_time_left -= delta
	if _wave_time_left <= 0.0:
		_start_next_wave()
	else:
		wave_label.text = "Wave %d (%ds)" % [wave, ceili(_wave_time_left)]


func _start_next_wave() -> void:
	wave += 1
	_wave_time_left = WAVE_DURATION
	_apply_wave_difficulty()


func _apply_wave_difficulty() -> void:
	spawn_timer.wait_time = maxf(MIN_SPAWN_INTERVAL, BASE_SPAWN_INTERVAL - (wave - 1) * SPAWN_INTERVAL_STEP)


func _pick_enemy_kind() -> Enemy.Kind:
	var roll := randf()
	if wave >= TANK_FROM_WAVE and roll < TANK_CHANCE:
		return Enemy.Kind.TANK
	if wave >= RUNNER_FROM_WAVE and roll < RUNNER_CHANCE:
		return Enemy.Kind.RUNNER
	return Enemy.Kind.CHASER


func _spawn_enemy() -> void:
	if game_over or _choosing_dodge:
		return

	var enemy := ENEMY_SCENE.instantiate() as Enemy
	add_child(enemy)
	enemy.position = _random_edge_position()
	enemy.set_kind(_pick_enemy_kind())
	enemy.speed *= 1.0 + (wave - 1) * SPEED_GROWTH_PER_WAVE
	enemy.health += int((wave - 1) / float(HEALTH_PER_WAVES))
	enemy.died.connect(_on_enemy_died)


func _on_player_damaged() -> void:
	_shake_label(health_label, 7.0)


func _on_player_died() -> void:
	game_over = true
	get_tree().paused = false
	spawn_timer.stop()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()
	if score > high_score:
		high_score = score
		best_label.text = "Best: %d" % high_score
		_save_high_score()
	game_over_label.show()


func _on_enemy_died(enemy_position: Vector2, xp_value: int) -> void:
	score += 1
	add_shake(2.5)
	_update_hud()
	# Spawning physics nodes from inside a collision callback is not allowed.
	_spawn_xp_orbs.call_deferred(enemy_position, xp_value)


func _spawn_xp_orbs(enemy_position: Vector2, xp_value: int) -> void:
	for i in range(xp_value):
		var orb := XP_ORB_SCENE.instantiate()
		add_child(orb)
		orb.value = 1
		orb.global_position = enemy_position + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))


func _on_player_leveled_up(_new_level: int) -> void:
	_pending_upgrades += 1


func _on_upgrade_chosen(card: Dictionary) -> void:
	card["apply"].call()

	if _choosing_dodge:
		_choosing_dodge = false
		get_tree().paused = false
		return

	_pending_upgrades -= 1
	if _pending_upgrades > 0:
		_show_upgrades()
	else:
		get_tree().paused = false
		_pop(level_label, 1.5, 0.3)


func _show_upgrades() -> void:
	var pool := _upgrade_pool.filter(func(card: Dictionary) -> bool:
		return not card.has("requires") or card["requires"] == player.dodge_name()
	)
	pool.shuffle()
	get_tree().paused = true
	upgrade_screen.show_cards("Level up", pool.slice(0, 3))


func _unhandled_input(event: InputEvent) -> void:
	if game_over and event.is_action_pressed("ui_accept"):
		get_tree().reload_current_scene()


func _update_hud() -> void:
	score_label.text = "Score: %d" % score
	health_label.text = "HP: %d" % player.health


func _random_edge_position() -> Vector2:
	var screen := get_viewport_rect().size

	match randi() % 4:
		0:
			return Vector2(randf_range(0.0, screen.x), -SPAWN_MARGIN)
		1:
			return Vector2(randf_range(0.0, screen.x), screen.y + SPAWN_MARGIN)
		2:
			return Vector2(-SPAWN_MARGIN, randf_range(0.0, screen.y))
		_:
			return Vector2(screen.x + SPAWN_MARGIN, randf_range(0.0, screen.y))


func _load_high_score() -> int:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return 0
	return int(config.get_value(SAVE_SECTION, SAVE_KEY, 0))


func _save_high_score() -> void:
	var config := ConfigFile.new()
	config.set_value(SAVE_SECTION, SAVE_KEY, high_score)
	config.save(SAVE_PATH)


func add_shake(strength: float) -> void:
	_shake_strength = maxf(_shake_strength, strength)


func _update_shake(delta: float) -> void:
	_shake_strength = move_toward(_shake_strength, 0.0, shake_decay * delta)
	position = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * _shake_strength


## Scale up and back down, pivoting from the control's centre.
func _pop(control: Control, peak: float = 1.5, duration: float = 0.3) -> void:
	var tween := create_tween()
	tween.tween_property(control, "scale", Vector2.ONE * peak, duration * 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, duration * 0.6) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)


## Shake a control horizontally without moving the whole scene.
func _shake_label(control: Control, strength: float = 7.0, duration: float = 0.22) -> void:
	var base := control.position
	var tween := create_tween()
	tween.tween_property(control, "position", base + Vector2(strength, 0.0), duration * 0.15)
	tween.tween_property(control, "position", base + Vector2(-strength, 0.0), duration * 0.15)
	tween.tween_property(control, "position", base + Vector2(strength * 0.5, 0.0), duration * 0.15)
	tween.tween_property(control, "position", base + Vector2(-strength * 0.5, 0.0), duration * 0.15)
	tween.tween_property(control, "position", base, duration * 0.2)


func _update_low_hp_pulse() -> void:
	var is_low: bool = player.health > 0 and player.health <= 1 and not game_over
	if is_low and _low_hp_tween == null:
		_low_hp_tween = create_tween().set_loops()
		_low_hp_tween.tween_property(health_label, "scale", Vector2(1.18, 1.18), 0.45) \
			.set_trans(Tween.TRANS_SINE)
		_low_hp_tween.tween_property(health_label, "scale", Vector2.ONE, 0.45) \
			.set_trans(Tween.TRANS_SINE)
	elif not is_low and _low_hp_tween != null:
		_low_hp_tween.kill()
		_low_hp_tween = null
		health_label.scale = Vector2.ONE

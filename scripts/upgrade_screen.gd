class_name UpgradeScreen
extends CanvasLayer

signal card_chosen(card: Dictionary)

const CARD_SCENE := preload("res://scenes/card.tscn")

@onready var cards_box: HBoxContainer = $Center/Cards


func show_cards(cards: Array) -> void:
	for child in cards_box.get_children():
		child.queue_free()
	for card_data in cards:
		var card := CARD_SCENE.instantiate() as UpgradeCard
		cards_box.add_child(card)
		card.setup(card_data["title"], card_data["desc"])
		card.pressed.connect(_on_card_pressed.bind(card_data))
	show()


func _on_card_pressed(card_data: Dictionary) -> void:
	hide()
	card_chosen.emit(card_data)

class_name UpgradeCard
extends Button

@onready var title_label: Label = $VBox/Title
@onready var desc_label: Label = $VBox/Desc


func setup(title: String, description: String) -> void:
	title_label.text = title
	desc_label.text = description

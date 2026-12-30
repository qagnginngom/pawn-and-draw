class_name CardData
extends Resource

## Data definition for a Pawn & Draw tactical card.
## All fields are explicitly typed for Godot 4 strict typing compatibility.

@export var id: String = ""
@export var title: String = "CARD"
@export var tag: String = "SPELL"
@export var target_mode: String = "instant"
@export var cost: int = 1
@export var description: String = ""
@export var accent_color: Color = Color(1.0, 0.78, 0.27)
@export var bg_color: Color = Color(0.11, 0.10, 0.16)


func duplicate_card() -> CardData:
	var c: CardData = CardData.new()
	c.id = id
	c.title = title
	c.tag = tag
	c.target_mode = target_mode
	c.cost = cost
	c.description = description
	c.accent_color = accent_color
	c.bg_color = bg_color
	return c

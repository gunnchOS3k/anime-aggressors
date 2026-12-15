extends Node
## Keeps roster-card bakes on a node that stays in the tree.
## The card coroutine used to stop at the first await, so tiles kept the stick figure.

func _ready() -> void:
	set_process(false)
	if not RenderingServer.frame_post_draw.is_connected(_after_draw):
		RenderingServer.frame_post_draw.connect(_after_draw)


func _after_draw() -> void:
	var cards = load("res://scripts/ui/fighter_card_portrait.gd")
	if cards != null and cards.has_method("advance_bakes"):
		cards.call("advance_bakes")

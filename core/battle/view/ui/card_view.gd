## One battle card, drawn: frame (skin texture or placeholder), name,
## kind, cooldown badge and effect text. Purely visual: the CardHand it
## sits in handles the mouse (cards overlap, so the hand decides which one
## is under the cursor).
class_name CardView
extends Control

const SIZE := Vector2(112, 160)
## Placeholder colors.
const MOVE_COLOR := Color(0.36, 0.5, 0.62)
const ATTACK_COLOR := Color(0.62, 0.36, 0.34)
const EDGE := Color(0.08, 0.08, 0.1)
const SELECTED := Color(1.0, 0.9, 0.3)

var skin: BattleUISkin
## The card's data, as BattleHUD.set_cards() gets it:
##   { "slot", "name", "move" (bool), "kind" (text), "summary",
##     "cooldown" (turns left, 0 = ready), "playable", "selected" }
var data: Dictionary = {}
var hovered := false


func _init() -> void:
	size = SIZE
	custom_minimum_size = SIZE
	pivot_offset = Vector2(SIZE.x / 2.0, SIZE.y)  # fans around the bottom center
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, SIZE)
	var move: bool = data.get("move", false)
	var frame: Texture2D = null
	if skin:
		frame = skin.card_move if move else skin.card_attack
	if frame:
		draw_texture_rect(frame, rect, false)
	else:
		# Placeholder frame: colored body, dark 2px border, title band.
		draw_rect(rect, EDGE)
		draw_rect(rect.grow(-2), MOVE_COLOR if move else ATTACK_COLOR)
		draw_rect(Rect2(4, 4, SIZE.x - 8, 20), Color(0, 0, 0, 0.35))
		# Art window placeholder.
		draw_rect(Rect2(8, 28, SIZE.x - 16, 52), Color(0, 0, 0, 0.2))

	var font := skin.font if skin and skin.font else get_theme_default_font()
	draw_string(font, Vector2(8, 19), str(data.get("name", "")), HORIZONTAL_ALIGNMENT_LEFT,
		SIZE.x - 16, 13, Color.WHITE)
	draw_string(font, Vector2(8, 96), str(data.get("kind", "")), HORIZONTAL_ALIGNMENT_LEFT,
		SIZE.x - 16, 10, Color(1, 1, 1, 0.75))
	draw_multiline_string(font, Vector2(8, 112), str(data.get("summary", "")),
		HORIZONTAL_ALIGNMENT_LEFT, SIZE.x - 16, 10, 4, Color.WHITE)

	# Cooldown badge, top right.
	var cooldown: int = data.get("cooldown", 0)
	if cooldown > 0:
		var badge := Rect2(SIZE.x - 26, 30, 20, 20)
		draw_rect(badge, EDGE)
		draw_string(font, badge.position + Vector2(6, 15), str(cooldown), HORIZONTAL_ALIGNMENT_LEFT,
			-1, 13, Color.WHITE)

	# Not playable: darkened.
	if not data.get("playable", false):
		draw_rect(rect, Color(0, 0, 0, 0.45))
	if data.get("selected", false):
		if skin and skin.card_selected:
			draw_texture_rect(skin.card_selected, rect, false)
		else:
			draw_rect(rect.grow(-1), SELECTED, false, 2.0)
	elif hovered and data.get("playable", false):
		draw_rect(rect.grow(-1), Color(1, 1, 1, 0.8), false, 2.0)

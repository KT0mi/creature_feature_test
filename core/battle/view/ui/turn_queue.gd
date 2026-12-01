## The turn queue in the middle of the top bar: a line split into slots,
## one marker per upcoming turn (yours or the enemy's), the turn happening
## now on the left and bigger. Hover a marker for whose turn it is.
class_name TurnQueue
extends Control

## Placeholder colors (from the mockup): you green, enemy red.
const YOU_COLOR := Color(0.25, 0.8, 0.2)
const ENEMY_COLOR := Color(0.85, 0.15, 0.15)
const LINE_COLOR := Color(0.1, 0.1, 0.1)
const MARKER := 16       # marker size (px)
const CURRENT := 24      # marker size of the turn happening now

var skin: BattleUISkin
## One Dictionary per upcoming turn, the current one first:
##   { "mine": bool, "letter": String ("" with one unit per side),
##     "tip": String (shown on hover) }
var entries: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = " "  # enables _get_tooltip()


func set_entries(p_entries: Array) -> void:
	entries = p_entries
	queue_redraw()


## Center of slot `i` (slots spread evenly, half a gap at both ends).
func _slot_center(i: int) -> Vector2:
	var n := maxi(entries.size(), 1)
	var step := size.x / n
	return Vector2(floorf(step * (i + 0.5)), floorf(size.y / 2.0))


func _draw() -> void:
	if entries.is_empty():
		return
	# The line, from the first marker to the last.
	var y := floorf(size.y / 2.0)
	draw_rect(Rect2(_slot_center(0).x, y - 1, _slot_center(entries.size() - 1).x - _slot_center(0).x, 2),
		LINE_COLOR)
	for i in entries.size():
		var e: Dictionary = entries[i]
		var c := _slot_center(i)
		var s := CURRENT if i == 0 else MARKER
		var rect := Rect2(c - Vector2.ONE * floorf(s / 2.0), Vector2.ONE * s)
		var tex: Texture2D = null
		if skin:
			if i == 0 and skin.queue_current:
				draw_texture_rect(skin.queue_current, rect, false)
			tex = skin.queue_you if e.mine else skin.queue_enemy
		if tex:
			var m := Rect2(c - Vector2.ONE * (MARKER / 2), Vector2.ONE * MARKER)
			draw_texture_rect(tex, m, false)
		else:
			# Placeholder: a filled circle, the current one with a ring.
			draw_circle(c, s / 2.0, YOU_COLOR if e.mine else ENEMY_COLOR)
			if i == 0:
				draw_arc(c, s / 2.0 + 2, 0, TAU, 24, Color.WHITE, 2.0)
		if e.get("letter", "") != "":
			draw_string(get_theme_default_font(), c + Vector2(-4, s / 2.0 + 10), e.letter,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.WHITE)


## Hover tooltip: whose turn that marker is.
func _get_tooltip(at_position: Vector2) -> String:
	if entries.is_empty():
		return ""
	var n := entries.size()
	var i := clampi(int(at_position.x / (size.x / n)), 0, n - 1)
	return ("Now: " if i == 0 else "In %d turn(s): " % i) + str(entries[i].get("tip", ""))

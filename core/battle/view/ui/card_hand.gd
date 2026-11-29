## A hand of cards (the MOVE hand or the ATTACK hand): cards overlap in a
## slight arc, the hovered one lifts up and comes to the front, the
## selected one stays lifted. A title above says what the hand is
## ("Move", "Attack - used").
##
## The hand handles the mouse itself (its cards ignore it): with
## overlapping cards it picks the hovered card first, then the topmost one
## under the cursor, so lifting a card never makes it lose the hover.
class_name CardHand
extends Control

## A card was clicked; `slot` is its deck slot (as BattleHUD sends it).
signal card_pressed(slot: int)

## How far the hovered card / the selected card rise (px).
const HOVER_LIFT := 24
const SELECTED_LIFT := 32
## Extra drop of the outer cards (px per card away from the middle): the arc.
const ARC := 6
## Gap between cards when there's room; they overlap when there isn't.
const GAP := 6
## Space left under the cards, to the bottom of the hand (and screen).
const BOTTOM_MARGIN := 10

var skin: BattleUISkin
## Tilt of each card away from the middle, in degrees. 0 = no tilt.
## Rotated pixel art and text get jagged edges (nearest filtering), so
## it's off by default; try 3-5 if you draw the cards with that in mind.
var fan_degrees := 0.0

var _title: Label
var _views: Array[CardView] = []
var _hovered := -1


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	tooltip_text = " "  # enables _get_tooltip()
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 13)
	_title.add_theme_color_override("font_outline_color", Color.BLACK)
	_title.add_theme_constant_override("outline_size", 4)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title)


func set_title(text: String) -> void:
	_title.text = text


## Replaces the cards. `cards`: entries as in CardView.data.
func set_cards(cards: Array) -> void:
	for v in _views:
		v.queue_free()
	_views.clear()
	for c in cards:
		var v := CardView.new()
		v.skin = skin
		v.data = c
		add_child(v)
		_views.append(v)
	if _hovered >= _views.size():
		_hovered = -1
	_layout()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_set_hovered(-1)


## Places the cards: centered, overlapping if they don't fit, outer cards
## a bit lower (arc) and tilted (fan_degrees). Hovered / selected lift.
func _layout() -> void:
	var n := _views.size()
	_title.position = Vector2(0, 0)
	_title.size = Vector2(size.x, 18)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if n == 0:
		return
	var w := CardView.SIZE.x
	var step := w + GAP
	if n > 1 and step * (n - 1) + w > size.x:
		step = (size.x - w) / (n - 1)  # overlap to fit
	var total := step * (n - 1) + w
	var left := floorf((size.x - total) / 2.0)
	var base_y := size.y - CardView.SIZE.y - BOTTOM_MARGIN
	for i in n:
		var v := _views[i]
		var from_mid := i - (n - 1) / 2.0
		var y := base_y + ARC * absf(from_mid)
		if v.data.get("selected", false):
			y -= SELECTED_LIFT
		elif i == _hovered and v.data.get("playable", false):
			y -= HOVER_LIFT
		v.position = Vector2(floorf(left + step * i), floorf(y))
		v.rotation_degrees = fan_degrees * from_mid
		v.hovered = i == _hovered
		# Hovered card on top, else left to right.
		v.z_index = 100 if i == _hovered else i
		v.queue_redraw()


## The card under `pos`: the hovered one if still under it, else the
## topmost (rightmost) one.
func _card_at(pos: Vector2) -> int:
	if _hovered != -1 and _hovered < _views.size() and _views[_hovered].get_rect().has_point(pos):
		return _hovered
	for i in range(_views.size() - 1, -1, -1):
		if _views[i].get_rect().has_point(pos):
			return i
	return -1


func _set_hovered(i: int) -> void:
	if i == _hovered:
		return
	_hovered = i
	_layout()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hovered(_card_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := _card_at(event.position)
		if i != -1:
			card_pressed.emit(int(_views[i].data.get("slot", i)))
			accept_event()


## Tooltip of the hovered card: its full text.
func _get_tooltip(at_position: Vector2) -> String:
	var i := _card_at(at_position)
	if i == -1:
		return ""
	var d := _views[i].data
	return "%s (%s)\n%s" % [d.get("name", ""), d.get("kind", ""), d.get("summary", "")]

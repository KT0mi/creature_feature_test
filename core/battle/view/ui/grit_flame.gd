## The grit button: a flame that fills from the bottom, one step per grit
## point. Click it to spend 1 grit (the creature becomes Focused).
##   usable     bright, outlined on hover
##   focused    grit already spent this turn: the flame flickers
##   otherwise  dimmed (no grit, already used this turn, not your turn)
## With the skin's flame_empty / flame_full textures it draws those (the
## full one revealed from the bottom up); without them, a drawn flame.
class_name GritFlame
extends Control

signal pressed

const SIZE := Vector2(64, 80)
const EMPTY_COLOR := Color(0.18, 0.12, 0.1)
const FULL_COLOR := Color(1.0, 0.55, 0.15)
const OUTLINE := Color(0.95, 0.75, 0.45)

## Placeholder flame outline in 0..1 coordinates (x right, y down): a
## teardrop with two side tongues, like the mockup.
const SHAPE := [
	Vector2(0.50, 0.00), Vector2(0.58, 0.18), Vector2(0.70, 0.10), Vector2(0.74, 0.30),
	Vector2(0.86, 0.26), Vector2(0.90, 0.50), Vector2(0.84, 0.72), Vector2(0.68, 0.90),
	Vector2(0.50, 1.00), Vector2(0.32, 0.90), Vector2(0.16, 0.72), Vector2(0.10, 0.50),
	Vector2(0.14, 0.26), Vector2(0.26, 0.30), Vector2(0.30, 0.10), Vector2(0.42, 0.18),
]

var skin: BattleUISkin
var grit := 0
var max_grit := 3
var focused := false
var usable := false
var _hover := false
var _time := 0.0


func _init() -> void:
	custom_minimum_size = SIZE
	size = SIZE
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func set_state(p_grit: int, p_max: int, p_focused: bool, p_usable: bool) -> void:
	grit = p_grit
	max_grit = maxi(p_max, 1)
	focused = p_focused
	usable = p_usable
	tooltip_text = _tooltip()
	queue_redraw()


func _process(delta: float) -> void:
	if focused:
		_time += delta
		queue_redraw()  # flicker


func _draw() -> void:
	# How much of the flame is lit: whole grit steps, in whole pixels.
	var fill_h := floorf(SIZE.y * grit / max_grit)
	var dim := 1.0 if usable or focused else 0.45
	# Focused: flicker between two brightnesses, 6 times a second.
	var glow := 1.0 + (0.25 if focused and int(_time * 6.0) % 2 == 0 else 0.0)
	modulate = Color(dim * glow, dim * glow, dim * glow)

	if skin and skin.flame_empty and skin.flame_full:
		draw_texture_rect(skin.flame_empty, Rect2(Vector2.ZERO, SIZE), false)
		if fill_h > 0:
			# Reveal the bottom `fill_h` pixels of the full flame.
			var tex_size := skin.flame_full.get_size()
			var src := Rect2(0, tex_size.y * (1.0 - fill_h / SIZE.y), tex_size.x, tex_size.y * fill_h / SIZE.y)
			draw_texture_rect_region(skin.flame_full, Rect2(0, SIZE.y - fill_h, SIZE.x, fill_h), src)
	else:
		var poly := PackedVector2Array()
		for p in SHAPE:
			poly.append((p * SIZE).floor())
		draw_colored_polygon(poly, EMPTY_COLOR)
		if fill_h > 0:
			# The lit part: the flame cut at the fill height.
			var cut := PackedVector2Array([Vector2(0, SIZE.y - fill_h), Vector2(SIZE.x, SIZE.y - fill_h),
				Vector2(SIZE.x, SIZE.y), Vector2(0, SIZE.y)])
			for part in Geometry2D.intersect_polygons(poly, cut):
				draw_colored_polygon(part, FULL_COLOR)
		poly.append(poly[0])
		draw_polyline(poly, OUTLINE, 2.0)
	# Grit count, small, at the bottom.
	draw_string(get_theme_default_font(), Vector2(0, SIZE.y - 4), "%d/%d" % [grit, max_grit],
		HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, 11, Color.WHITE)
	if _hover and usable:
		draw_rect(Rect2(Vector2.ZERO, SIZE), Color(1, 1, 1, 0.5), false, 1.0)


func _tooltip() -> String:
	var state := "Focused: your next card's luck rolls are rolled twice (best for you). End the turn Focused to become Guarded." if focused \
		else ("Click (or G) to spend 1 grit and become Focused." if usable
		else "Can't use grit now (none left, already used this turn, or not your turn).")
	return "Grit %d/%d - one per turn.\n%s" % [grit, max_grit, state]


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
		queue_redraw()
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if usable:
			pressed.emit()
		accept_event()

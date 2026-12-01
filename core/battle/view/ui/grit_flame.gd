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

func _tooltip() -> String:
	var state := "Focused: your next card's luck rolls are rolled twice (best for you). End the turn Focused to become Guarded." if focused \
		else ("Click (or G) to spend 1 grit and become Focused." if usable
		else "Can't use grit now (none left, already used this turn, or not your turn).")
	return "Grit %d/%d - one per turn.\n%s" % [grit, max_grit, state]

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if usable:
			pressed.emit()
		accept_event()

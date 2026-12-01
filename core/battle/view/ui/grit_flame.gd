## The grit button: a circle with a flame inside that grows with your grit.
## Click it (or G) to spend 1 grit: the creature becomes Focused.
##
## LAYERS, back to front (textures from BattleUISkin, see its "Grit flame"
## group; anything missing is drawn as a placeholder):
##   1. circle   the outline; its hover look while the button is usable;
##               broken once grit was used this turn
##   2. flame    a looping strip per grit count (none at 0 grit)
##   3. effect   one-shot strips drawn over the rest (grit gained)
##
## STATE MACHINE. Two kinds of input:
##   * set_state(): the STEADY state, from the battle (grit count, used
##     this turn, usable now). Always applied, never animates by itself,
##     so switching which creature is shown can't play wrong animations.
##   * play_gain() / play_break() / play_mend(): TRANSITIONS, called for
##     real battle events (GRIT_CHANGED +, GRIT_USED, the turn starting).
##     They queue up and play one after another.
## While a transition plays, it holds what it's about:
##   GAIN   the flame stays at the old count until the burst ends, then
##          grows one step (the next GAIN, if any, plays after that);
##   BREAK  the circle is replaced by the breaking strip; afterwards the
##          broken circle stays for the rest of the turn;
##   MEND   the circle is replaced by the mending strip; afterwards the
##          normal circle is back.
class_name GritFlame
extends Control

signal pressed

## Size used when the skin has no outline texture (otherwise the outline's
## size, e.g. 144 x 144).
const DEFAULT_SIZE := Vector2(144, 144)
## Clickable circle: radius as a fraction of the frame width (the outline
## art is a 112 px circle in a 144 px frame: 56 / 144).
const HIT_RADIUS := 56.0 / 144.0

enum Anim { GAIN, BREAK, MEND }

var skin: BattleUISkin

# Steady state (set_state).
var _grit := 0
var _max_grit := 3
var _focused := false
var _usable := false
## Grit already used this turn: the circle is broken until the next turn.
var _spent := false

# What's on screen.
## Flame level shown: lags behind _grit while GAIN animations play.
var _shown_grit := 0
## The circle shown as broken (follows _spent, but a BREAK / MEND
## animation decides it while it plays).
var _shown_broken := false
var _hover := false
## Time for the looping flame (seconds).
var _loop_time := 0.0
## Queued transitions; the first one is playing.
var _queue: Array[Anim] = []
## Time since the playing transition started (seconds).
var _anim_time := 0.0


func _ready() -> void:
	var s := frame_size()
	custom_minimum_size = s
	size = s
	mouse_filter = Control.MOUSE_FILTER_STOP
	_update_cursor()


## Size of one frame: the outline's (all flame art shares it).
func frame_size() -> Vector2:
	if skin and skin.flame_outline:
		return Vector2(skin.flame_outline.get_height(), skin.flame_outline.get_height())
	return DEFAULT_SIZE


# --------------------------------------------------------------- inputs

## The steady state. `spent`: grit was already used this turn (one per
## turn), so the circle shows broken. `focused`: that grit is waiting for
## the next action. `usable`: the button can be clicked now.
func set_state(grit: int, max_grit: int, focused: bool, usable: bool, spent: bool) -> void:
	_grit = grit
	_max_grit = maxi(max_grit, 1)
	_focused = focused
	_usable = usable
	_spent = spent
	# Snap what isn't being animated.
	if not _queue.has(Anim.GAIN):
		_shown_grit = grit
	if _queue.is_empty() or (_queue[0] != Anim.BREAK and _queue[0] != Anim.MEND):
		if not _queue.has(Anim.BREAK) and not _queue.has(Anim.MEND):
			_shown_broken = spent
	tooltip_text = _tooltip()
	_update_cursor()
	queue_redraw()


## A grit point was gained: burst, then the flame grows a step.
func play_gain() -> void:
	_enqueue(Anim.GAIN)


## Grit was spent: the circle breaks (and stays broken this turn).
func play_break() -> void:
	_enqueue(Anim.BREAK)


## The turn started and grit can be used again: the circle mends. Only
## if it's broken (or about to be, with a BREAK still queued).
func play_mend() -> void:
	if _shown_broken or _queue.has(Anim.BREAK):
		_enqueue(Anim.MEND)


func _enqueue(anim: Anim) -> void:
	_queue.append(anim)
	if _queue.size() == 1:
		_start(anim)


func _start(anim: Anim) -> void:
	_anim_time = 0.0
	if anim == Anim.BREAK or anim == Anim.MEND:
		_shown_broken = anim == Anim.BREAK  # the end look, used once it's done


## The playing transition is over: apply what it held back, start the next.
func _finish() -> void:
	var done: Anim = _queue.pop_front()
	if done == Anim.GAIN:
		# One step per gain; the last one lands on the real count.
		_shown_grit = mini(_shown_grit + 1, _grit) if _queue.has(Anim.GAIN) else _grit
	if _queue.is_empty():
		_shown_broken = _spent
	else:
		_start(_queue[0])


# ------------------------------------------------------------- playback

func _process(delta: float) -> void:
	_loop_time += delta
	if not _queue.is_empty():
		_anim_time += delta
		if _anim_time >= _duration(_anim_texture(_queue[0])):
			_finish()
	queue_redraw()


func _fps() -> float:
	return skin.flame_fps if skin and skin.flame_fps > 0.0 else 10.0


## Frames in a strip of square frames (1 for a single frame).
func _frames(tex: Texture2D) -> int:
	return maxi(1, tex.get_width() / maxi(tex.get_height(), 1))


## How long a one-shot strip plays; placeholders take 0.6 s.
func _duration(tex: Texture2D) -> float:
	return _frames(tex) / _fps() if tex else 0.6


func _anim_texture(anim: Anim) -> Texture2D:
	if skin == null:
		return null
	match anim:
		Anim.GAIN:
			return skin.flame_gain
		Anim.BREAK:
			return skin.flame_break
		_:
			return skin.flame_mend


## The looping flame strip for `grit` (null at 0): the strip for that count,
## or the highest one drawn so far.
func _level_texture(grit: int) -> Texture2D:
	if grit <= 0 or skin == null or skin.flame_levels.is_empty():
		return null
	return skin.flame_levels[mini(grit, skin.flame_levels.size()) - 1]


## Draws frame `frame` of strip `tex` over the whole control.
func _draw_frame(tex: Texture2D, frame: int, tint := Color.WHITE) -> void:
	var h := tex.get_height()
	var f := clampi(frame, 0, _frames(tex) - 1)
	draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), Rect2(f * h, 0, h, h), tint)


func _draw() -> void:
	# Not usable (enemy's turn, no grit): a bit darker, unless the broken
	# circle already says why.
	var tint := Color.WHITE if _usable or _shown_broken else Color(0.7, 0.7, 0.7)
	var playing: int = _queue[0] if not _queue.is_empty() else -1
	var anim_frame := int(_anim_time * _fps())

	# 1. The circle (or the strip that's breaking / mending it).
	if playing == Anim.BREAK or playing == Anim.MEND:
		var strip := _anim_texture(playing)
		if strip:
			_draw_frame(strip, anim_frame, tint)
		else:
			# No art yet: BREAK shows intact then broken, MEND the reverse.
			_draw_placeholder_circle((playing == Anim.BREAK) == (_anim_time > 0.3), tint)
	else:
		_draw_circle_layer(tint)

	# 2. The flame for the grit shown.
	var level := _level_texture(_shown_grit)
	if level:
		_draw_frame(level, int(_loop_time * _fps()) % _frames(level), tint)
	elif _shown_grit > 0:
		_draw_placeholder_flame(_shown_grit, tint)

	# 3. One-shot effects on top.
	if playing == Anim.GAIN:
		var gain := _anim_texture(Anim.GAIN)
		if gain:
			_draw_frame(gain, anim_frame)
		else:
			# Placeholder: an expanding ring.
			var t := _anim_time / 0.6
			draw_arc(size / 2.0, size.x * HIT_RADIUS * t, 0, TAU, 32, Color(1, 0.8, 0.3, 1.0 - t), 3.0)


## The steady circle: broken, hovered or normal.
func _draw_circle_layer(tint: Color) -> void:
	if _shown_broken:
		var broken: Texture2D = null
		if skin:
			broken = skin.flame_outline_broken
			if broken == null and skin.flame_break:
				# The last frame of the breaking strip.
				_draw_frame(skin.flame_break, _frames(skin.flame_break) - 1, tint)
				return
		if broken:
			_draw_frame(broken, 0, tint)
		else:
			_draw_placeholder_circle(true, tint)
		return
	var hover_tex: Texture2D = skin.flame_outline_hover if skin else null
	if _hover and _usable and hover_tex:
		_draw_frame(hover_tex, 0, tint)
	elif skin and skin.flame_outline:
		_draw_frame(skin.flame_outline, 0, tint)
		if _hover and _usable:
			# No hover art yet: a thin light ring just inside the circle.
			draw_arc(size / 2.0, size.x * HIT_RADIUS - 3.0, 0, TAU, 48, Color(1, 1, 1, 0.6), 2.0)
	else:
		_draw_placeholder_circle(false, tint)
		if _hover and _usable:
			draw_arc(size / 2.0, size.x * HIT_RADIUS - 3.0, 0, TAU, 48, Color(1, 1, 1, 0.6), 2.0)


func _draw_placeholder_circle(broken: bool, tint: Color) -> void:
	var r := size.x * HIT_RADIUS
	if broken:
		# Dashed: 8 pieces with gaps.
		for i in 8:
			var a := TAU * i / 8.0
			draw_arc(size / 2.0, r, a, a + TAU / 16.0, 6, Color(Color.BLACK, tint.a), 2.0)
	else:
		draw_arc(size / 2.0, r, 0, TAU, 48, Color.BLACK * tint, 2.0)


func _draw_placeholder_flame(grit: int, tint: Color) -> void:
	var r := size.x * HIT_RADIUS * (0.25 + 0.2 * grit)
	draw_circle(size / 2.0, r, Color(1.0, 0.55, 0.15) * tint)


# ---------------------------------------------------------------- mouse

func _update_cursor() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _usable else Control.CURSOR_ARROW


## Only the circle is clickable, not the frame's empty corners.
func _has_point(point: Vector2) -> bool:
	return point.distance_to(size / 2.0) <= size.x * HIT_RADIUS


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_ENTER:
		_hover = true
	elif what == NOTIFICATION_MOUSE_EXIT:
		_hover = false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _usable:
			pressed.emit()
		accept_event()


func _tooltip() -> String:
	var state: String
	if _focused:
		state = "Focused: your next card's luck rolls are rolled twice (best for you). End the turn Focused to become Guarded."
	elif _spent:
		state = "Grit already used this turn."
	elif _usable:
		state = "Click (or G) to spend 1 grit and become Focused."
	else:
		state = "Can't use grit now (none left, or not your turn)."
	return "Grit %d/%d - one per turn.\n%s" % [_grit, _max_grit, state]

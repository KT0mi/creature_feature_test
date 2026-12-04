##Battle scene interface
class_name BattleHUD
extends Control

#Passes slot index
signal card_pressed(slot: int)
signal end_turn_pressed
signal rematch_pressed
signal back_pressed
## The "Use grit" button was pressed (spend 1 grit: become Focused).
signal grit_pressed

## Layout, in screen pixels.
const BAR_HEIGHT := 48
const TAB_WIDTH := 240
const QUEUE_WIDTH := 480
## Widest a hand gets (on wide screens); narrower screens share out the
## room left beside the centre column (cards overlap when they must).
const HAND_WIDTH := 480
const HAND_HEIGHT := 220  # title + lifted card room + card + bottom margin
const HAND_MARGIN := 16   # from the screen's side
## Gap between each hand and the centre column (grit flame, End Turn).
const CENTER_GAP := 10
const END_TURN_SIZE := Vector2(140, 44)
## Placeholder bar color (mockup grey) and its bottom edge.
const BAR_COLOR := Color(0.5, 0.5, 0.5)
const BAR_EDGE := Color(0.1, 0.1, 0.1)

## The art; null or empty slots = placeholders. Set before adding to the tree.
var skin: BattleUISkin

var _bar: Panel
var _queue: TurnQueue
var _turn_label: Label
var _info: DropdownPanel
var _log: DropdownPanel
var _move_hand: CardHand
var _attack_hand: CardHand
var _flame: GritFlame
var _budget_label: Label
var _end_turn: Button
var _hint: Label
var _result_panel: PanelContainer
var _result_label: Label


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # clicks reach the board


func _ready() -> void:
	if skin == null:
		skin = BattleUISkin.new()  # all placeholders
	# The HUD's theme reaches every control in it, and the tooltips they
	# open (a tooltip uses the theme of the control it belongs to).
	theme = Theme.new()
	if skin.font:
		theme.default_font = skin.font
	var tooltip_style := skin.tooltip_style()
	if tooltip_style:
		# "TooltipPanel" is the theme type of Godot's tooltip popups.
		theme.set_stylebox("panel", "TooltipPanel", tooltip_style)
	var text_color = skin.text_on_frame()
	if text_color != null:
		theme.set_color("font_color", "TooltipLabel", text_color)
	_build_top_bar()
	_build_bottom()
	_build_result_panel()
	_layout()
	get_viewport().size_changed.connect(_layout)


# ------------------------------------------------------------------ build

func _build_top_bar() -> void:
	_bar = Panel.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var bar_style := skin.top_bar_style()
	if bar_style:
		_bar.add_theme_stylebox_override("panel", bar_style)
	else:
		var style := StyleBoxFlat.new()
		style.bg_color = BAR_COLOR
		style.border_color = BAR_EDGE
		style.border_width_bottom = 2
		_bar.add_theme_stylebox_override("panel", style)
	add_child(_bar)

	_queue = TurnQueue.new()
	_queue.skin = skin
	add_child(_queue)

	# "Turn 3 - YOU" just under the queue; the build details on hover.
	_turn_label = Label.new()
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_label.add_theme_font_size_override("font_size", 14)
	_turn_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_turn_label.add_theme_constant_override("outline_size", 4)
	_turn_label.mouse_filter = Control.MOUSE_FILTER_PASS  # for its tooltip
	add_child(_turn_label)

	_info = DropdownPanel.new("Creature Info", false)
	_info.skin = skin
	_info.text_label.add_theme_font_size_override("normal_font_size", 14)
	_info.text_label.add_theme_font_size_override("bold_font_size", 14)
	_info.apply_skin()
	add_child(_info)
	_log = DropdownPanel.new("Battle Log", true)
	_log.skin = skin
	_log.text_label.add_theme_font_size_override("normal_font_size", 18)
	_log.text_label.add_theme_font_size_override("bold_font_size", 18)
	_log.apply_skin()
	add_child(_log)


func _build_bottom() -> void:
	_move_hand = CardHand.new()
	_move_hand.skin = skin
	_move_hand.card_pressed.connect(func(slot): card_pressed.emit(slot))
	add_child(_move_hand)
	_attack_hand = CardHand.new()
	_attack_hand.skin = skin
	_attack_hand.card_pressed.connect(func(slot): card_pressed.emit(slot))
	add_child(_attack_hand)

	_flame = GritFlame.new()
	_flame.skin = skin
	_flame.pressed.connect(func(): grit_pressed.emit())
	add_child(_flame)

	_budget_label = Label.new()
	_budget_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_budget_label.add_theme_font_size_override("font_size", 12)
	_budget_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_budget_label.add_theme_constant_override("outline_size", 4)
	add_child(_budget_label)
	
	_end_turn = Button.new()
	_end_turn.text = "End Turn"
	_end_turn.tooltip_text = "End your turn (Space). Ending it Focused makes you Guarded."
	_end_turn.focus_mode = Control.FOCUS_NONE  # Space is handled by the scene
	_end_turn.add_theme_font_size_override("font_size", 18)
	_end_turn.focus_mode = Control.FOCUS_NONE  # Space is handled by the scene
	_end_turn.pressed.connect(func(): end_turn_pressed.emit())
	add_child(_end_turn)

	_hint = Label.new()
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_font_size_override("font_size", 14)
	_hint.add_theme_color_override("font_outline_color", Color.BLACK)
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hint)

func _build_result_panel() -> void:
	# Result panel (hidden until the end).
	_result_panel = PanelContainer.new()
	if skin.panel_style():
		_result_panel.add_theme_stylebox_override("panel", skin.panel_style())
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_label = Label.new()
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_label.add_theme_font_size_override("font_size", 24)
	if skin.text_on_frame() != null:
		_result_label.add_theme_color_override("font_color", skin.text_on_frame())
	box.add_child(_result_label)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	for spec in [["Rematch", rematch_pressed], ["Back to lab", back_pressed]]:
		var b := Button.new()
		b.text = spec[0]
		var sig: Signal = spec[1]
		b.pressed.connect(func(): sig.emit())
		buttons.add_child(b)
	box.add_child(buttons)
	_result_panel.add_child(box)
	_result_panel.hide()
	add_child(_result_panel)

## Places everything from the screen size (all positions whole pixels).
func _layout() -> void:
	var screen := get_viewport_rect().size
	var mid := floorf(screen.x / 2.0)
	_bar.position = Vector2.ZERO
	_bar.size = Vector2(screen.x, BAR_HEIGHT)
	_info.place(Rect2(8, 0, TAB_WIDTH, BAR_HEIGHT), BAR_HEIGHT, screen.x)
	_log.place(Rect2(screen.x - TAB_WIDTH - 8, 0, TAB_WIDTH, BAR_HEIGHT), BAR_HEIGHT, screen.x)
	# The queue fills the bar between the two tabs (up to QUEUE_WIDTH).
	var queue_width := minf(QUEUE_WIDTH, screen.x - 2 * (TAB_WIDTH + 16))
	_queue.position = Vector2(floorf(mid - queue_width / 2), 0)
	_queue.size = Vector2(queue_width, BAR_HEIGHT)
	_turn_label.position = Vector2(mid - 200, BAR_HEIGHT + 2)
	_turn_label.size = Vector2(400, 20)

	# Bottom: the two hands at the sides, the grit flame and End Turn in a
	# centre column between them. The hands share the width that's left (the
	# screen's width varies: aspect "expand").
	var hand_top := screen.y - HAND_HEIGHT
	var center_width := maxf(_flame.size.x * GritFlame.HIT_RADIUS * 2.0, END_TURN_SIZE.x) + 2 * CENTER_GAP
	var hand_width := floorf(minf(HAND_WIDTH, (screen.x - 2 * HAND_MARGIN - center_width) / 2.0))
	_move_hand.position = Vector2(HAND_MARGIN, hand_top)
	_move_hand.size = Vector2(hand_width, HAND_HEIGHT)
	_attack_hand.position = Vector2(screen.x - HAND_MARGIN - hand_width, hand_top)
	_attack_hand.size = Vector2(hand_width, HAND_HEIGHT)
	_end_turn.size = END_TURN_SIZE
	_end_turn.position = Vector2(mid - END_TURN_SIZE.x / 2, screen.y - END_TURN_SIZE.y - 10)
	# The flame frame has empty corners around its circle (HIT_RADIUS): the
	# circle's bottom sits 8 px above End Turn, the budget line above it.
	var flame_size := _flame.size
	var circle_gap := flame_size.y * (0.5 - GritFlame.HIT_RADIUS)
	_flame.position = Vector2(mid - flame_size.x / 2, _end_turn.position.y - flame_size.y + circle_gap - 8)
	_budget_label.position = Vector2(mid - 80, _flame.position.y + circle_gap - 20)
	_budget_label.size = Vector2(160, 18)
	# The hint sits under the turn line: the middle of the screen is the
	# board's, the bottom the cards'.
	_hint.position = Vector2(mid - 320, BAR_HEIGHT + 20)
	_hint.size = Vector2(640, 20)

	_result_panel.size = Vector2(320, 140)
	_result_panel.position = (screen - _result_panel.size) / 2.0


## The part of the screen left for the board: under the top bar and its
## two text lines, above the resting cards (their tops). The battle scene
## centres the board in it.
func board_area() -> Rect2:
	var screen := get_viewport_rect().size
	var top := BAR_HEIGHT + 40.0
	var bottom := screen.y - CardHand.BOTTOM_MARGIN - CardView.SIZE.y
	return Rect2(0, top, screen.x, maxf(bottom - top, 1.0))


## I / L open and close the dropdowns (other keys belong to the scene).
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_I:
			_info.toggle()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_L:
			_log.toggle()
			get_viewport().set_input_as_handled()
			
# ------------------------------------------------------------- updates

## `text`: "Turn 3 - YOU" under the queue; `initiative`: details on hover.
func set_turn(text: String, initiative: String) -> void:
	_turn_label.text = text
	_turn_label.tooltip_text = initiative

## The turn queue markers, the current turn first. Entries:
##   { "mine": bool, "letter": String, "tip": String }
func set_turn_queue(entries: Array) -> void:
	_queue.set_entries(entries)


func set_hint(text: String) -> void:
	_hint.text = text


func set_unit_info(bbcode: String) -> void:
	_info.text_label.text = bbcode



func add_log(line: String) -> void:
	_log.text_label.append_text("> " + line + "\n")


## Text colours (as "#rrggbb" for BBCode) for the panels: your side, the
## enemy's, and highlights (statuses). Light ones on the dark placeholder
## panels, dark ones on a light frame (skin.frame_texture).
func team_color(mine: bool) -> String:
	if skin.text_on_frame() != null:
		return "#1f4fa0" if mine else "#a02a1f"
	return "#9fd3ff" if mine else "#ffb3a7"


func highlight_color() -> String:
	return "#7a5200" if skin.text_on_frame() != null else "#ffd966"

## The grit button's steady state (see GritFlame): `focused` = grit spent
## for the next action, `usable` = it can be clicked now, `spent` = grit
## already used this turn (the circle shows broken).
func set_grit(grit: int, max_grit: int, focused: bool, usable: bool, spent: bool) -> void:
	_flame.set_state(grit, max_grit, focused, usable, spent)


## Grit button transitions, for battle events of the creature it shows.
func grit_gained() -> void:
	_flame.play_gain()


func grit_spent() -> void:
	_flame.play_break()


func grit_ready() -> void:
	_flame.play_mend()


func set_end_turn_enabled(on: bool) -> void:
	_end_turn.disabled = not on


## The active creature's deck, split into the two hands. `cards` entries:
##   { "slot", "name", "move" (bool), "kind", "summary",
##     "cooldown" (turns left), "playable", "selected" }
## `budget`: one line about the card budget ("1/2 cards, attack ready").
## `attack_used`: the turn's attack is spent (shown on the attack hand).
func set_cards(cards: Array, budget: String, attack_used := false) -> void:
	var moves := cards.filter(func(c): return c.get("move", false))
	var attacks := cards.filter(func(c): return not c.get("move", false))
	_move_hand.set_cards(moves)
	_attack_hand.set_cards(attacks)
	_move_hand.set_title("Move" if not moves.is_empty() else "")
	_attack_hand.set_title(("Attack - used" if attack_used else "Attack") if not attacks.is_empty() else "")
	_budget_label.text = budget
	

func show_result(text: String) -> void:
	_result_label.text = text
	_result_panel.show()


func hide_result() -> void:
	_result_panel.hide()

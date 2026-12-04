## A tab in the top bar ("▼ Creature Info") that opens a panel hanging
## below the bar. Click the tab (or its hotkey, set by the HUD) to open /
## close it. The panel holds a RichTextLabel (`text_label`).
class_name DropdownPanel
extends Control

## Size of the panel when open (px).
var panel_size := Vector2(320, 250)
## Which side of the screen it hangs from: the panel lines up with the tab
## on that side.
var align_right := false
var skin: BattleUISkin

var tab: Button
var text_label: RichTextLabel
var _panel: PanelContainer
var _title := ""


func _init(title: String, p_align_right: bool) -> void:
	_title = title
	align_right = p_align_right
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	tab = Button.new()
	tab.flat = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.add_theme_font_size_override("font_size", 16)
	tab.pressed.connect(toggle)
	add_child(tab)

	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP  # don't click the board through it
	text_label = RichTextLabel.new()
	text_label.bbcode_enabled = true
	text_label.scroll_following = true
	text_label.add_theme_font_size_override("normal_font_size", 13)
	text_label.add_theme_font_size_override("bold_font_size", 13)
	_panel.add_child(text_label)
	_panel.hide()
	add_child(_panel)
	_update_tab()


## Applies the skin's panel background (call after setting `skin`).
func apply_skin() -> void:
	if skin and skin.panel_style():
		_panel.add_theme_stylebox_override("panel", skin.panel_style())
	# Dark text on the light frame: the panel's text and the tab's title
	# (the tab sits on the top bar, which uses the same frame).
	if skin and skin.text_on_frame() != null:
		var c: Color = skin.text_on_frame()
		text_label.add_theme_color_override("default_color", c)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			tab.add_theme_color_override(state, c)


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	_panel.visible = not _panel.visible
	_update_tab()


## Places the tab in the bar (`tab_rect`, in the HUD's coordinates) and the
## panel right below the bar (`bar_height`), on the tab's side.
func place(tab_rect: Rect2, bar_height: float, screen_width: float) -> void:
	tab.position = tab_rect.position
	tab.size = tab_rect.size
	var x := screen_width - panel_size.x - 8 if align_right else 8.0
	_panel.position = Vector2(x, bar_height + 4)
	_panel.size = panel_size


func _update_tab() -> void:
	# The arrow points down when closed (it opens downwards), up when open.
	var arrow := "▲" if is_open() else "▼"
	tab.text = "%s %s" % [_title, arrow] if align_right else "%s %s" % [arrow, _title]

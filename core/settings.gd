## Autoload "Settings": game-wide display settings.
##
## The game is drawn at 960 x 540 (Project Settings > Display > Window) and
## scaled up by WHOLE numbers only (stretch "viewport", scale "integer"), so
## every art pixel stays the same size: 2x on a 1080p screen, 4x on 4K. With
## aspect "expand", a screen of another shape shows a bit more of the game
## instead of black bars (a 20:9 phone at 2x: 1200 x 540).
##
## Desktop: the game starts FULLSCREEN (window/size/mode), because a window
## with a title bar can't be a full 1920 x 1080 on a 1080p monitor, so it
## would drop to 1x. F11 or Alt+Enter switch between fullscreen and a
## window sized to the biggest whole multiple of 960 x 540 that fits on the
## monitor. Phones: always fullscreen, nothing to switch.
##
## Running from the editor: Godot 4.4+ runs the game EMBEDDED in the
## editor's Game tab by default, where it can't go fullscreen or grow past
## the panel. To test this, turn off "Embed Game on Next Play" in the Game
## tab, or run an exported build.
extends Node
## F11 / Alt+Enter: fullscreen on and off (desktop only).
## _input (not _unhandled_input): a global hotkey must work whatever has
## the focus, before any scene or button can take the key.
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen") and not event.is_echo():
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


## Fullscreen <-> window (desktop only).
func toggle_fullscreen() -> void:
	if not OS.has_feature("pc"):
		return
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		set_windowed()
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## A window as big as possible at a WHOLE scale of the game's size (so it
## stays pixel-perfect), centred on its screen.
func set_windowed() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var base := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	var screen := DisplayServer.window_get_current_screen()
	# The part of the screen a window may use (no taskbar), minus the
	# window's own title bar and borders.
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var decorations := DisplayServer.window_get_size_with_decorations() - DisplayServer.window_get_size()
	var room := usable.size - decorations
	var scale := maxi(1, mini(room.x / base.x, room.y / base.y))
	var size := base * scale
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(usable.position + (usable.size - size - decorations) / 2)

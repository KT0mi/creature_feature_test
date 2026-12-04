@tool
## The battle UI's art, in one resource: every slot is optional. Anything
## left empty is drawn as a placeholder in code, so the UI works before
## the art exists and each piece can be swapped in on its own.
##
## Sizes are in SCREEN pixels at the game's 1080x768 viewport, the same
## density as the creatures (camera zoom 1: one art pixel = one screen
## pixel). See "docs/Battle System/Battle UI Assets.md" for the full list and sizes.
##
## Make one in the FileSystem (New Resource > BattleUISkin), fill the slots
## you have art for, and set it on the BattleScene node's `ui_skin` (or
## leave it empty to use all placeholders).
class_name BattleUISkin
extends Resource

@export_group("Bars and panels")
## ONE 9-slice frame for every box of the UI: the top bar, the dropdown
## panels, the result panel and the tooltips (unless a piece has its own
## StyleBox below). Its corners stay as drawn; its edges and centre stretch.
## Export it as a PNG (Godot can't read .ase files).
@export var frame_texture: Texture2D:
	set(value):
		frame_texture = value
		_frame_style = null
## The frame's 9-slice margins in pixels (left, top, right, bottom): the
## parts that never stretch. Keep every shading detail inside them, or it
## gets stretched along the whole edge. For nine_slice.ase (36 x 36): the
## top-right highlight ends at row 10 and the bottom-right dither starts at
## row 24, hence top 11 and bottom 12.
@export var frame_margins: Vector4i = Vector4i(10, 11, 8, 12):
	set(value):
		frame_margins = value
		_frame_style = null
## Space between the frame and what's inside it (text), in pixels.
@export var frame_padding: Vector4i = Vector4i(8, 8, 8, 8):
	set(value):
		frame_padding = value
		_frame_style = null
## Text drawn ON the frame (panel text, dropdown tabs, tooltips, result).
## The default is the darkest colour of nine_slice.ase, for its light centre.
@export var frame_text_color: Color = Color8(25, 5, 41)
## Own StyleBoxes, if a piece should look different from the shared frame.
## Top bar: 1080 x 48.
@export var top_bar: StyleBox
## Background of the dropdown panels (creature info, battle log), 9-slice.
@export var panel: StyleBox
## Tooltips (the popups when hovering cards, the grit flame...).
@export var tooltip: StyleBox

@export_group("Turn queue")
## Marker of one of YOUR creatures' turns (16 x 16), and the enemy's.
@export var queue_you: Texture2D
@export var queue_enemy: Texture2D
## Drawn under the marker of the turn happening NOW (24 x 24).
@export var queue_current: Texture2D

@export_group("Cards")
## Card frames (112 x 160): the whole card, text is drawn on top.
@export var card_move: Texture2D
@export var card_attack: Texture2D
## Drawn over the card when it's selected (112 x 160, mostly transparent).
@export var card_selected: Texture2D

@export_group("Grit flame")
## The grit button (GritFlame). Every texture is one square frame (e.g.
## 144 x 144) or a horizontal STRIP of square frames (frame count = width /
## height), all frames the same size, played at `flame_fps`.
## The black circle, always drawn (one frame).
@export var flame_outline: Texture2D
## The circle while the mouse is over a usable button (one frame).
@export var flame_outline_hover: Texture2D
## The circle after grit was used this turn (one frame). Empty = the last
## frame of `flame_break`.
@export var flame_outline_broken: Texture2D
## Looping flame for each grit count: [0] = 1 grit, [1] = 2 grit, ... A
## count with no strip yet uses the highest one there is.
@export var flame_levels: Array[Texture2D] = []
## One-shot strips: a grit gained (drawn over the flame); the circle
## breaking when grit is used; the circle mending at the start of the
## turn when grit can be used again (both drawn instead of the circle).
@export var flame_gain: Texture2D
@export var flame_break: Texture2D
@export var flame_mend: Texture2D
## Frames per second of every flame animation (the .ase uses 100 ms).
@export var flame_fps: float = 10.0


@export_group("Font")
## Font for all the battle UI text (a pixel font at its native size looks
## best). Empty = Godot's default font.
@export var font: Font



# The shared frame, built once from frame_texture (rebuilt when it changes).
var _frame_style: StyleBoxTexture


## The shared 9-slice frame as a StyleBox, or null without frame_texture.
func frame_style() -> StyleBox:
	if frame_texture == null:
		return null
	if _frame_style == null:
		_frame_style = StyleBoxTexture.new()
		_frame_style.texture = frame_texture
		_frame_style.texture_margin_left = frame_margins.x
		_frame_style.texture_margin_top = frame_margins.y
		_frame_style.texture_margin_right = frame_margins.z
		_frame_style.texture_margin_bottom = frame_margins.w
		_frame_style.content_margin_left = frame_padding.x
		_frame_style.content_margin_top = frame_padding.y
		_frame_style.content_margin_right = frame_padding.z
		_frame_style.content_margin_bottom = frame_padding.w
	return _frame_style


## The StyleBox for each piece: its own if set, else the shared frame, else
## null (the HUD then draws its placeholder).
func top_bar_style() -> StyleBox:
	return top_bar if top_bar else frame_style()


func panel_style() -> StyleBox:
	return panel if panel else frame_style()


func tooltip_style() -> StyleBox:
	return tooltip if tooltip else frame_style()


## The colour for text on a frame: frame_text_color when the shared frame
## is in use, else null (keep the default light text of the placeholders).
func text_on_frame() -> Variant:
	return frame_text_color if frame_texture else null

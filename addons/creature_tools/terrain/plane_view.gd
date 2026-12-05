## Shows one piece of terrain art (a texture region), zoomed (whole numbers
## for the big view, below 1 for thumbnails), with the iso PLANE drawn on it: the cell's diamond (the top face
## units stand on) centred on the art's anchor, and a cross at the anchor.
## Click the art to pick that pixel as the anchor (`picked`).
@tool
extends Control

signal picked(pixel: Vector2i)

const PLANE_COLOR := Color(1.0, 0.85, 0.2)

var texture: Texture2D
## The part of `texture` shown (a sheet's piece); empty = all of it.
var region := Rect2()
## The anchor, in the region's pixels; the diamond's size.
var anchor := Vector2.ZERO
var cell_size := Vector2i(128, 64)
var zoom := 2.0
## Thumbnails don't react to clicks.
var clickable := true


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func refresh() -> void:
	custom_minimum_size = _area().size * zoom
	mouse_default_cursor_shape = Control.CURSOR_CROSS if clickable else Control.CURSOR_ARROW
	queue_redraw()


func _area() -> Rect2:
	if texture == null:
		return Rect2(0, 0, 32, 32)
	return region if region.has_area() else Rect2(Vector2.ZERO, texture.get_size())


func _draw() -> void:
	if texture == null:
		return
	var area := _area()
	var size := area.size * zoom
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
	draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), area)
	# The plane: the cell's diamond centred on the anchor.
	var c := (anchor + Vector2(0.5, 0.5)) * zoom
	var hw := cell_size.x / 2.0 * zoom
	var hh := cell_size.y / 2.0 * zoom
	var d := PackedVector2Array([c + Vector2(0, -hh), c + Vector2(hw, 0), c + Vector2(0, hh), c + Vector2(-hw, 0), c + Vector2(0, -hh)])
	draw_polyline(d, PLANE_COLOR, 1.0)
	draw_line(c + Vector2(-6, 0), c + Vector2(6, 0), PLANE_COLOR, 1.0)
	draw_line(c + Vector2(0, -6), c + Vector2(0, 6), PLANE_COLOR, 1.0)


func _gui_input(event: InputEvent) -> void:
	if clickable and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT and texture != null:
		var px := Vector2i((event.position / zoom).floor())
		var area := _area()
		if px.x >= 0 and px.y >= 0 and px.x < int(area.size.x) and px.y < int(area.size.y):
			picked.emit(px)
			accept_event()

@tool
## The isometric board: the map's cells with their terrain, highlights,
## hover. Any size (the battle's BattleState.size). A tool script so the
## map editor (creature tools plugin) can draw its preview in the editor.
class_name BoardView
extends Node2D

## Size of the rectangle one isometric cell (diamond) fits in.
@export var cell_size := Vector2i(132, 65)

## Optional tile art, cell_size big, with the diamond centered. Leave empty
## for placeholder diamonds drawn in code.
@export var tile_texture: Texture2D


const COLOR_LIGHT := Color(0.33, 0.36, 0.42)
const COLOR_DARK := Color(0.28, 0.31, 0.37)
const COLOR_EDGE := Color(0.12, 0.13, 0.16)
const COLOR_HOVER := Color(1.0, 0.9, 0.3)

## What a highlighted cell means (colors below).
enum Mark { MOVE, TARGET, AREA, PATH, SELECTED }
const MARK_COLORS := {
	Mark.MOVE: Color(0.3, 0.6, 1.0, 0.45),
	Mark.TARGET: Color(1.0, 0.55, 0.2, 0.45),
	Mark.AREA: Color(1.0, 0.2, 0.2, 0.5),
	Mark.PATH: Color(0.4, 0.9, 1.0, 0.55),
	Mark.SELECTED: Color(1.0, 1.0, 1.0, 0.3),
}


## cell (Vector2i) -> Mark. Set with set_marks(); several layers merge,
## later ones on top.
var _marks: Array[Dictionary] = []
var _hover := Vector2i(-1, -1)
## cell -> text drawn on the cell (e.g. a trap symbol), set by the scene.
var cell_labels: Dictionary = {}
## The battle being shown: its size and terrain (set_state). Without one,
## a plain Grid.SIZE x Grid.SIZE board.
var state: BattleState


## Shows `p_state`'s board (size and terrain).
func set_state(p_state: BattleState) -> void:
	state = p_state
	queue_redraw()


func board_size() -> Vector2i:
	return state.size if state else Vector2i(Grid.SIZE, Grid.SIZE)


func _in_bounds(cell: Vector2i) -> bool:
	var s := board_size()
	return cell.x >= 0 and cell.y >= 0 and cell.x < s.x and cell.y < s.y



# --------------------------------------------------------------- geometry

## Screen position (relative to this node) of the TOP corner of `cell`.
func cell_top(cell: Vector2i) -> Vector2:
	return Vector2(floori((cell.x - cell.y) * cell_size.x / 2.0),
		floori((cell.x + cell.y) * cell_size.y / 2.0))


## Center of `cell`: where a creature's feet go.
func cell_center(cell: Vector2i) -> Vector2:
	return cell_top(cell) + Vector2(0, floori(cell_size.y / 2.0))

## The grid cell under `local` (a position relative to this node), or
## (-1, -1) if it's off the board.
func cell_at(local: Vector2) -> Vector2i:
	# Inverse of cell_top: x - y = 2 px / W, x + y = 2 py / H.
	var u := local.x / (cell_size.x / 2.0)
	var v := local.y / (cell_size.y / 2.0)
	var cell := Vector2i(floori((u + v) / 2.0), floori((v - u) / 2.0))
	return cell if _in_bounds(cell) else Vector2i(-1, -1)


## The whole board's bounding box, relative to this node (the top corner of
## cell (0, 0) is at (0, 0); a square board is centered on x = 0).
func board_rect() -> Rect2:
	var s := board_size()
	var hw := cell_size.x / 2.0
	var hh := cell_size.y / 2.0
	return Rect2(-s.y * hw, 0, (s.x + s.y) * hw, (s.x + s.y) * hh)


## The 4 corners of `cell`'s diamond (top, right, bottom, left).
func diamond(cell: Vector2i) -> PackedVector2Array:
	var top := cell_top(cell)
	var hw := cell_size.x / 2.0
	var hh := cell_size.y / 2.0
	return PackedVector2Array([top, top + Vector2(hw, hh), top + Vector2(0, cell_size.y),
		top + Vector2(-hw, hh)])


# ------------------------------------------------------------- highlights

## Replaces all highlights with `layers` (each a Dictionary cell -> Mark,
## drawn in order).
func set_marks(layers: Array[Dictionary]) -> void:
	_marks = layers
	queue_redraw()


func clear_marks() -> void:
	_marks = []
	queue_redraw()


func set_hover(cell: Vector2i) -> void:
	if cell != _hover:
		_hover = cell
		queue_redraw()



# ---------------------------------------------------------------- drawing

func _draw() -> void:
	var s := board_size()
	for y in s.y:
		for x in s.x:
			_draw_cell(Vector2i(x, y))
	for layer in _marks:
		for cell in layer:
			draw_colored_polygon(_inset(cell, 3.0), MARK_COLORS[layer[cell]])
	var font := ThemeDB.fallback_font
	for cell in cell_labels:
		var c := cell_center(cell)
		draw_string(font, c + Vector2(-20, 6), String(cell_labels[cell]),
			HORIZONTAL_ALIGNMENT_CENTER, 40, 14, Color(1, 1, 1, 0.85))
	if _in_bounds(_hover):
		_outline(_hover, COLOR_HOVER, 2.0)

## One cell: its terrain's tile art if it has one, else a placeholder
## (the terrain's colour, checkered, plus a simple mark per kind).
func _draw_cell(cell: Vector2i) -> void:
	var t: TerrainDef = state.terrain_at(cell) if state else null
	var tex: Texture2D = t.tile if t and t.tile else tile_texture
	var corner := cell_top(cell) - Vector2(cell_size.x / 2.0, 0).floor()
	if tex:
		draw_texture(tex, corner)
		return
	var base := t.color if t else COLOR_LIGHT
	var color := base if (cell.x + cell.y) % 2 == 0 else base.darkened(0.12)
	draw_colored_polygon(diamond(cell), color)
	_outline(cell, COLOR_EDGE, 1.0)
	if t == null:
		return
	var c := cell_center(cell)
	# The marks below were drawn for 166 px wide cells: scale them with it.
	var k := cell_size.x / 166.0
	match t.ground:
		TerrainDef.Ground.WALL:
			# A low block: the cell's diamond raised, with two darker sides.
			var lift := Vector2(0, -roundf(14 * k))
			var d := _inset(cell, 10.0 * k)
			draw_colored_polygon(PackedVector2Array([d[3], d[2], d[2] + lift, d[3] + lift]), base.darkened(0.3))
			draw_colored_polygon(PackedVector2Array([d[2], d[1], d[1] + lift, d[2] + lift]), base.darkened(0.45))
			var top := PackedVector2Array()
			for p in d:
				top.append(p + lift)
			draw_colored_polygon(top, base.lightened(0.25))
		TerrainDef.Ground.HOLE:
			# A pit: a darker inner diamond with a lighter rim at the back.
			draw_colored_polygon(_inset(cell, 8.0 * k), Color(0, 0, 0, 0.8))
			var d := _inset(cell, 8.0 * k)
			draw_polyline(PackedVector2Array([d[3], d[0], d[1]]), base.lightened(0.3), 2.0)
	if t.hides_occupant:
		# Grass tufts: little V shapes.
		for o in [Vector2(-34, -4), Vector2(-8, -14), Vector2(20, -2), Vector2(-14, 12), Vector2(36, 8), Vector2(8, 16)]:
			var p: Vector2 = (c + o * k).floor()
			draw_polyline(PackedVector2Array([p + Vector2(-5, -9) * k, p, p + Vector2(5, -9) * k]), base.lightened(0.35), maxf(1.0, 2.0 * k))
	elif t.ground == TerrainDef.Ground.OPEN and t.has_behaviour():
		# Something lives here (brambles): little thorny crosses.
		for o in [Vector2(-30, -2), Vector2(0, -14), Vector2(28, 0), Vector2(0, 14)]:
			var p: Vector2 = (c + o * k).floor()
			draw_line(p + Vector2(-5, -4) * k, p + Vector2(5, 4) * k, base.lightened(0.4), maxf(1.0, 2.0 * k))
			draw_line(p + Vector2(-5, 4) * k, p + Vector2(5, -4) * k, base.lightened(0.4), maxf(1.0, 2.0 * k))


func _outline(cell: Vector2i, color: Color, width: float) -> void:
	var d := diamond(cell)
	d.append(d[0])
	draw_polyline(d, color, width)


## The diamond shrunk by `px` pixels, so neighbouring highlights stay apart.
func _inset(cell: Vector2i, px: float) -> PackedVector2Array:
	var d := diamond(cell)
	var c := cell_center(cell)
	var out := PackedVector2Array()
	for p in d:
		out.append(p + (c - p).normalized() * px)
	return out

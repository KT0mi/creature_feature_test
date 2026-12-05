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
## Placeholder pits: their far walls and the lip of their near rim.
const COLOR_PIT_WALL := Color(0.38, 0.31, 0.26)
const COLOR_PIT_LIP := Color(0.75, 0.68, 0.6)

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
## The map's biome: which look each terrain uses (TerrainDef.tiles_for).
## Null = every terrain's default look.
var biome: Biome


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
	# Back to front (further rows first), so art taller than its cell (a
	# rock, a wall piece) overlaps the cells behind it, not the ones in front.
	for cell in _cells_back_to_front():
		_draw_cell(cell)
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


## Every cell, from the back of the board (top of the screen) to the front:
## by x + y, then x.
func _cells_back_to_front() -> Array[Vector2i]:
	var s := board_size()
	var out: Array[Vector2i] = []
	for depth in s.x + s.y - 1:
		for x in range(maxi(0, depth - s.y + 1), mini(depth, s.x - 1) + 1):
			out.append(Vector2i(x, depth - x))
	return out


# ------------------------------------------------------------- autotiling
# A cell's diamond has 4 SIDES, each shared with one grid neighbour, and 4
# CORNERS, each touching one diagonal neighbour:
#   NE side <-> (x, y-1)   SE side <-> (x+1, y)
#   SW side <-> (x, y+1)   NW side <-> (x-1, y)
#   top corner (between NW and NE) <-> (x-1, y-1)   right (NE, SE) <-> (x+1, y-1)
#   bottom (SE, SW) <-> (x+1, y+1)                  left (SW, NW) <-> (x-1, y+1)

## Neighbour step of each side: NE, SE, SW, NW.
const SIDE_STEPS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
## Each corner: [diagonal step, side before it, side after it] (side indices
## into SIDE_STEPS): top, right, bottom, left.
const CORNERS := [
	[Vector2i(-1, -1), 3, 0],
	[Vector2i(1, -1), 0, 1],
	[Vector2i(1, 1), 1, 2],
	[Vector2i(-1, 1), 2, 3],
]
## Where each piece is in the autotile sheet (column, row): the sides (NE,
## SE, SW, NW), the corners (top, right, bottom, left) and the base.
const SIDE_PIECES: Array[Vector2i] = [Vector2i(2, 0), Vector2i(2, 2), Vector2i(0, 2), Vector2i(0, 0)]
const CORNER_PIECES: Array[Vector2i] = [Vector2i(1, 0), Vector2i(2, 1), Vector2i(1, 2), Vector2i(0, 1)]
const BASE_PIECE := Vector2i(1, 1)


## Does `cell`'s terrain `t` join up with the cell one `step` away? Never
## off the board.
func _joins(t: TerrainDef, cell: Vector2i, step: Vector2i) -> bool:
	var n := cell + step
	return _in_bounds(n) and t.connects_to(state.terrain_at(n))


## Which of the 4 sides join (NE, SE, SW, NW) and which corners need their
## notch piece (top, right, bottom, left): both sides around it join, the
## diagonal cell doesn't.
func _joined_sides(t: TerrainDef, cell: Vector2i) -> Array[bool]:
	var out: Array[bool] = []
	for step in SIDE_STEPS:
		out.append(_joins(t, cell, step))
	return out


func _notched_corners(t: TerrainDef, cell: Vector2i, sides: Array[bool]) -> Array[bool]:
	var out: Array[bool] = []
	for c in CORNERS:
		out.append(sides[c[1]] and sides[c[2]] and not _joins(t, cell, c[0]))
	return out


## One cell: its terrain's autotile pieces, else its single tile, else a
## placeholder (which joins up the same way).
func _draw_cell(cell: Vector2i) -> void:
	var t: TerrainDef = state.terrain_at(cell) if state else null
	var look: TerrainTiles = t.tiles_for(biome) if t else null
	if look and look.autotile:
		_draw_autotile(cell, t, look)
		return
	var tex: Texture2D = tile_texture
	if look and look.tile:
		# The tile, or one of its variants (fixed per cell).
		var v := look.variant_index(cell)
		tex = look.tile if v == 0 else look.variants[v - 1]
	if tex:
		draw_texture(tex, _art_position(cell, Vector2(tex.get_size())))
		return
	_draw_placeholder(cell, t, look)


## Where art of `size` goes on `cell`: centred on the cell, bottom-aligned
## with its diamond (art taller than a cell rises above it).
func _art_position(cell: Vector2i, size: Vector2) -> Vector2:
	var box := cell_top(cell) - Vector2(cell_size.x / 2.0, 0)
	return (box + Vector2((cell_size.x - size.x) / 2.0, cell_size.y - size.y)).floor()


## The 9-piece sheet: base, then the sides that don't join, then the
## corners that need a notch. Pieces taller than a cell are bottom-aligned.
func _draw_autotile(cell: Vector2i, t: TerrainDef, look: TerrainTiles) -> void:
	var sheet: Texture2D = look.autotile
	var piece := (Vector2(sheet.get_size()) / 3.0).floor()
	var at := _art_position(cell, piece)
	var draw_piece := func(slot: Vector2i) -> void:
		draw_texture_rect_region(sheet, Rect2(at, piece), Rect2(Vector2(slot) * piece, piece))
	# The base, or one of the variants instead (fixed per cell).
	var v := look.variant_index(cell)
	if v == 0:
		draw_piece.call(BASE_PIECE)
	else:
		draw_texture(look.variants[v - 1], _art_position(cell, Vector2(look.variants[v - 1].get_size())))
	var sides := _joined_sides(t, cell)
	for i in 4:
		if not sides[i]:
			draw_piece.call(SIDE_PIECES[i])
	var notches := _notched_corners(t, cell, sides)
	for i in 4:
		if notches[i]:
			draw_piece.call(CORNER_PIECES[i])


## No art yet: the terrain's colour (checkered), with a strong outline where
## the neighbour doesn't join and only a faint grid line where it does (so a
## patch of grass reads as one patch, and cells stay countable). A
## hole is dark, with a wall face along its back sides that don't join and a
## lighter lip along its front ones, plus a little wall at a back notch.
func _draw_placeholder(cell: Vector2i, t: TerrainDef, look: TerrainTiles) -> void:
	var d := diamond(cell)  # top, right, bottom, left
	var base: Color = look.color if look else COLOR_LIGHT
	var hole := t != null and t.ground == TerrainDef.Ground.HOLE
	var fill := Color(0.05, 0.04, 0.06) if hole else (base if (cell.x + cell.y) % 2 == 0 else base.darkened(0.12))
	draw_colored_polygon(d, fill)
	var sides: Array[bool] = [false, false, false, false]
	if t:
		sides = _joined_sides(t, cell)
	# Side i runs from corner i to corner i + 1 (NE: top -> right ...).
	var wall := Vector2(0, roundf(cell_size.y * 0.3))
	for i in 4:
		var a := d[i]
		var b := d[(i + 1) % 4]
		if sides[i]:
			# Joined: seamless inside a pit; a faint grid line on ground, so
			# the cells stay countable.
			if not hole:
				draw_line(a, b, Color(COLOR_EDGE, 0.35), 1.0)
			continue
		if hole and (i == 0 or i == 3):
			# A back side: the far wall going down into the pit.
			for part in Geometry2D.intersect_polygons(PackedVector2Array([a, b, b + wall, a + wall]), d):
				draw_colored_polygon(part, COLOR_PIT_WALL)
			draw_line(a, b, COLOR_PIT_LIP, 2.0)
		elif hole:
			draw_line(a, b, COLOR_PIT_LIP, 2.0)  # the near rim's lip
		else:
			draw_line(a, b, COLOR_EDGE, 1.0)
	if hole and t:
		var notches := _notched_corners(t, cell, sides)
		if notches[0]:
			# Back notch: both back sides join, the cell behind doesn't: the
			# corner of the far wall shows at the top.
			var top := d[0]
			var hw := cell_size.x * 0.12
			var hh := cell_size.y * 0.12
			draw_colored_polygon(PackedVector2Array([top, top + Vector2(hw, hh), top + Vector2(hw, hh) + wall * 0.6,
				top + wall * 0.6, top + Vector2(-hw, hh) + wall * 0.6, top + Vector2(-hw, hh)]), COLOR_PIT_WALL)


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

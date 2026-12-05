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
## How deep the placeholder cubes are, as a fraction of the cell's height.
const PLACEHOLDER_DEPTH := 0.5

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
	# + the front cubes' side faces below the bottom edge.
	return Rect2(-s.y * hw, 0, (s.x + s.y) * hw, (s.x + s.y) * hh + depth())


## How far the cubes' side faces reach below their top face (placeholders;
## art brings its own).
func depth() -> float:
	return roundf(cell_size.y * PLACEHOLDER_DEPTH)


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
	if look and look.tile:
		# The tile, or one of its variants (fixed per cell).
		var v := look.variant_index(cell)
		var tex: Texture2D = look.tile if v == 0 else look.variants[v - 1]
		draw_texture(tex, _art_position(cell, Vector2(tex.get_size()), look))
		return
	if tile_texture:
		draw_texture(tile_texture, _art_position(cell, Vector2(tile_texture.get_size()), null))
		return
	_draw_placeholder(cell, t, look)


## Where art of `size` goes on `cell`: its anchor (TerrainTiles.anchor: the
## middle of its iso plane) on the cell's centre. Without a look: flat art,
## plane at the bottom.
func _art_position(cell: Vector2i, size: Vector2, look: TerrainTiles) -> Vector2:
	var anchor := look.anchor(size, cell_size) if look else \
		Vector2(floorf(size.x / 2.0), size.y - floorf(cell_size.y / 2.0))
	return (cell_center(cell) - anchor).floor()


## The 9-piece sheet. The pieces this cell needs (the base, the sides that
## don't join, the corners that need a notch), drawn by the sheet's row: the
## north row BEHIND the base (z -1), then the base, then the middle row,
## then the south row in front. Every piece placed by the anchor.
func _draw_autotile(cell: Vector2i, t: TerrainDef, look: TerrainTiles) -> void:
	var sheet: Texture2D = look.autotile
	var piece := (Vector2(sheet.get_size()) / 3.0).floor()
	var at := _art_position(cell, piece, look)
	var slots: Array[Vector2i] = []
	var sides := _joined_sides(t, cell)
	for i in 4:
		if not sides[i]:
			slots.append(SIDE_PIECES[i])
	var notches := _notched_corners(t, cell, sides)
	for i in 4:
		if notches[i]:
			slots.append(CORNER_PIECES[i])
	for row in 3:
		if row == 1:
			# The base (or one of the variants instead, fixed per cell),
			# between the north row and the rest.
			var v := look.variant_index(cell)
			if v == 0:
				draw_texture_rect_region(sheet, Rect2(at, piece), Rect2(Vector2(BASE_PIECE) * piece, piece))
			else:
				var alt: Texture2D = look.variants[v - 1]
				draw_texture(alt, _art_position(cell, Vector2(alt.get_size()), look))
		for slot in slots:
			if slot.y == row:
				draw_texture_rect_region(sheet, Rect2(at, piece), Rect2(Vector2(slot) * piece, piece))


## No art yet: a little iso-cube in the terrain's colour (checkered top,
## darker left face, darkest right face, PLACEHOLDER_DEPTH of the cell's
## height deep). The top has a strong outline where the terrain changes and
## a faint grid line inside a patch. A HOLE draws nothing: the faces of the
## cubes behind it are its far wall, the cubes in front hide the near one.
func _draw_placeholder(cell: Vector2i, t: TerrainDef, look: TerrainTiles) -> void:
	if t != null and t.ground == TerrainDef.Ground.HOLE:
		return
	var d := diamond(cell)  # top, right, bottom, left
	var base: Color = look.color if look else COLOR_LIGHT
	var down := Vector2(0, depth())
	# Side faces first (the top covers their upper edge).
	draw_colored_polygon(PackedVector2Array([d[3], d[2], d[2] + down, d[3] + down]), base.darkened(0.3))
	draw_colored_polygon(PackedVector2Array([d[2], d[1], d[1] + down, d[2] + down]), base.darkened(0.5))
	draw_colored_polygon(d, base if (cell.x + cell.y) % 2 == 0 else base.darkened(0.12))
	var sides: Array[bool] = [false, false, false, false]
	if t:
		sides = _joined_sides(t, cell)
	# Side i runs from corner i to corner i + 1 (NE: top -> right ...).
	for i in 4:
		var color := Color(COLOR_EDGE, 0.35) if sides[i] else COLOR_EDGE
		draw_line(d[i], d[(i + 1) % 4], color, 1.0)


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

@tool
## How one terrain LOOKS (in one biome): the board draws its cells from
## this. A TerrainDef has a default one (`tiles`) and one per biome
## (`biome_tiles`). How it BEHAVES stays on the TerrainDef.
##
## First match wins:
##   autotile  the 9-piece sheet: cells of the terrain join up (see below)
##   tile      one picture per cell
##   (neither) a placeholder in `color`, which joins up like an autotile
##
## AUTOTILE sheet: 9 pieces in a 3 x 3 grid, all the same size (placed by
## plane_center, like a tile), each where it shows on the cell:
##     [ NW side     ][ top corner    ][ NE side      ]
##     [ left corner ][ base          ][ right corner ]
##     [ SW side     ][ bottom corner ][ SE side      ]
## A cell uses the BASE, each SIDE whose neighbour doesn't join it, and
## each CORNER whose two sides join but whose diagonal doesn't (the notch
## inside a bend). Empty pieces draw nothing. Drawing order, by the sheet's
## ROW: the top row (NW side, top corner, NE side: the north pieces) goes
## BEHIND the base (z -1); then the base; then the middle row's corners;
## then the bottom row (SW side, bottom corner, SE side) in front.
##
## VERTICALITY: tiles can be little iso-cubes (a top face, the plane units
## stand on, and side faces below it). `plane_center` says which pixel of
## the art (of each piece, for a sheet) is the middle of that top face: it's
## put on the cell's centre. Cubes are drawn back to front, so a cube's
## front faces show where the cell in front of it is missing (a hole: the
## far wall of the pit), and are hidden everywhere else.
class_name TerrainTiles
extends Resource

## The pixel of the art (the tile, each variant, each autotile piece) that
## sits on the cell's centre: the middle of the iso plane (the top face).
## (-1, -1) = flat art: centred, with the plane at its bottom (a cell-sized
## diamond), as before.
@export var plane_center: Vector2i = Vector2i(-1, -1)
@export var tile: Texture2D
@export var autotile: Texture2D
## Extra looks for the plain middle of the terrain, so big areas don't look
## stamped: with `autotile`, alternatives to the sheet's BASE piece; with
## `tile`, alternatives to the tile. One cell each. Every cell picks one
## (or the original) from its position: always the same pick, no flicker.
@export var variants: Array[Texture2D] = []
## Placeholder colour while there's no art.
@export var color: Color = Color(0.33, 0.36, 0.42)


## The pixel of art of `size` that goes on the cell's centre (see
## plane_center), for cells of `cell_size`.
func anchor(size: Vector2, cell_size: Vector2i) -> Vector2:
	if plane_center.x < 0 or plane_center.y < 0:
		return Vector2(floorf(size.x / 2.0), size.y - floorf(cell_size.y / 2.0))
	return Vector2(plane_center)


## Which look `cell` uses among the original and the variants: 0 = the
## original, i = variants[i - 1]. A fixed hash of the position.
func variant_index(cell: Vector2i) -> int:
	if variants.is_empty():
		return 0
	var h := (cell.x * 73856093) ^ (cell.y * 19349663)
	return absi(h) % (variants.size() + 1)

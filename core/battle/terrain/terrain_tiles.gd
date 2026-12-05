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
## AUTOTILE sheet: 9 pieces in a 3 x 3 grid, each one cell big (or taller,
## then drawn bottom-aligned), placed where it shows on the cell:
##     [ NW side     ][ top corner    ][ NE side      ]
##     [ left corner ][ base          ][ right corner ]
##     [ SW side     ][ bottom corner ][ SE side      ]
## A cell draws the BASE, then each SIDE whose neighbour doesn't join it,
## then each CORNER whose two sides join but whose diagonal doesn't (the
## notch inside a bend). Empty pieces draw nothing.
class_name TerrainTiles
extends Resource

@export var tile: Texture2D
@export var autotile: Texture2D
## Extra looks for the plain middle of the terrain, so big areas don't look
## stamped: with `autotile`, alternatives to the sheet's BASE piece; with
## `tile`, alternatives to the tile. One cell each. Every cell picks one
## (or the original) from its position: always the same pick, no flicker.
@export var variants: Array[Texture2D] = []
## Placeholder colour while there's no art.
@export var color: Color = Color(0.33, 0.36, 0.42)


## Which look `cell` uses among the original and the variants: 0 = the
## original, i = variants[i - 1]. A fixed hash of the position.
func variant_index(cell: Vector2i) -> int:
	if variants.is_empty():
		return 0
	var h := (cell.x * 73856093) ^ (cell.y * 19349663)
	return absi(h) % (variants.size() + 1)

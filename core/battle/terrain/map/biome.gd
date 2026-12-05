@tool
## A kind of place battles happen in (grassland, mountains, swamp...): what
## it looks and sounds like around the board. Maps point to one
## (BattleMap.biome); terrains can have their own look per biome
## (TerrainDef.biome_tiles), so a plain in the mountains isn't a plain in
## the grassland.
##
## Lives as a .tres in res://creatures/biomes/. Everything is optional:
## the battle keeps its defaults for what's left empty.
class_name Biome
extends Resource

## Stable unique id.
@export var id: StringName
@export var name: String
@export_multiline var description: String

@export_group("Background")
## Picture behind the board, scaled to cover the screen (pixel art: draw it
## at the game's 960 x 540, or a whole fraction of it). Optional.
@export var background: Texture2D
## Without a picture: the two colours of the scrolling checker background.
@export var background_colors: PackedColorArray = PackedColorArray()

@export_group("Sound")
## Played (looping) during battles here. Optional.
@export var music: AudioStream
@export_group("")

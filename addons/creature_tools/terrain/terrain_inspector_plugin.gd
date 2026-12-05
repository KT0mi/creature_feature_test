## Adds the terrain tiles panel at the TOP of the inspector for a TerrainDef
## or a TerrainTiles (also when one is opened inside a terrain's .tres).
@tool
extends EditorInspectorPlugin

const TerrainTilesPanel := preload("res://addons/creature_tools/terrain/terrain_tiles_panel.gd")

var _context  # ToolsContext


func _init(context) -> void:
	_context = context


func _can_handle(object: Object) -> bool:
	return object is TerrainDef or object is TerrainTiles


func _parse_begin(object: Object) -> void:
	add_custom_control(TerrainTilesPanel.new(_context, object))

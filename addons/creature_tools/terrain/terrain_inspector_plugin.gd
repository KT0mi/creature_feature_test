## Adds the terrain tiles panel at the TOP of the inspector for a TerrainDef
## or a TerrainTiles (also when one is opened inside a terrain's .tres).
@tool
extends EditorInspectorPlugin

const TerrainTilesPanel := preload("res://addons/creature_tools/terrain/terrain_tiles_panel.gd")

var _context  # ToolsContext
var _undo: EditorUndoRedoManager


func _init(context, undo: EditorUndoRedoManager = null) -> void:
	_context = context
	_undo = undo


func _can_handle(object: Object) -> bool:
	return object is TerrainDef or object is TerrainTiles


func _parse_begin(object: Object) -> void:
	add_custom_control(TerrainTilesPanel.new(_context, object, _undo))

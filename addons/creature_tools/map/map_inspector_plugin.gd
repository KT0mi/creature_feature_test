## Adds the map editor panel at the TOP of the inspector whenever a
## BattleMap resource is being edited.
@tool
extends EditorInspectorPlugin

const MapPaintPanel := preload("res://addons/creature_tools/map/map_paint_panel.gd")

var _context  # ToolsContext
var _undo: EditorUndoRedoManager


func _init(context, undo: EditorUndoRedoManager) -> void:
	_context = context
	_undo = undo


func _can_handle(object: Object) -> bool:
	return object is BattleMap


func _parse_begin(object: Object) -> void:
	add_custom_control(MapPaintPanel.new(_context, object, _undo))

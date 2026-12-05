## Inspector panel for a BattleMap: paint its terrain, place spawns, resize
## it, see its problems and an isometric preview, all live.
##
## TOOLS (top row): one button per terrain in res://creatures/terrain/
## (its symbol and name), then "Spawn A" / "Spawn B" (team 0 / team 1).
##   left click / drag   paint the tool's terrain on every cell you cross
##   right click / drag  paint plain ground ("erase")
##   with a spawn tool   left click a cell to add it to that team's spawns
##                       (the next creature starts there) or remove it if
##                       it's already one; right click removes any spawn
## Every stroke (press, drag, release) is ONE undo step (Ctrl+Z); resizing
## is one too.
@tool
extends VBoxContainer

const MapGrid := preload("res://addons/creature_tools/map/map_grid.gd")

## Tool ids for the two spawn tools (terrain tools use their symbol).
const SPAWN_TOOLS := ["spawn_0", "spawn_1"]
const WARNING_COLOR := Color(1, 0.45, 0.4)
const MAX_SIDE := 12

var _context  # ToolsContext (untyped: preloaded scripts can't be types here)
var _map: BattleMap
var _undo: EditorUndoRedoManager  # null outside the editor: no undo

var _tool := "."
var _tools := ButtonGroup.new()
var _grid: MapGrid
var _width: SpinBox
var _height: SpinBox
var _info: Label
var _warnings: Label
var _preview_viewport: SubViewport
var _preview_board: BoardView
var _refresh_queued := false
var _syncing_size := false

# The map as it was when the current stroke started (for its undo step).
var _stroke_active := false
var _old_rows: PackedStringArray
var _old_spawns: Array = []


func _init(context, map: BattleMap, undo: EditorUndoRedoManager = null) -> void:
	_context = context
	_map = map
	_undo = undo
	_build_ui()


func _ready() -> void:
	_map.changed.connect(_queue_refresh)
	if Engine.is_editor_hint():
		EditorInterface.get_inspector().property_edited.connect(_on_property_edited)
	_refresh()


func _exit_tree() -> void:
	if _map.changed.is_connected(_queue_refresh):
		_map.changed.disconnect(_queue_refresh)
	if Engine.is_editor_hint() and EditorInterface.get_inspector().property_edited.is_connected(_on_property_edited):
		EditorInterface.get_inspector().property_edited.disconnect(_on_property_edited)


func _registry() -> Node:
	return _context.registry() if _context else null


# ----------------------------------------------------------------------- UI

func _build_ui() -> void:
	var title := Label.new()
	title.text = "Map editor"
	title.add_theme_font_size_override("font_size", 14)
	add_child(title)

	# Tools: one per terrain, then the spawn tools.
	var tools := HFlowContainer.new()
	var reg := _registry()
	var symbols: Array = reg.terrain_by_symbol.keys() if reg else ["."]
	symbols.sort()
	symbols.erase(".")
	symbols.push_front(".")  # plain first
	for sym in symbols:
		var t: TerrainDef = reg.terrain_by_symbol.get(sym) if reg else null
		var label := "%s  %s" % [sym, t.name if t and t.name != "" else (String(t.id) if t else "plain")]
		# Its colour in this map's biome (the look lives on TerrainTiles).
		tools.add_child(_tool_button(sym, label, t.color_for(_map.biome) if t else Color.GRAY,
			t.description if t else ""))
	tools.add_child(_tool_button(SPAWN_TOOLS[0], "Spawn A (you)", MapGrid.SPAWN_COLORS[0],
		"Team 0's start cells, in creature order: click to add, click again to remove."))
	tools.add_child(_tool_button(SPAWN_TOOLS[1], "Spawn B (enemy)", MapGrid.SPAWN_COLORS[1],
		"Team 1's start cells, in creature order: click to add, click again to remove."))
	add_child(tools)

	# Size.
	var size_row := HBoxContainer.new()
	var size_label := Label.new()
	size_label.text = "Size"
	size_row.add_child(size_label)
	_width = _spin(size_row)
	var x := Label.new()
	x.text = "x"
	size_row.add_child(x)
	_height = _spin(size_row)
	add_child(size_row)

	_grid = MapGrid.new()
	_grid.map = _map
	_grid.painted.connect(_on_painted)
	_grid.stroke_ended.connect(_end_stroke)
	_grid.hovered.connect(_on_hovered)
	var center := CenterContainer.new()
	center.add_child(_grid)
	add_child(center)

	_info = Label.new()
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_font_size_override("font_size", 11)
	_info.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	_info.text = "Left: paint / place spawn.  Right: erase to plain / remove spawn."
	add_child(_info)
	_warnings = Label.new()
	_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warnings.add_theme_color_override("font_color", WARNING_COLOR)
	add_child(_warnings)

	# Isometric preview: the real battle board view, scaled down.
	var preview_title := Label.new()
	preview_title.text = "Preview (as in battle; A/B = spawns)"
	preview_title.add_theme_font_size_override("font_size", 11)
	add_child(preview_title)
	var container := SubViewportContainer.new()
	container.stretch = false
	_preview_viewport = SubViewport.new()
	_preview_viewport.transparent_bg = true
	_preview_viewport.size = Vector2i(400, 220)
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_preview_board = BoardView.new()
	_preview_viewport.add_child(_preview_board)
	container.add_child(_preview_viewport)
	var preview_center := CenterContainer.new()
	preview_center.add_child(container)
	add_child(preview_center)


func _tool_button(id: String, text: String, color: Color, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_group = _tools
	b.tooltip_text = tip
	b.button_pressed = id == _tool
	b.add_theme_color_override("icon_normal_color", color)
	# A coloured swatch as the button's icon.
	var img := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(color)
	b.icon = ImageTexture.create_from_image(img)
	b.toggled.connect(func(on: bool) -> void:
		if on:
			_tool = id)
	return b


func _spin(parent: Control) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = 1
	s.max_value = MAX_SIDE
	s.value_changed.connect(func(_v: float) -> void: _on_size_changed())
	parent.add_child(s)
	return s


# ------------------------------------------------------------------ refresh

func _on_property_edited(_property: String) -> void:
	_queue_refresh()


func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh.call_deferred()


func _refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	var reg := _registry()
	var s := _map.size()
	_syncing_size = true  # don't treat this as the user resizing
	_width.value = s.x
	_height.value = s.y
	_syncing_size = false
	_grid.terrain_by_symbol = reg.terrain_by_symbol if reg else {}
	_grid.refresh()
	var problems := _map.problems(_grid.terrain_by_symbol) if reg else PackedStringArray()
	for team in 2:
		if _map.spawns(team).is_empty():
			problems.append("team %d has no spawn (its creatures start on the edge column)" % team)
	_warnings.text = "\n".join(problems)
	_warnings.visible = not problems.is_empty()
	_refresh_preview(reg)


## The preview board: a BattleState with the map's terrain, spawns as
## cell labels, scaled to fit.
func _refresh_preview(reg: Node) -> void:
	if reg == null:
		return
	var state := BattleState.new()
	state.set_terrain(_map.size(), reg.map_terrain(_map))
	_preview_board.set_state(state)
	_preview_board.biome = _map.biome  # each terrain's look in the map's biome
	var labels := {}
	for team in 2:
		var spawns := _map.spawns(team)
		for i in spawns.size():
			labels[spawns[i]] = "%s%d" % ["AB"[team], i + 1]
	_preview_board.cell_labels = labels
	var box := _preview_board.board_rect()
	var view := Vector2(_preview_viewport.size)
	var k := minf(1.0, minf((view.x - 8) / box.size.x, (view.y - 8) / box.size.y))
	_preview_board.scale = Vector2.ONE * k
	_preview_board.position = (view - box.size * k) / 2.0 - box.position * k
	_preview_board.queue_redraw()


func _on_hovered(cell: Vector2i, inside: bool) -> void:
	if not inside:
		_info.text = "Left: paint / place spawn.  Right: erase to plain / remove spawn."
		return
	var reg := _registry()
	var t: TerrainDef = reg.terrain_by_symbol.get(_map.symbol_at(cell)) if reg else null
	_info.text = "%s  %s%s" % [cell, t.name if t else "unknown '%s'" % _map.symbol_at(cell),
		("  -  " + t.description) if t and t.description != "" else ""]


# ----------------------------------------------------------------- editing

func _on_painted(cell: Vector2i, button: int) -> void:
	var first := not _stroke_active
	if first:
		_stroke_active = true
		_old_rows = _map.rows.duplicate()
		_old_spawns = [_map.spawns_team_0.duplicate(), _map.spawns_team_1.duplicate()]
	if _tool in SPAWN_TOOLS:
		# Spawns act on the press only (dragging would toggle them on and off).
		if first:
			_edit_spawn(cell, SPAWN_TOOLS.find(_tool), button == MOUSE_BUTTON_LEFT)
	else:
		_set_symbol(cell, "." if button == MOUSE_BUTTON_RIGHT else _tool)
	_grid.refresh()


## Adds `cell` to `team`'s spawns (or removes it if it's there / `add` is
## false). A cell is never a spawn of both teams.
func _edit_spawn(cell: Vector2i, team: int, add: bool) -> void:
	var mine: Array[Vector2i] = _map.spawns(team).duplicate()
	var other: Array[Vector2i] = _map.spawns(1 - team).duplicate()
	if not add:
		# Right click: whatever spawn is there goes.
		mine.erase(cell)
		other.erase(cell)
	elif mine.has(cell):
		mine.erase(cell)  # click a spawn again to remove it
	else:
		mine.append(cell)  # the next creature of this team starts here
		other.erase(cell)
	if team == 0:
		_map.spawns_team_0 = mine
		_map.spawns_team_1 = other
	else:
		_map.spawns_team_1 = mine
		_map.spawns_team_0 = other


func _set_symbol(cell: Vector2i, symbol: String) -> void:
	var rows := _map.rows.duplicate()
	var row := rows[cell.y]
	while row.length() <= cell.x:
		row += "."
	rows[cell.y] = row.substr(0, cell.x) + symbol + row.substr(cell.x + 1)
	_map.rows = rows


## The stroke is over: one undo step from where it started to now.
func _end_stroke() -> void:
	if not _stroke_active:
		return
	_stroke_active = false
	var new_spawns := [_map.spawns_team_0.duplicate(), _map.spawns_team_1.duplicate()]
	if _map.rows == _old_rows and new_spawns == _old_spawns:
		return
	_commit("Paint map", _old_rows, _old_spawns, _map.rows.duplicate(), new_spawns)


func _on_size_changed() -> void:
	if _syncing_size:
		return
	var w := int(_width.value)
	var h := int(_height.value)
	if Vector2i(w, h) == _map.size():
		return
	var old_rows := _map.rows.duplicate()
	var old_spawns := [_map.spawns_team_0.duplicate(), _map.spawns_team_1.duplicate()]
	# Rows padded with plain ground or cut; spawns off the new board dropped.
	var rows := PackedStringArray()
	for y in h:
		var row := old_rows[y] if y < old_rows.size() else ""
		rows.append(row.substr(0, w).rpad(w, "."))
	var spawns := []
	for team in 2:
		var kept: Array[Vector2i] = []
		for c in old_spawns[team]:
			if c.x < w and c.y < h:
				kept.append(c)
		spawns.append(kept)
	_commit("Resize map", old_rows, old_spawns, rows, spawns)


## Applies `new_*` as one undoable action (or directly outside the editor).
func _commit(action: String, old_rows: PackedStringArray, old_spawns: Array,
		new_rows: PackedStringArray, new_spawns: Array) -> void:
	var old0: Array[Vector2i] = old_spawns[0]
	var old1: Array[Vector2i] = old_spawns[1]
	var new0: Array[Vector2i] = new_spawns[0]
	var new1: Array[Vector2i] = new_spawns[1]
	if _undo == null:
		_map.rows = new_rows
		_map.spawns_team_0 = new0
		_map.spawns_team_1 = new1
		_map.emit_changed()
		return
	_undo.create_action("%s: %s" % [_map.id if _map.id != &"" else &"map", action])
	_undo.add_do_property(_map, &"rows", new_rows)
	_undo.add_do_property(_map, &"spawns_team_0", new0)
	_undo.add_do_property(_map, &"spawns_team_1", new1)
	_undo.add_undo_property(_map, &"rows", old_rows)
	_undo.add_undo_property(_map, &"spawns_team_0", old0)
	_undo.add_undo_property(_map, &"spawns_team_1", old1)
	# The map doesn't emit `changed` by itself, and the inspector needs to
	# redraw its arrays: on do AND undo.
	for method in [&"emit_changed", &"notify_property_list_changed"]:
		_undo.add_do_method(_map, method)
		_undo.add_undo_method(_map, method)
	_undo.commit_action()

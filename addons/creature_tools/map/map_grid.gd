## The map editor's paintable grid, drawn top-down (x right, y down, like
## Grid and BattleMap.rows): every cell in its terrain's colour with its
## symbol, spawn cells as numbered team circles.
##
## It only draws and reports the mouse: `painted` fires when a button goes
## down on a cell and again for every new cell the mouse is dragged over
## with the button held (one STROKE); `stroke_ended` when it's released.
## The panel decides what painting does.
@tool
extends Control

signal painted(cell: Vector2i, button: int)
signal stroke_ended
signal hovered(cell: Vector2i, inside: bool)

const SPAWN_COLORS := [Color(0.25, 0.6, 1.0), Color(1.0, 0.3, 0.25)]
const UNKNOWN := Color(0.6, 0.1, 0.5)  # a symbol no terrain uses
const GRID_LINE := Color(0, 0, 0, 0.5)

var map: BattleMap
## Terrain by symbol (from the registry), for colours.
var terrain_by_symbol: Dictionary = {}
var cell_px := 36

var _button := 0  # mouse button held during a stroke (0 = none)
var _last := Vector2i(-1, -1)
var _hover := Vector2i(-1, -1)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


## Call after the map or its size changed.
func refresh() -> void:
	var s := map.size() if map else Vector2i.ONE
	custom_minimum_size = Vector2(s * cell_px) + Vector2.ONE
	queue_redraw()


func _draw() -> void:
	if map == null:
		return
	var s := map.size()
	var font := get_theme_default_font()
	for y in s.y:
		for x in s.x:
			var cell := Vector2i(x, y)
			var rect := Rect2(Vector2(cell * cell_px), Vector2.ONE * cell_px)
			var sym := map.symbol_at(cell)
			var t: TerrainDef = terrain_by_symbol.get(sym)
			# The terrain's colour in the map's biome (its look's placeholder colour).
			var color: Color = t.color_for(map.biome) if t else UNKNOWN
			draw_rect(rect, color)
			if t:
				# A hint of the ground kind, so rock and hole read at a glance.
				match t.ground:
					TerrainDef.Ground.WALL:
						draw_rect(rect.grow(-cell_px * 0.2), color.lightened(0.25))
					TerrainDef.Ground.HOLE:
						draw_rect(rect.grow(-cell_px * 0.2), Color.BLACK)
			draw_rect(rect, GRID_LINE, false, 1.0)
			draw_string(font, rect.position + Vector2(3, 12), sym, HORIZONTAL_ALIGNMENT_LEFT,
				-1, 11, Color(1, 1, 1, 0.8))
	for team in 2:
		var spawns := map.spawns(team)
		for i in spawns.size():
			var c := Vector2(spawns[i] * cell_px) + Vector2.ONE * cell_px / 2.0
			draw_circle(c, cell_px * 0.3, SPAWN_COLORS[team])
			draw_arc(c, cell_px * 0.3, 0, TAU, 20, Color.BLACK, 1.5)
			draw_string(font, c + Vector2(-4, 5), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	if _inside(_hover):
		draw_rect(Rect2(Vector2(_hover * cell_px), Vector2.ONE * cell_px).grow(-1), Color(1, 0.9, 0.3), false, 2.0)


func _inside(cell: Vector2i) -> bool:
	if map == null:
		return false
	var s := map.size()
	return cell.x >= 0 and cell.y >= 0 and cell.x < s.x and cell.y < s.y


func _cell_at(pos: Vector2) -> Vector2i:
	return Vector2i((pos / cell_px).floor())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
			return
		if event.pressed:
			var cell := _cell_at(event.position)
			if _inside(cell):
				_button = event.button_index
				_last = cell
				painted.emit(cell, _button)
		elif _button != 0:
			_button = 0
			_last = Vector2i(-1, -1)
			stroke_ended.emit()
		accept_event()
	elif event is InputEventMouseMotion:
		var cell := _cell_at(event.position)
		if cell != _hover:
			_hover = cell
			hovered.emit(cell, _inside(cell))
			queue_redraw()
		# Dragging paints every new cell the mouse enters.
		if _button != 0 and cell != _last and _inside(cell):
			_last = cell
			painted.emit(cell, _button)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = Vector2i(-1, -1)
		hovered.emit(_hover, false)
		queue_redraw()

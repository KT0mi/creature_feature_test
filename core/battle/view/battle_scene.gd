## A playable 1v1 battle
## Player controls team 0
## AI controls team 1
class_name BattleScene
extends Node2D


const SCENE_PATH := "res://scenes/battle_scene.tscn"
const LAB_PATH := "res://debug/creature_lab.tscn"
const PLAYER_TEAM := 0
## Seconds per walked / pushed cell.
const STEP_TIME := 0.14
const JUMP_TIME := 0.2
const PUSH_STEP_TIME := 0.08


## Size of one board cell (the isometric diamond's box), so the tile art's
## size. The board is centred in the room the HUD leaves (between the top
## bar and the cards), whatever the screen's shape; 80 x 40 fits maps up to
## about 7 x 7 at the game's 960 x 540.
@export var cell_size := Vector2i(80, 40)
## The battle UI's art (BattleUISkin); empty = placeholders.
@export var ui_skin: BattleUISkin
## The map to fight on. Empty = one of the maps in res://creatures/maps/,
## picked with the battle's seed (none there: the plain 5x5 board).
@export var map: BattleMap

## While events are replayed, where each unit's VIEW is (unit -> cell):
## the rules already hold the final positions, but whether an enemy in
## tall grass is visible depends on where things are at that moment of the
## replay. Empty between replays (then the rules' positions count).
var _shown_cells := {}

## Set by open() before the scene enters the tree. Empty = random match-up.
var genomes_a: Array[Genome] = []
var genomes_b: Array[Genome] = []
var battle_seed := 1

var rules: BattleRules
## The enemy's AI, one for the whole battle: it remembers where hidden
## creatures may be between turns (EnemyBelief).
var board: BoardView
var hud: BattleHUD
var _units_root: Node2D
var _fx_root: Node2D
var _views := {}  # BattleUnit -> UnitView
var _ai: BattleAI

var _busy := false            # animating / enemy turn: no player input
var _selected_unit := -1      # index in rules.state.units
var _selected_slot := -1      # deck slot of the chosen card
var _hover_cell := Vector2i(-1, -1)

@export var camera_speed := 300.0
@onready var camera: Camera2D = $Camera2D

## Replaces the current scene with a battle between `a` (player) and `b`.
static func open(tree: SceneTree, a: Array[Genome], b: Array[Genome], seed: int) -> void:
	var scene: BattleScene = load(SCENE_PATH).instantiate()
	scene.genomes_a = a
	scene.genomes_b = b
	scene.battle_seed = seed
	var old := tree.current_scene
	tree.root.add_child(scene)
	tree.current_scene = scene
	if old:
		old.queue_free()


func _ready() -> void:
	board = BoardView.new()
	board.cell_size = cell_size
	add_child(board)
	# Units are y-sorted: creatures on rows nearer the camera draw on top.
	_units_root = Node2D.new()
	_units_root.y_sort_enabled = true
	add_child(_units_root)
	_fx_root = Node2D.new()  # floating texts, above everything on the board
	add_child(_fx_root)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = BattleHUD.new()
	hud.skin = ui_skin
	layer.add_child(hud)
	hud.card_pressed.connect(_on_card_pressed)
	hud.end_turn_pressed.connect(_on_end_turn)
	hud.grit_pressed.connect(_on_grit_pressed)
	hud.rematch_pressed.connect(func(): BattleScene.open(get_tree(), genomes_a, genomes_b, battle_seed + 1))
	hud.back_pressed.connect(func(): get_tree().change_scene_to_file(LAB_PATH))
	
	# The screen's size can change at any time (fullscreen <-> window, a
	# phone turning; aspect "expand" makes the game area follow): re-centre.
	get_viewport().size_changed.connect(_place_board)
	
	if genomes_a.is_empty() or genomes_b.is_empty():
		_random_matchup()
	_start_battle()

func _process(delta: float) -> void:
	# Camera movement (debug only, so raw keys instead of the InputMap).
	var dir := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D))
			- float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S))
			- float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)))
	# Divided by zoom so panning feels the same speed at every zoom level.
	# (No rounding needed: "Snap 2D Transforms to Pixel" is on in the project.)
	camera.position += dir * camera_speed * delta / camera.zoom.x

## Two random creatures, for running the scene on its own.
func _random_matchup() -> void:
	var gen := CreatureGenerator.new(PartRegistry)
	battle_seed = randi() % 100000
	genomes_a = [gen.random_genome(battle_seed * 2)]
	genomes_b = [gen.random_genome(battle_seed * 2 + 1)]


func _start_battle() -> void:
	var profiles := [_profiles(genomes_a), _profiles(genomes_b)]
	var names := [_names(genomes_a), _names(genomes_b)]
	var m: BattleMap = map if map else PartRegistry.random_map(battle_seed)
	var terrain: Array[TerrainDef] = []
	if m:
		terrain = PartRegistry.map_terrain(m)
	rules = BattleRules.new_battle(profiles[0], profiles[1], battle_seed, names[0], names[1], m, terrain)
	board.set_state(rules.state)
	_apply_biome(m.biome if m else null)
	# Center the board's bounding box on board_origin's x (any map size).
	_place_board()
	var genomes: Array[Genome] = []
	genomes.append_array(genomes_a)
	genomes.append_array(genomes_b)
	for i in rules.state.units.size():
		var view := UnitView.new()
		var baked := CreatureBaker.bake(genomes[i], PartRegistry.palettes, PartRegistry.key,
			PartRegistry.materials)
		_units_root.add_child(view)
		view.setup(rules.state.units[i], board, baked)
		_views[rules.state.units[i]] = view
	hud.add_log("[b]%s[/b] vs [b]%s[/b]%s" % [", ".join(names[0]), ", ".join(names[1]),
		"  on %s" % (m.name if m.name != "" else String(m.id)) if m else ""])
	_busy = true
	_ai = BattleAI.new(BattleAI.Mode.GREEDY, battle_seed * 31)
	_ai.watch(rules, 1 - PLAYER_TEAM)  # from the start cells, which are public
	await _play(rules.start())
	_next()

## Centres the board in the room the HUD leaves for it, and the camera on
## the screen (so world and screen coordinates match). Creatures follow.
func _place_board() -> void:
	var view := get_viewport_rect().size
	camera.position = (view / 2.0).floor()
	if hud == null or board == null:
		return
	var area := hud.board_area()
	var box := board.board_rect()
	var at := area.get_center() - (box.position + box.size / 2.0)
	# A board taller than the room starts at its top (cards may cover the
	# front row a little) rather than under the top bar.
	if box.size.y > area.size.y:
		at.y = area.position.y - box.position.y
	board.position = at.floor()
	board.queue_redraw()
	if rules != null:
		for u in _views:
			_views[u].sync(PLAYER_TEAM)

## The map's biome around the board: which look each terrain uses, the
## background (its picture, else its checker colours) and its music. No
## biome: the defaults.
func _apply_biome(biome: Biome) -> void:
	board.biome = biome
	board.queue_redraw()
	if biome == null:
		return
	var checker := get_node_or_null("CanvasLayer/ColorRect")
	if checker and biome.background_colors.size() >= 2:
		checker.color_a = biome.background_colors[0]
		checker.color_b = biome.background_colors[1]
	if biome.background:
		# Above the checker, behind everything else; covers the screen.
		var layer := CanvasLayer.new()
		layer.layer = -9
		add_child(layer)
		var picture := TextureRect.new()
		picture.texture = biome.background
		picture.set_anchors_preset(Control.PRESET_FULL_RECT)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(picture)
	if biome.music:
		var player := AudioStreamPlayer.new()
		player.stream = biome.music
		add_child(player)
		player.finished.connect(player.play)  # loop, whatever the import settings
		player.play()


func _profiles(list: Array[Genome]) -> Array[CombatProfile]:
	var out: Array[CombatProfile] = []
	for g in list:
		out.append(CombatProfile.from_genome(g, PartRegistry))
	return out


func _names(list: Array[Genome]) -> PackedStringArray:
	var out := PackedStringArray()
	for g in list:
		out.append(CreatureNamer.name_of(g, PartRegistry))
	return out


# ------------------------------------------------------------ turn flow

## After every batch of events: show the result, run the AI, or hand the
## turn to the player.
func _next() -> void:
	_sync()
	if rules.state.is_over():
		_busy = true
		var w := rules.state.winner
		hud.show_result("Draw" if w < 0 else ("You win!" if w == PLAYER_TEAM else "You lose"))
		hud.set_end_turn_enabled(false)
		hud.set_cards([], "")
		return
	if rules.state.active_team != PLAYER_TEAM:
		_enemy_turn()
		return
	_busy = false
	# Only the unit whose turn it is can act, so always select it (keeping
	# an older selection would grey out every card).
	_select_unit(rules.state.active_unit)
	_refresh_ui()


func _enemy_turn() -> void:
	_busy = true
	_refresh_ui()
	var ai := _ai
	for i in rules.state.units.size():
		var u := rules.state.units[i]
		if u.team != rules.state.active_team or not u.is_alive():
			continue
		for k in CombatRules.MAX_CARDS_PER_TURN:
			if rules.state.is_over():
				break
			var action := ai.choose_action(rules, i)
			if action == null:
				break
			await get_tree().create_timer(0.35).timeout
			await _play(rules.apply(action))
	if not rules.state.is_over():
		await get_tree().create_timer(0.25).timeout
		# Grit before ending the turn = Guarded until its next turn.
		if ai.wants_guard(rules, rules.state.active_unit):
			await _play(rules.focus(rules.state.active_unit))
		await _play(rules.end_turn())
	_next()

## "Use grit": the active creature spends 1 grit and becomes Focused. Its
## next card uses the focus; ending the turn turns it into Guarded.
func _on_grit_pressed() -> void:
	if _busy or rules.state.active_team != PLAYER_TEAM:
		return
	if not rules.can_focus(rules.state.active_unit):
		return
	_busy = true
	await _play(rules.focus(rules.state.active_unit))
	_busy = false
	_refresh_ui()


func _on_end_turn() -> void:
	if _busy or rules.state.active_team != PLAYER_TEAM:
		return
	_clear_card()
	_busy = true
	await _play(rules.end_turn())
	_next()


# ----------------------------------------------------------------- input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hover(board.cell_at(board.get_local_mouse_position()))
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_on_cell_clicked(board.cell_at(board.get_local_mouse_position()))
			MOUSE_BUTTON_RIGHT:
				_clear_card()
			MOUSE_BUTTON_WHEEL_UP:
				camera.zoom = (camera.zoom * 2.0).clamp(Vector2.ONE * 0.25, Vector2.ONE * 8.0)
			MOUSE_BUTTON_WHEEL_DOWN:
				camera.zoom = (camera.zoom * 0.5).clamp(Vector2.ONE * 0.25, Vector2.ONE * 8.0)

	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_clear_card()
			KEY_SPACE, KEY_ENTER:
				_on_end_turn()
			KEY_G:
				_on_grit_pressed()
			_:
				if event.keycode >= KEY_1 and event.keycode <= KEY_9:
					_on_card_pressed(event.keycode - KEY_1)


func _set_hover(cell: Vector2i) -> void:
	if cell == _hover_cell:
		return
	_hover_cell = cell
	board.set_hover(cell)
	_refresh_marks()
	_refresh_unit_info()
	_refresh_hint()  # the hit/crit odds depend on what's under the mouse



func _on_cell_clicked(cell: Vector2i) -> void:
	if _busy or not rules.in_bounds(cell):
		return
	if _selected_slot != -1:
		var action := _action_for(cell)
		if action != null:
			_play_action(action)
			return
	# Otherwise: select one of the player's units, or drop the card.
	var unit := rules.state.unit_at(cell)
	# The acting unit stays selected: others can't act now (hovering them
	# still shows their info). Clicking elsewhere just drops the card.
	_clear_card()


## The legal action for the selected card on `cell`. For aim-SELF cards,
## clicking anywhere in the area (or on the user) counts.
func _action_for(cell: Vector2i) -> BattleAction:
	var actions := _legal_for_slot()
	for a in actions:
		if a.target == cell:
			return a
	var card := _selected_card()
	if card != null and card.aim == BattleCard.Aim.SELF and actions.size() == 1:
		var user := rules.state.units[_selected_unit]
		if card.affected_cells(rules, user, actions[0].target).has(cell):
			return actions[0]
	return null


func _on_card_pressed(slot: int) -> void:
	if _busy or _selected_unit == -1:
		return
	var deck := rules.state.units[_selected_unit].deck()
	if slot < 0 or slot >= deck.size():
		return
	if slot == _selected_slot:
		# Pressing an aim-SELF card again plays it; otherwise it's a cancel.
		var actions := _legal_for_slot()
		if deck[slot].aim == BattleCard.Aim.SELF and actions.size() == 1:
			_play_action(actions[0])
		else:
			_clear_card()
		return
	if _legal_slots().has(slot):
		_selected_slot = slot
		_refresh_ui()


func _play_action(action: BattleAction) -> void:
	_selected_slot = -1
	_busy = true
	board.clear_marks()
	await _play(rules.apply(action))
	_next()


func _select_unit(index: int) -> void:
	if _selected_unit != -1:
		_views[rules.state.units[_selected_unit]].selected = false
	_selected_unit = index
	_selected_slot = -1
	if index != -1:
		_views[rules.state.units[index]].selected = true
	_refresh_ui()


func _clear_card() -> void:
	_selected_slot = -1
	_refresh_ui()


func _selected_card() -> BattleCard:
	if _selected_unit == -1 or _selected_slot == -1:
		return null
	return rules.state.units[_selected_unit].deck()[_selected_slot]


func _legal_for_slot() -> Array[BattleAction]:
	var out: Array[BattleAction] = []
	if _selected_unit == -1:
		return out
	for a in rules.legal_actions(_selected_unit):
		if a.slot == _selected_slot:
			out.append(a)
	return out


func _legal_slots() -> Array[int]:
	var out: Array[int] = []
	if _selected_unit == -1:
		return out
	for a in rules.legal_actions(_selected_unit):
		if not out.has(a.slot):
			out.append(a.slot)
	return out


# -------------------------------------------------------------------- UI

func _refresh_ui() -> void:
	var s := rules.state
	var mine := s.active_team == PLAYER_TEAM
	# Whose turn, and the predicted order of the next turns, so a run of
	# turns by the lighter creature is visible in advance.
	var active: BattleUnit = s.units[s.active_unit] if s.active_unit != -1 else null
	var who := active.label() if active else "?"
	var short := " [%s]" % _short_label(s.active_unit) if s.units.size() > 2 and active else ""
	hud.set_turn("Turn %d - %s%s" % [s.turns_taken + 1, "YOU" if mine else "ENEMY", short],
		"%s\nNext: %s\nBuild: you %d, enemy %d (lower build = shorter wait between turns)"
		% [who, _turn_order_text(8), _team_build(0), _team_build(1)])
	hud.set_turn_queue(_turn_queue_entries(8))
	hud.set_end_turn_enabled(mine and not _busy)
	var flame_unit := _flame_unit()
	if flame_unit != null:
		hud.set_grit(flame_unit.grit, CombatRules.MAX_GRIT, flame_unit.has_status(GritEdge.FOCUSED_ID),
			mine and not _busy and flame_unit == active and rules.can_focus(s.active_unit),
			flame_unit.grit_used_this_turn)
	_refresh_cards()
	_refresh_marks()
	_refresh_unit_info()
	_refresh_hint()


func _refresh_hint() -> void:
	var card := _selected_card()
	if rules.state.active_team != PLAYER_TEAM or _busy:
		hud.set_hint("")
	elif card == null:
		hud.set_hint("Pick a card (1-9), or End turn (Space)")
	elif card.aim == BattleCard.Aim.SELF:
		hud.set_hint("%s: press it again or click the area to play it%s" % [card.name, _odds_text()])
	else:
		hud.set_hint("%s: click a highlighted cell (right click to cancel)%s" % [card.name, _odds_text()])




## Hit / crit odds of the selected attack on the unit under the mouse,
## e.g. "  -  Hit 87%, Crit 16% (x1.5)". Empty if there's nothing to hit.
func _odds_text() -> String:
	var card := _selected_card()
	if card == null or card.kind != BattleCard.Kind.ATTACK or not rules.in_bounds(_hover_cell):
		return ""
	var user := rules.state.units[_selected_unit]
	var aim := _hover_cell
	var actions := _legal_for_slot()
	if card.aim == BattleCard.Aim.SELF and actions.size() == 1:
		aim = actions[0].target
	# Only creatures you can see: no odds for one hidden in the grass.
	var victims := card.victims(rules, user, aim).filter(
		func(v: BattleUnit) -> bool: return rules.can_see(PLAYER_TEAM, v))
	var victim: BattleUnit = rules.state.unit_at(_hover_cell)
	if victim == null or not victims.has(victim):
		if victims.is_empty():
			return ""
		victim = victims[0]
	# Odds of the actual results (crit counted out of all rolls), tilted by
	# grit edges exactly like the real roll (user Focused / victim Guarded).
	var edge := rules.edge_side(user, victim)
	var odds := CombatRules.outcome_odds(user, victim, edge)
	var note := " (Focused)" if edge > 0 else (" (target Guarded)" if edge < 0 else "")
	return "  -  Hit %d%%, Crit %d%% (x%.1f)%s" % [roundi(100 * (1.0 - odds.miss)), roundi(100 * odds.crit),
		CombatRules.crit_damage(user), note]



## The next `count` turns (active time), e.g. "YOU > enemy > YOU > YOU".
## With several units per side: "You A > Foe A > You B..." (letters in unit
## order), short enough to fit on one line.
func _turn_order_text(count: int) -> String:
	var names := PackedStringArray()
	for i in rules.turn_order(count):
		names.append(_short_label(i))
	return " > ".join(names)

## The creature whose grit the grit button shows: the active one on your
## turn, else your creature that acts next (so the flame doesn't jump to
## the enemy's grit during its turn).
func _flame_unit() -> BattleUnit:
	var s := rules.state
	if s.active_unit != -1 and s.units[s.active_unit].team == PLAYER_TEAM:
		return s.units[s.active_unit]
	for i in rules.turn_order(8):
		if s.units[i].team == PLAYER_TEAM:
			return s.units[i]
	for u in s.units:
		if u.team == PLAYER_TEAM and u.is_alive():
			return u
	return null


## The next `count` turns for the HUD's turn queue (current turn first):
## whose they are, a letter when a side has several creatures, a tooltip.
func _turn_queue_entries(count: int) -> Array:
	var out := []
	var several := rules.state.units.size() > 2
	for i in rules.turn_order(count):
		var u := rules.state.units[i]
		var label := _short_label(i)
		out.append({
			"mine": u.team == PLAYER_TEAM,
			"letter": label.right(1) if several else "",
			"tip": "%s (%s)" % [u.label(), "you" if u.team == PLAYER_TEAM else "enemy"],
		})
	return out


func _short_label(index: int) -> String:
	var u := rules.state.units[index]
	var mine := u.team == PLAYER_TEAM
	if rules.state.units.size() <= 2:
		return "YOU" if mine else "enemy"
	var letter := 0
	for j in index:
		if rules.state.units[j].team == u.team:
			letter += 1
	return "%s %s" % ["You" if mine else "Foe", "ABC"[mini(letter, 2)]]



func _team_build(team: int) -> int:
	var total := 0
	for u in rules.state.units:
		if u.team == team and u.is_alive():
			total += u.profile.build
	return total


func _refresh_cards() -> void:
	if _selected_unit == -1 or rules.state.active_team != PLAYER_TEAM:
		hud.set_cards([], "")
		return
	var u := rules.state.units[_selected_unit]
	var playable: Array[int] = []
	if not _busy:
		playable = _legal_slots()
	var cards := []
	var deck := u.deck()
	for slot in deck.size():
		var card := deck[slot]
		# Stored cooldowns include +1 (they tick at the start of the turn).
		var left: int = u.cooldowns.get(slot, 0) - 1
		cards.append({
			"slot": slot,
			"move": card.kind == BattleCard.Kind.MOVE,
			"name": card.name if card.name != "" else String(card.id),
			"kind": "%s%s" % ["Move" if card.kind == BattleCard.Kind.MOVE else "Attack",
				", area" if card.area.size() > 1 and card.kind == BattleCard.Kind.ATTACK else ""],
			"summary": card.summary(),
			"cooldown": left if not u.is_slot_ready(slot) else 0,
			"playable": playable.has(slot),
			"selected": slot == _selected_slot,
		})
	var attacks := u.played_this_turn.filter(func(c): return c.kind == BattleCard.Kind.ATTACK).size()
	var _budget_txt := "Cards %d/%d" % [u.played_this_turn.size(), CombatRules.MAX_CARDS_PER_TURN]
	if attacks >= CombatRules.MAX_ATTACKS_PER_TURN:
		_budget_txt += " (Attack Used)"
	hud.set_cards(cards, _budget_txt)


## Highlights: the selected card's targets, plus what hovering a target
## would do (the walk path, or the attack's area).
func _refresh_marks() -> void:
	var layers: Array[Dictionary] = []
	var card := _selected_card()
	if card != null and not _busy:
		var user := rules.state.units[_selected_unit]
		var actions := _legal_for_slot()
		var targets := {}
		for a in actions:
			targets[a.target] = BoardView.Mark.MOVE if card.kind == BattleCard.Kind.MOVE else BoardView.Mark.TARGET
		layers.append(targets)
		var aim_cell := Vector2i(-1, -1)
		if card.aim == BattleCard.Aim.SELF and actions.size() == 1:
			aim_cell = actions[0].target
		elif targets.has(_hover_cell):
			aim_cell = _hover_cell
		if aim_cell != Vector2i(-1, -1):
			var preview := {}
			if card.kind == BattleCard.Kind.MOVE:
				var move := card.move_effect()
				if move != null:
					var enter := func(c: Vector2i) -> bool: return rules.can_enter(user, c)
					for c in Grid.find_path(user.position, aim_cell, move.mode, user.facing, enter):
						preview[c] = BoardView.Mark.PATH
			else:
				for c in card.affected_cells(rules, user, aim_cell):
					preview[c] = BoardView.Mark.AREA
			layers.append(preview)
	board.set_marks(layers)


func _refresh_unit_info() -> void:
	var u := rules.state.unit_at(_hover_cell) if rules.in_bounds(_hover_cell) else null
	if u != null and not rules.can_see(PLAYER_TEAM, u):
		u = null  # hidden in the grass: nothing to show
	if u == null and _selected_unit != -1:
		u = rules.state.units[_selected_unit]
	if u == null:
		hud.set_unit_info("")
		return
	var lines := PackedStringArray()
	lines.append("[b]%s[/b]  (%s)" % [u.label(), "you" if u.team == PLAYER_TEAM else "enemy"])
	lines.append("HP %d/%d   Build %d   Grit %d/%d" % [u.hp, u.profile.hp, u.profile.build,
		u.grit, CombatRules.MAX_GRIT])
	lines.append("PHY %d  SPC %d  DEF %d  RES %d" % [u.effective_stat(&"phys_dmg"),
		u.effective_stat(&"spc_dmg"), u.effective_stat(&"def"), u.effective_stat(&"res")])
	var seen := PackedStringArray()
	for s in u.statuses_visible_to(PLAYER_TEAM):
		if u.team != PLAYER_TEAM and s.status.reveal == StatusEffect.Reveal.HIDDEN_DETAILS:
			seen.append("? (hidden)" if not s.status.is_reaction() else "a reaction is ready")
		else:
			seen.append(s.label())
	if not seen.is_empty():
		lines.append("[color=%s]%s[/color]" % [hud.highlight_color(), ", ".join(seen)])
	var card_names := PackedStringArray()
	for c in u.deck():
		card_names.append(c.name if c.name != "" else String(c.id))
	lines.append("Cards: %s" % (", ".join(card_names) if not card_names.is_empty() else "none"))
	hud.set_unit_info("\n".join(lines))


## Snaps every view to the real state and refreshes cell markers.
func _sync() -> void:
	for u in _views:
		_views[u].sync(PLAYER_TEAM)
	_shown_cells.clear()  # views are where the units are again
	_refresh_visibility()
	var labels := {}
	for cell in rules.state.status_cells():
		var seen := rules.state.cell_statuses_visible_to(cell, PLAYER_TEAM)
		if not seen.is_empty():
			var n: String = seen[0].status.name if seen[0].status.name != "" else String(seen[0].status.id)
			labels[cell] = n
	board.cell_labels = labels
	board.queue_redraw()
	_refresh_ui()


# ------------------------------------------------------------- animation

## Replays `events` in order. Returns when the last animation finished.
func _play(events: Array[BattleEvent]) -> void:
	for ev in events:
		var view: UnitView = _views.get(ev.unit)
		_log(ev)
		match ev.type:
			BattleEvent.Type.REVEALED:
				# Gave its hiding place away (attacked from the grass, or was
				# bumped into): show it before the rest of the action.
				_refresh_visibility()
				_float(view, "Revealed!", Color(1, 0.85, 0.4))
				await _wait(0.2)
			BattleEvent.Type.BUMPED:
				_float(view, "Bump!", Color(1, 0.85, 0.4))
				await view.shake().finished
			BattleEvent.Type.FELL:
				_float(view, "Fell!", Color(0.8, 0.6, 1.0))
				await view.shake().finished
			BattleEvent.Type.CARD_PLAYED:
				if ev.card:
					_float(view, ev.card.name if ev.card.name != "" else String(ev.card.id), Color(1, 0.9, 0.4))
				await _wait(0.15)
			BattleEvent.Type.STEPPED:
				var dist := absi(ev.to.x - ev.from.x) + absi(ev.to.y - ev.from.y)
				if not ev.forced and dist > 1:
					# A step to a non-adjacent cell is a JUMP landing: arc it,
					# higher and longer the farther it goes.
					await view.jump_to(ev.to, JUMP_TIME * dist, 12.0 + 8.0 * dist).finished
				else:
					await view.step_to(ev.to, PUSH_STEP_TIME if ev.forced else STEP_TIME).finished
			BattleEvent.Type.MOVED:
				# Moves without steps (teleport) haven't moved the view yet.
				if view.position != board.position + board.cell_center(ev.to):
					var dist := absi(ev.to.x - ev.from.x) + absi(ev.to.y - ev.from.y)
					await view.jump_to(ev.to, JUMP_TIME * dist, 12.0 + 8.0 * dist).finished
			BattleEvent.Type.TURNED:
				view.set_facing(ev.amount)
			BattleEvent.Type.COLLIDED:
				await view.shake().finished
			BattleEvent.Type.DAMAGED:
				if ev.critical:
					_float(view, "-%d CRIT!" % ev.amount, Color(1, 0.85, 0.2))
				else:
					_float(view, "-%d" % ev.amount, Color(1, 0.35, 0.3))
				await view.show_damage(ev.amount).finished
			BattleEvent.Type.MISSED:
				_float(view, "Miss", Color(0.75, 0.75, 0.75))
				await _wait(0.25)
			BattleEvent.Type.GRIT_USED:
				_float(view, "Grit!", Color(0.6, 0.9, 1.0))
				if ev.unit == _flame_unit():
					hud.grit_spent()  # the grit button's circle breaks
				await _wait(0.25)
			BattleEvent.Type.EDGE_USED:
				# The edge tilted a roll: show whose ("Focused!" / "Guarded!").
				_float(view, "%s!" % ev.status.name, Color(0.6, 0.9, 1.0))
				await _wait(0.25)
			BattleEvent.Type.GRIT_CHANGED:
				_float(view, "%+d grit" % ev.amount, Color(0.6, 0.9, 1.0))
				if ev.amount > 0 and ev.unit == _flame_unit():
					# One burst per point: the flame steps up one level each.
					for i in ev.amount:
						hud.grit_gained()
			BattleEvent.Type.TURN_STARTED:
				# Your creature's turn: grit can be used again, the circle mends
				# (the button only plays it if the circle was broken).
				if ev.unit == _flame_unit():
					hud.grit_ready()
			BattleEvent.Type.HP_LOST:
				_float(view, "-%d" % ev.amount, Color(0.8, 0.4, 1.0))
				await view.show_damage(ev.amount).finished
			BattleEvent.Type.HEALED:
				view.show_heal(ev.amount)
				_float(view, "+%d" % ev.amount, Color(0.4, 1, 0.5))
			BattleEvent.Type.STATUS_APPLIED:
				if view != null and _status_visible(ev.unit, ev.status):
					_float(view, "+%s" % _status_name(ev.status), Color(0.9, 0.8, 1.0))
			BattleEvent.Type.REACTED:
				if ev.card:
					_float(view, "! %s" % ev.card.name, Color(1, 0.85, 0.2))
				await _wait(0.2)
			BattleEvent.Type.DIED:
				await view.die().finished
		# Where the views are now, for who's visible (tall grass).
		if ev.type in [BattleEvent.Type.STEPPED, BattleEvent.Type.MOVED, BattleEvent.Type.PUSHED]:
			_shown_cells[ev.unit] = ev.to
			_refresh_visibility()
	_sync()

## Enemies hidden in tall grass aren't drawn (their HP bar and arrow go
## with them); your own creatures hidden from the enemy are drawn see-through
## so you know they're hidden. Uses where the views are (_shown_cells).
func _refresh_visibility() -> void:
	for u in _views:
		if not u.is_alive():
			continue  # its death fade handles it
		var view: UnitView = _views[u]
		if u.team != PLAYER_TEAM:
			view.visible = rules.state.can_see(PLAYER_TEAM, u, _shown_cells)
		else:
			var hidden := not rules.state.can_see(1 - PLAYER_TEAM, u, _shown_cells)
			view.modulate.a = 0.55 if hidden else 1.0

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Rising, fading text above a unit.
func _float(view: UnitView, text: String, color: Color) -> void:
	if view == null or not view.visible:
		return  # nothing to show over a creature you can't see
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_font_size_override("font_size", 16)
	label.position = view.position + view.head_offset() + Vector2(-40, -10)
	label.custom_minimum_size = Vector2(80, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fx_root.add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 24, 0.8)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.tween_callback(label.queue_free)


func _status_visible(unit: BattleUnit, status: StatusEffect) -> bool:
	return unit.team == PLAYER_TEAM or status.reveal == StatusEffect.Reveal.SHOWN


func _status_name(status: StatusEffect) -> String:
	return status.name if status.name != "" else String(status.id)


## Log line for events worth reading (moves, hits, statuses...).
func _log(ev: BattleEvent) -> void:
	# Nothing about an enemy you can't see (it moves and acts unseen in the
	# grass). A move counts where it ENDS: walking out of the grass shows.
	if ev.unit != null and ev.unit.team != PLAYER_TEAM:
		var at := _shown_cells.duplicate()
		if ev.type in [BattleEvent.Type.MOVED, BattleEvent.Type.PUSHED]:
			at[ev.unit] = ev.to
		if not rules.state.can_see(PLAYER_TEAM, ev.unit, at):
			return
	match ev.type:
		BattleEvent.Type.TURN_STARTED, BattleEvent.Type.TURN_ENDED, BattleEvent.Type.MOVE_STARTED, \
				BattleEvent.Type.STEPPED, BattleEvent.Type.ATTACKED:
			return
		BattleEvent.Type.STATUS_APPLIED, BattleEvent.Type.STATUS_EXPIRED:
			# Don't reveal hidden statuses (e.g. enemy traps) in the log.
			var placer: BattleUnit = ev.unit if ev.unit else ev.source
			if placer != null and placer.team != PLAYER_TEAM and ev.status.reveal != StatusEffect.Reveal.SHOWN:
				return
	var color := hud.team_color(ev.unit != null and ev.unit.team == PLAYER_TEAM)
	hud.add_log("[color=%s]%s[/color]" % [color, ev.describe()])

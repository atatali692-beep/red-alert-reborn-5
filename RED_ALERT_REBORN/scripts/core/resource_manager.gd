class_name ResourceManager
extends Node
## Manages per-faction credit ledgers, automated Ore Harvester mining/dumping
## loops, slow ore field regeneration, and rolling income-per-minute tracking.

signal credits_changed(faction_id: String, new_amount: int)
signal ore_delivered(faction_id: String, amount: int)

const MAX_CARGO: float = 500.0
const HARVEST_RATE: float = 140.0
const UNLOAD_RATE: float = 350.0
const REGROW_INTERVAL: float = 12.0
const REGROW_AMOUNT: int = 24
const REGROW_MAX_CAP: int = 680

var _credits: Dictionary = {}
var _total_earned: Dictionary = {}
var _income_window: Dictionary = {}
var _harvester_data: Dictionary = {}
var _ore_baseline: PackedInt32Array = PackedInt32Array()
var _regrow_timer: float = 0.0
var _sim_time: float = 0.0
var _passive_accum: Dictionary = {}
var _game_manager: Node = null


func set_dependencies(p_game_manager: Node) -> void:
	_game_manager = p_game_manager


func reset(world: WorldManager, starting_credits: int, player_f: String, enemy_f: String) -> void:
	_credits.clear()
	_total_earned.clear()
	_income_window.clear()
	_harvester_data.clear()
	_passive_accum.clear()
	_regrow_timer = 0.0
	_sim_time = 0.0
	_credits[player_f] = maxi(0, starting_credits)
	_credits[enemy_f] = maxi(0, starting_credits)
	_total_earned[player_f] = 0
	_total_earned[enemy_f] = 0
	_income_window[player_f] = []
	_income_window[enemy_f] = []
	if world != null:
		_ore_baseline = world.ore_amount.duplicate()
	else:
		_ore_baseline = PackedInt32Array()
	_sync_player_credits(player_f)


func get_credits(faction_id: String) -> int:
	return int(_credits.get(faction_id, 0))


func get_total_earned(faction_id: String) -> int:
	return int(_total_earned.get(faction_id, 0))


func get_income_per_minute(faction_id: String) -> int:
	var events: Array = _income_window.get(faction_id, [])
	var sum_val: int = 0
	var cutoff: float = _sim_time - 60.0
	for ev in events:
		if float(ev["t"]) >= cutoff:
			sum_val += int(ev["amt"])
	return sum_val


func add_credits(faction_id: String, amount: int) -> int:
	if amount <= 0:
		return get_credits(faction_id)
	var cur: int = int(_credits.get(faction_id, 0)) + amount
	_credits[faction_id] = cur
	_total_earned[faction_id] = int(_total_earned.get(faction_id, 0)) + amount
	if not _income_window.has(faction_id):
		_income_window[faction_id] = []
	(_income_window[faction_id] as Array).append({"t": _sim_time, "amt": amount})
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return cur


func spend_credits(faction_id: String, amount: int) -> bool:
	if amount <= 0:
		return true
	var cur: int = int(_credits.get(faction_id, 0))
	if cur < amount:
		return false
	cur -= amount
	_credits[faction_id] = cur
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return true


func drain_credits_partial(faction_id: String, amount: int) -> int:
	if amount <= 0:
		return 0
	var cur: int = int(_credits.get(faction_id, 0))
	var paid: int = mini(cur, amount)
	if paid <= 0:
		return 0
	cur -= paid
	_credits[faction_id] = cur
	_sync_player_credits(faction_id)
	credits_changed.emit(faction_id, cur)
	return paid


func get_harvester_cargo(uid: int) -> float:
	if not _harvester_data.has(uid):
		return 0.0
	return float((_harvester_data[uid] as Dictionary)["cargo"])


func get_harvester_ratio(uid: int) -> float:
	return clampf(get_harvester_cargo(uid) / MAX_CARGO, 0.0, 1.0)


func get_harvester_state(uid: int) -> String:
	if not _harvester_data.has(uid):
		return "idle"
	return str((_harvester_data[uid] as Dictionary)["state"])


func find_nearest_ore_cell(origin: Vector2, world: WorldManager) -> Vector2i:
	var best_cell := Vector2i(-1, -1)
	var best_d2: float = 1e12
	if world == null:
		return best_cell
	if not world.ore_cells.is_empty():
		for cell in world.ore_cells:
			if world.get_ore_amount(cell.x, cell.y) <= 0:
				continue
			var dx: float = float(cell.x) - origin.x
			var dy: float = float(cell.y) - origin.y
			var d2: float = dx * dx + dy * dy
			if d2 < best_d2:
				best_d2 = d2
				best_cell = cell
		return best_cell
	for y in range(world.height):
		for x in range(world.width):
			if world.get_terrain(x, y) != WorldManager.TerrainType.ORE:
				continue
			if world.get_ore_amount(x, y) <= 0:
				continue
			var dx: float = float(x) - origin.x
			var dy: float = float(y) - origin.y
			var d2: float = dx * dx + dy * dy
			if d2 < best_d2:
				best_d2 = d2
				best_cell = Vector2i(x, y)
	return best_cell


func step(
	dt: float,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager
) -> void:
	_sim_time += dt
	_prune_income_windows()
	_step_ore_regrowth(dt, world)
	if world == null or units == null or buildings == null:
		return

	_step_passive_income(dt, buildings)

	var all_units: Array[Dictionary] = units.get_all_units()
	for u in all_units:
		if not u["alive"]:
			continue
		if not bool(u.get("is_harvester", str(u["type_id"]).find("harvester") != -1)):
			continue
		_step_harvester(dt, u, world, units, buildings)


func _step_passive_income(dt: float, buildings: BuildingManager) -> void:
	if buildings == null:
		return
	var per_faction: Dictionary = {}
	for b in buildings.get_all_buildings():
		if not b["alive"]:
			continue
		var rate: int = int(b.get("passive_income", 0))
		if rate <= 0:
			continue
		var f_id: String = str(b["faction"])
		if f_id == "neutral" or f_id.is_empty():
			continue
		per_faction[f_id] = int(per_faction.get(f_id, 0)) + rate
	for fk in per_faction.keys():
		var f_id: String = str(fk)
		var acc: float = float(_passive_accum.get(f_id, 0.0)) + float(per_faction[fk]) * dt
		if acc >= 1.0:
			var whole: int = int(floor(acc))
			acc -= float(whole)
			add_credits(f_id, whole)
		_passive_accum[f_id] = acc


func _step_harvester(
	dt: float,
	u: Dictionary,
	world: WorldManager,
	units: UnitManager,
	buildings: BuildingManager
) -> void:
	var uid: int = int(u["id"])
	if not _harvester_data.has(uid):
		_harvester_data[uid] = {
			"state": "seeking_ore",
			"cargo": 0.0,
			"value_mult": 1.0,
			"ore_cell": Vector2i(-1, -1),
			"drop_building_id": -1,
			"manual_override": false,
		}
	var hd: Dictionary = _harvester_data[uid]
	var pos: Vector2 = u["pos"]
	var faction: String = str(u["faction"])
	var h_state: String = str(hd["state"])

	# Respect explicit player move command while moving; resume auto loop on arrival
	if str(u["state"]) == "move":
		hd["manual_override"] = true
		return
	if bool(hd["manual_override"]):
		hd["manual_override"] = false
		h_state = "returning" if float(hd["cargo"]) >= MAX_CARGO * 0.9 else "seeking_ore"
		hd["state"] = h_state

	if h_state == "seeking_ore":
		var ore_cell: Vector2i = hd["ore_cell"]
		if not world.in_bounds_v(ore_cell) or world.get_ore_amount(ore_cell.x, ore_cell.y) <= 0:
			ore_cell = find_nearest_ore_cell(pos, world)
			hd["ore_cell"] = ore_cell
		if ore_cell.x < 0:
			hd["state"] = "idle"
			return
		var ore_v := Vector2(float(ore_cell.x), float(ore_cell.y))
		if pos.distance_to(ore_v) <= 1.25:
			hd["state"] = "harvesting"
			u["path"] = PackedVector2Array()
			u["path_index"] = 0
		elif (u["path"] as PackedVector2Array).is_empty():
			units.issue_move_order(uid, ore_v, world, false, false)
			u["state"] = "guard"
	elif h_state == "harvesting":
		var mine_cell: Vector2i = hd["ore_cell"]
		var avail: int = world.get_ore_amount(mine_cell.x, mine_cell.y)
		if avail <= 0:
			if float(hd["cargo"]) >= MAX_CARGO * 0.5:
				hd["state"] = "returning"
			else:
				hd["ore_cell"] = Vector2i(-1, -1)
				hd["state"] = "seeking_ore"
			return
		var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
		var h_spd_mult: float = 1.0
		if gm != null and gm.has_method("get_faction_bonus_value"):
			h_spd_mult = float(gm.call("get_faction_bonus_value", faction, "harvest_speed_mult", 1.0))
		var want: float = minf(HARVEST_RATE * h_spd_mult * dt, MAX_CARGO - float(hd["cargo"]))
		var taken: int = mini(avail, maxi(1, int(ceil(want))))
		var cell_mult: float = world.get_ore_value_mult(mine_cell.x, mine_cell.y)
		world.set_ore_amount(mine_cell.x, mine_cell.y, avail - taken)
		hd["cargo"] = minf(MAX_CARGO, float(hd["cargo"]) + float(taken))
		hd["value_mult"] = maxf(float(hd.get("value_mult", 1.0)), cell_mult)
		u["walk_phase"] = float(u["walk_phase"]) + dt * 6.0
		if float(hd["cargo"]) >= MAX_CARGO - 0.1:
			hd["state"] = "returning"
	elif h_state == "returning":
		var drop: Dictionary = buildings.get_nearest_refinery(pos, faction)
		if drop.is_empty():
			hd["state"] = "idle"
			return
		var d_pos: Vector2 = drop["pos"]
		var fp: Vector2i = drop["footprint"]
		var dock_dist: float = float(maxi(fp.x, fp.y)) * 0.65 + 1.15
		if pos.distance_to(d_pos) <= dock_dist:
			hd["state"] = "unloading"
			hd["drop_building_id"] = int(drop["id"])
			u["path"] = PackedVector2Array()
			u["path_index"] = 0
		elif (u["path"] as PackedVector2Array).is_empty():
			var dock_cell: Vector2i = buildings.get_spawn_cell_near(int(drop["id"]), world)
			units.issue_move_order(uid, Vector2(float(dock_cell.x), float(dock_cell.y)), world)
			u["state"] = "guard"
	elif h_state == "unloading":
		var cargo: float = float(hd["cargo"])
		if cargo <= 0.1:
			hd["cargo"] = 0.0
			hd["value_mult"] = 1.0
			hd["state"] = "seeking_ore"
			return
		var dumped: int = mini(int(ceil(cargo)), maxi(1, int(ceil(UNLOAD_RATE * dt))))
		hd["cargo"] = maxf(0.0, cargo - float(dumped))
		var gm_u: Node = _game_manager if _game_manager != null else Services.game_manager(self)
		var yield_mult: float = 1.0
		if gm_u != null and gm_u.has_method("get_faction_bonus_value"):
			yield_mult = float(gm_u.call("get_faction_bonus_value", faction, "ore_yield_mult", 1.0))
		var gem_mult: float = float(hd.get("value_mult", 1.0))
		var credited: int = maxi(1, int(round(float(dumped) * yield_mult * gem_mult)))
		add_credits(faction, credited)
		ore_delivered.emit(faction, credited)
	elif h_state == "idle":
		if float(hd["cargo"]) >= MAX_CARGO * 0.8:
			hd["state"] = "returning"
		else:
			var next_ore: Vector2i = find_nearest_ore_cell(pos, world)
			if next_ore.x >= 0:
				hd["ore_cell"] = next_ore
				hd["state"] = "seeking_ore"


func _step_ore_regrowth(dt: float, world: WorldManager) -> void:
	if world == null or _ore_baseline.size() != world.ore_amount.size():
		return
	_regrow_timer += dt
	if _regrow_timer < REGROW_INTERVAL:
		return
	_regrow_timer = 0.0
	if not world.ore_cells.is_empty():
		for cell in world.ore_cells:
			var idx: int = cell.y * world.width + cell.x
			var base_amt: int = int(_ore_baseline[idx])
			if base_amt <= 0:
				continue
			var cur_amt: int = world.get_ore_amount(cell.x, cell.y)
			var cap: int = mini(REGROW_MAX_CAP, int(float(base_amt) * 0.75))
			if cur_amt > 0 and cur_amt < cap:
				world.set_ore_amount(cell.x, cell.y, mini(cap, cur_amt + REGROW_AMOUNT))
		return
	for y in range(world.height):
		for x in range(world.width):
			var idx: int = y * world.width + x
			var base_amt: int = int(_ore_baseline[idx])
			if base_amt <= 0:
				continue
			var cur_amt: int = world.get_ore_amount(x, y)
			var cap: int = mini(REGROW_MAX_CAP, int(float(base_amt) * 0.75))
			if cur_amt > 0 and cur_amt < cap:
				world.set_ore_amount(x, y, mini(cap, cur_amt + REGROW_AMOUNT))


func _prune_income_windows() -> void:
	var cutoff: float = _sim_time - 60.0
	for fk in _income_window.keys():
		var arr: Array = _income_window[fk]
		while not arr.is_empty() and float(arr[0]["t"]) < cutoff:
			arr.pop_front()


func _sync_player_credits(faction_id: String) -> void:
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	if gm == null:
		return
	if str(gm.get("player_faction")) == faction_id:
		gm.set("credits", int(_credits.get(faction_id, 0)))

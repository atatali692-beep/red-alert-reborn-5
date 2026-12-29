# gdlint: disable=max-public-methods
class_name UnitManager
extends Node
## Centralized data-oriented unit store handling spawning, direction-aligned
## tactical formations, waypoint queueing, scatter orders, guard anchors,
## stuck detection/repathing, elevation-aware movement, veterancy/promotions,
## burst fire state, recoil, and destruction.

signal unit_destroyed(unit_id: int, pos: Vector2, faction: String, category: String)
signal unit_promoted(unit_id: int, new_rank: int)
signal unit_crushed(crusher_id: int, victim_id: int, pos: Vector2, victim_faction: String)

const XP_VETERAN: int = 120
const XP_ELITE: int = 300
const MAX_QUEUED_ORDERS: int = 8
const STUCK_CHECK_INTERVAL: float = 1.2
const GUARD_LEASH_RADIUS: float = 8.5

var _next_id: int = 1
var _units: Array[Dictionary] = []
var _id_to_index: Dictionary = {}
var _neighbor_scratch: Array[int] = []
var _data_registry: Node = null
var _game_manager: Node = null


func set_dependencies(p_data_registry: Node, p_game_manager: Node) -> void:
	_data_registry = p_data_registry
	_game_manager = p_game_manager


func clear() -> void:
	_units.clear()
	_id_to_index.clear()
	_next_id = 1


func spawn_unit(type_id: String, cell: Vector2i, faction_override: String = "") -> int:
	var reg: Node = _data_registry if _data_registry != null else Services.data_registry(self)
	if reg == null:
		push_error("UnitManager missing DataRegistry dependency")
		return -1
	var def: Dictionary = reg.call("get_unit", type_id)
	if def.is_empty():
		push_error("UnitManager unknown unit type: %s" % type_id)
		return -1
	var uid: int = _next_id
	_next_id += 1
	var start_pos := Vector2(float(cell.x), float(cell.y))
	var faction_id: String = faction_override
	if faction_id.is_empty():
		faction_id = str(def.get("faction", "aegis_alliance"))
	var gm: Node = _game_manager if _game_manager != null else Services.game_manager(self)
	var player_f: String = str(gm.get("player_faction")) if gm != null else "aegis_alliance"
	var facing: float = -PI * 0.25 if faction_id == player_f else PI * 0.75
	var max_hp: float = float(def.get("max_hp", 100.0))
	var base_speed: float = float(def.get("speed", 2.0))
	var cat_str: String = str(def.get("category", "vehicle"))
	var sub_hp_mult: float = 1.0
	var sub_spd_mult: float = 1.0
	if gm != null and gm.has_method("get_faction_bonus_value"):
		if cat_str == "vehicle":
			sub_hp_mult = float(gm.call("get_faction_bonus_value", faction_id, "vehicle_hp_mult", 1.0))
			sub_spd_mult = float(gm.call("get_faction_bonus_value", faction_id, "vehicle_speed_mult", 1.0))
		else:
			sub_hp_mult = float(gm.call("get_faction_bonus_value", faction_id, "infantry_hp_mult", 1.0))
			sub_spd_mult = float(gm.call("get_faction_bonus_value", faction_id, "infantry_speed_mult", 1.0))
	max_hp *= sub_hp_mult
	base_speed *= sub_spd_mult
	var is_harvester: bool = bool(def.get("is_harvester", type_id.find("harvester") != -1))
	var unit := {
		"id": uid,
		"type_id": type_id,
		"name": str(def.get("name", type_id)),
		"faction": faction_id,
		"category": cat_str,
		"is_harvester": is_harvester,
		"visual_style": str(def.get("visual_style", "tank_aegis")),
		"role_tint": str(def.get("role_tint", "")),
		"is_engineer": bool(def.get("is_engineer", false)),
		"pos": start_pos,
		"prev_pos": start_pos,
		"vel": Vector2.ZERO,
		"facing": facing,
		"turret_angle": facing,
		"has_turret": bool(def.get("has_turret", false)),
		"radius": float(def.get("radius", 0.4)),
		"base_speed": base_speed,
		"speed": base_speed,
		"turn_rate": float(def.get("turn_rate", 5.0)),
		"hull_turn_rate": float(def.get("hull_turn_rate", def.get("turn_rate", 5.0))),
		"turret_turn_rate": float(def.get("turret_turn_rate", 6.0)),
		"sight_range": float(def.get("sight_range", 6.0)),
		"armor": str(def.get("armor", "light_armor")),
		"weapon_id": str(def.get("weapon_id", "")),
		"xp_value": int(def.get("xp_value", 50)),
		"crush_capable": bool(def.get("crush_capable", false)),
		"crushable": bool(def.get("crushable", false)),
		"can_prone": bool(def.get("can_prone", false)),
		"prone_speed_mult": float(def.get("prone_speed_mult", 0.5)),
		"prone_duration": float(def.get("prone_duration", 4.5)),
		"prone_timer": 0.0,
		"emp_timer": 0.0,
		"burn_timer": 0.0,
		"burn_dps": 0.0,
		"crushed": false,
		"hp": max_hp,
		"max_hp": max_hp,
		"cooldown": 0.0,
		"burst_remaining": 0,
		"burst_timer": 0.0,
		"recoil": 0.0,
		"walk_phase": 0.0,
		"hit_flash": 0.0,
		"xp": 0,
		"kills": 0,
		"veterancy": 0, # 0 = Rookie | 1 = Veteran | 2 = Elite
		"selected": false,
		"alive": true,
		"state": "idle", # idle | move | attack | attack_move | guard
		"stance": "guard", # guard | hold
		"guard_origin": start_pos,
		"path": PackedVector2Array(),
		"path_index": 0,
		"queued_orders": [],
		"target_kind": "", # unit | building
		"target_id": -1,
		"move_goal": start_pos,
		"stuck_timer": 0.0,
		"stuck_ref_pos": start_pos,
	}
	_id_to_index[uid] = _units.size()
	_units.append(unit)
	return uid


func get_all_units() -> Array[Dictionary]:
	return _units


func get_unit(uid: int) -> Dictionary:
	if not _id_to_index.has(uid):
		return {}
	return _units[int(_id_to_index[uid])]


func count_alive(faction_id: String = "") -> int:
	var c: int = 0
	for u in _units:
		if not u["alive"]:
			continue
		if faction_id.is_empty() or str(u["faction"]) == faction_id:
			c += 1
	return c


func get_selected_ids() -> Array[int]:
	var ids: Array[int] = []
	for u in _units:
		if u["alive"] and u["selected"]:
			ids.append(int(u["id"]))
	return ids


func get_selected_summary() -> Dictionary:
	var vehicles: int = 0
	var infantry: int = 0
	var veterans: int = 0
	var elites: int = 0
	for u in _units:
		if not u["alive"] or not u["selected"]:
			continue
		if str(u["category"]) == "vehicle":
			vehicles += 1
		else:
			infantry += 1
		var rank: int = int(u["veterancy"])
		if rank == 1:
			veterans += 1
		elif rank >= 2:
			elites += 1
	return {
		"total": vehicles + infantry,
		"vehicles": vehicles,
		"infantry": infantry,
		"veterans": veterans,
		"elites": elites,
	}


func clear_selection() -> void:
	for u in _units:
		u["selected"] = false


func set_unit_selected(uid: int, selected: bool) -> void:
	var u: Dictionary = get_unit(uid)
	if not u.is_empty() and u["alive"]:
		u["selected"] = selected


func get_damage_multiplier(uid: int) -> float:
	var u: Dictionary = get_unit(uid)
	if u.is_empty():
		return 1.0
	var rank: int = int(u["veterancy"])
	if rank >= 2:
		return 1.35
	if rank == 1:
		return 1.15
	return 1.0


func get_fire_rate_multiplier(uid: int) -> float:
	var u: Dictionary = get_unit(uid)
	if u.is_empty():
		return 1.0
	var rank: int = int(u["veterancy"])
	if rank >= 2:
		return 0.72
	if rank == 1:
		return 0.85
	return 1.0


func award_xp(uid: int, amount: int) -> int:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or amount <= 0:
		return 0
	u["xp"] = int(u["xp"]) + amount
	u["kills"] = int(u["kills"]) + 1
	var old_rank: int = int(u["veterancy"])
	var new_rank: int = old_rank
	if int(u["xp"]) >= XP_ELITE:
		new_rank = 2
	elif int(u["xp"]) >= XP_VETERAN:
		new_rank = 1
	if new_rank > old_rank:
		u["veterancy"] = new_rank
		var speed_mult: float = 1.18 if new_rank >= 2 else 1.09
		u["speed"] = float(u["base_speed"]) * speed_mult
		u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + float(u["max_hp"]) * 0.25)
		unit_promoted.emit(uid, new_rank)
	return new_rank


func issue_move_order(
	uid: int,
	world_dest: Vector2,
	world: WorldManager,
	is_attack_move: bool = false,
	queue_order: bool = false
) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	var clamped_dest := Vector2(
		clampf(world_dest.x, 0.5, float(world.width) - 1.5),
		clampf(world_dest.y, 0.5, float(world.height) - 1.5)
	)
	var dest_cell: Vector2i = world.find_nearest_walkable(
		Vector2i(int(round(clamped_dest.x)), int(round(clamped_dest.y)))
	)
	var safe_dest := Vector2(float(dest_cell.x), float(dest_cell.y))

	if queue_order and str(u["state"]) != "idle":
		var q: Array = u["queued_orders"]
		if q.size() < MAX_QUEUED_ORDERS:
			q.append({"kind": "attack_move" if is_attack_move else "move", "dest": safe_dest})
		return

	(u["queued_orders"] as Array).clear()
	_assign_path_order(u, safe_dest, world, is_attack_move)


func issue_group_move(
	unit_ids: Array[int],
	center_dest: Vector2,
	world: WorldManager,
	is_attack_move: bool = false,
	queue_order: bool = false
) -> void:
	if unit_ids.is_empty():
		return

	# Sort vehicles into front rank and infantry behind for classic RA2 combined-arms line
	var centroid := Vector2.ZERO
	var ordered: Array[Dictionary] = []
	for uid in unit_ids:
		var u: Dictionary = get_unit(uid)
		if u.is_empty() or not u["alive"]:
			continue
		centroid += Vector2(u["pos"])
		ordered.append(u)
	if ordered.is_empty():
		return
	centroid /= float(ordered.size())
	ordered.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ac: int = 0 if str(a["category"]) == "vehicle" else 1
			var bc: int = 0 if str(b["category"]) == "vehicle" else 1
			if ac != bc:
				return ac < bc
			return int(a["id"]) < int(b["id"])
	)

	var fwd: Vector2 = center_dest - centroid
	if fwd.length_squared() < 0.01:
		fwd = Vector2(1.0, -1.0)
	fwd = fwd.normalized()
	var right := Vector2(-fwd.y, fwd.x)

	var count: int = ordered.size()
	var cols: int = maxi(1, int(ceil(sqrt(float(count) * 1.6))))
	var rows: int = int(ceil(float(count) / float(cols)))
	var spacing_x: float = 1.35
	var spacing_y: float = 1.30

	for i in range(count):
		var col: int = i % cols
		var row: int = int(floor(float(i) / float(cols)))
		var lateral: float = (float(col) - float(cols - 1) * 0.5) * spacing_x
		var depth: float = (float(rows - 1) * 0.5 - float(row)) * spacing_y
		var dest: Vector2 = center_dest + right * lateral + fwd * depth
		issue_move_order(int(ordered[i]["id"]), dest, world, is_attack_move, queue_order)


func issue_scatter_order(unit_ids: Array[int], world: WorldManager) -> void:
	if unit_ids.is_empty():
		return
	var centroid := Vector2.ZERO
	var count: int = 0
	for uid in unit_ids:
		var u: Dictionary = get_unit(uid)
		if not u.is_empty() and u["alive"]:
			centroid += Vector2(u["pos"])
			count += 1
	if count == 0:
		return
	centroid /= float(count)

	for i in range(unit_ids.size()):
		var u: Dictionary = get_unit(unit_ids[i])
		if u.is_empty() or not u["alive"]:
			continue
		var dir: Vector2 = Vector2(u["pos"]) - centroid
		if dir.length_squared() < 0.04:
			dir = Vector2.from_angle(TAU * float(i) / maxf(1.0, float(count)))
		else:
			dir = dir.normalized()
		var dist: float = 2.1 if str(u["category"]) == "vehicle" else 1.7
		var dest: Vector2 = Vector2(u["pos"]) + dir * dist
		issue_move_order(int(u["id"]), dest, world, false, false)


func issue_attack_order(uid: int, target_kind: String, target_id: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	(u["queued_orders"] as Array).clear()
	u["state"] = "attack"
	u["target_kind"] = target_kind
	u["target_id"] = target_id


func issue_stop_order(uid: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	(u["queued_orders"] as Array).clear()
	u["state"] = "idle"
	u["stance"] = "hold"
	u["guard_origin"] = u["pos"]
	u["path"] = PackedVector2Array()
	u["path_index"] = 0
	u["target_kind"] = ""
	u["target_id"] = -1


func issue_guard_order(uid: int) -> void:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return
	(u["queued_orders"] as Array).clear()
	u["state"] = "guard"
	u["stance"] = "guard"
	u["guard_origin"] = u["pos"]
	u["path"] = PackedVector2Array()
	u["path_index"] = 0


func is_prone(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("prone_timer", 0.0)) > 0.0


func is_stunned(uid: int) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	return float(u.get("emp_timer", 0.0)) > 0.0


func get_damage_state(uid: int) -> String:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return "destroyed"
	var ratio: float = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
	if ratio <= 0.25:
		return "critical"
	if ratio <= 0.50:
		return "damaged"
	return "intact"


func get_infantry_anim_state(uid: int) -> String:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return "dead"
	if float(u.get("prone_timer", 0.0)) > 0.0:
		return "crawl"
	if float(u.get("recoil", 0.0)) > 0.35:
		return "fire"
	var v: Vector2 = u.get("vel", Vector2.ZERO)
	if v.length_squared() > 0.04:
		return "walk"
	return "idle"


func is_turret_offset_from_hull(uid: int, threshold_rad: float = 0.22) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or not bool(u.get("has_turret", false)):
		return false
	var diff: float = absf(wrapf(float(u["turret_angle"]) - float(u["facing"]), -PI, PI))
	return diff >= threshold_rad


func apply_status_effect(
	uid: int, effect_type: String, duration: float, dps: float = 0.0
) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"] or duration <= 0.0:
		return false
	if effect_type == "emp":
		u["emp_timer"] = maxf(float(u.get("emp_timer", 0.0)), duration)
		return true
	if effect_type == "burn":
		u["burn_timer"] = maxf(float(u.get("burn_timer", 0.0)), duration)
		u["burn_dps"] = maxf(float(u.get("burn_dps", 0.0)), dps)
		return true
	return false


func try_engineer_action(
	eng_id: int, target_building_id: int, buildings: BuildingManager
) -> bool:
	var eng: Dictionary = get_unit(eng_id)
	if eng.is_empty() or not eng["alive"] or not bool(eng.get("is_engineer", false)):
		return false
	if buildings == null:
		return false
	var tb: Dictionary = buildings.get_building(target_building_id)
	if tb.is_empty() or not tb["alive"]:
		return false
	var fp: Vector2i = tb.get("footprint", Vector2i(2, 2))
	var max_reach: float = float(maxi(fp.x, fp.y)) * 0.75 + 1.5
	if (eng["pos"] as Vector2).distance_to(tb["pos"]) > max_reach:
		return false
	var eng_faction: String = str(eng["faction"])
	var b_faction: String = str(tb["faction"])
	var consumed: bool = false
	if b_faction == eng_faction:
		if float(tb["hp"]) < float(tb["max_hp"]) - 0.5:
			tb["hp"] = float(tb["max_hp"])
			tb["repairing"] = false
			consumed = true
	else:
		consumed = buildings.capture_building(target_building_id, eng_faction)
	if consumed:
		eng["hp"] = 0.0
		eng["alive"] = false
		eng["selected"] = false
		(eng["queued_orders"] as Array).clear()
		unit_destroyed.emit(eng_id, eng["pos"], eng_faction, str(eng["category"]))
	return consumed


func apply_damage(
	uid: int, amount: float, trigger_prone: bool = true, prone_mult: float = 0.55
) -> bool:
	var u: Dictionary = get_unit(uid)
	if u.is_empty() or not u["alive"]:
		return false
	var rank: int = int(u["veterancy"])
	var armor_mult: float = 0.80 if rank >= 2 else (0.90 if rank == 1 else 1.0)
	var p_mult: float = prone_mult if float(u.get("prone_timer", 0.0)) > 0.0 else 1.0
	u["hp"] = float(u["hp"]) - amount * armor_mult * p_mult
	u["hit_flash"] = 0.14
	if float(u["hp"]) <= 0.0:
		u["hp"] = 0.0
		u["alive"] = false
		u["selected"] = false
		u["prone_timer"] = 0.0
		(u["queued_orders"] as Array).clear()
		unit_destroyed.emit(uid, u["pos"], str(u["faction"]), str(u["category"]))
		return true
	if trigger_prone and bool(u.get("can_prone", false)):
		u["prone_timer"] = float(u.get("prone_duration", 4.5))
	return false


func step_movement(dt: float, world: WorldManager, spatial_hash: SpatialHash2D) -> void:
	for u in _units:
		if not u["alive"]:
			continue
		u["prev_pos"] = u["pos"]
		u["cooldown"] = maxf(0.0, float(u["cooldown"]) - dt)
		u["burst_timer"] = maxf(0.0, float(u["burst_timer"]) - dt)
		u["recoil"] = maxf(0.0, float(u["recoil"]) - dt * 4.5)
		u["hit_flash"] = maxf(0.0, float(u["hit_flash"]) - dt)
		u["prone_timer"] = maxf(0.0, float(u.get("prone_timer", 0.0)) - dt)
		u["emp_timer"] = maxf(0.0, float(u.get("emp_timer", 0.0)) - dt)

		var burn_t: float = float(u.get("burn_timer", 0.0))
		if burn_t > 0.0:
			u["burn_timer"] = maxf(0.0, burn_t - dt)
			var burn_dmg: float = float(u.get("burn_dps", 0.0)) * dt
			if burn_dmg > 0.0:
				if apply_damage(int(u["id"]), burn_dmg, false):
					continue

		if float(u.get("emp_timer", 0.0)) > 0.0:
			u["vel"] = Vector2.ZERO
			continue

		# Veteran / Elite passive self-repair (classic RA2 perk)
		var rank: int = int(u["veterancy"])
		if rank > 0 and float(u["hp"]) < float(u["max_hp"]):
			var heal_rate: float = 5.5 if rank >= 2 else 2.4
			u["hp"] = minf(float(u["max_hp"]), float(u["hp"]) + heal_rate * dt)

		var pos: Vector2 = u["pos"]
		var eff_speed: float = float(u["speed"])
		if float(u.get("prone_timer", 0.0)) > 0.0:
			eff_speed *= float(u.get("prone_speed_mult", 0.5))
		var desired_vel := Vector2.ZERO
		var path: PackedVector2Array = u["path"]
		var path_idx: int = int(u["path_index"])

		if path.size() > 0 and path_idx < path.size():
			var wp: Vector2 = path[path_idx]
			var to_wp: Vector2 = wp - pos
			var dist: float = to_wp.length()
			if dist < 0.28:
				path_idx += 1
				u["path_index"] = path_idx
				u["stuck_timer"] = 0.0
				u["stuck_ref_pos"] = pos
				if path_idx >= path.size():
					u["path"] = PackedVector2Array()
					_on_path_complete(u, world)
			else:
				desired_vel = (to_wp / dist) * eff_speed
				# Stuck detection & single-shot repath if blocked by crowds or building changes
				u["stuck_timer"] = float(u["stuck_timer"]) + dt
				if float(u["stuck_timer"]) >= STUCK_CHECK_INTERVAL:
					var moved: float = pos.distance_to(u["stuck_ref_pos"])
					u["stuck_timer"] = 0.0
					u["stuck_ref_pos"] = pos
					if moved < 0.15:
						var repath: PackedVector2Array = world.find_path(pos, u["move_goal"])
						u["path"] = repath
						u["path_index"] = 1 if repath.size() > 1 else 0
		elif str(u["state"]) == "guard" and not bool(u.get("is_harvester", false)):
			var g_orig: Vector2 = u.get("guard_origin", pos)
			if pos.distance_to(g_orig) > GUARD_LEASH_RADIUS:
				u["target_kind"] = ""
				u["target_id"] = -1
				var back_p: PackedVector2Array = world.find_path(pos, g_orig)
				u["path"] = back_p
				u["path_index"] = 1 if back_p.size() > 1 else 0

		# Soft local separation & tank-crush check reusing a single spatial hash query
		var sep := Vector2.ZERO
		var radius_u: float = float(u["radius"])
		var uid: int = int(u["id"])
		var can_crush: bool = bool(u.get("crush_capable", false))
		var is_crushable_u: bool = bool(u.get("crushable", false))
		var u_faction: String = str(u["faction"])
		var moving_fast: bool = desired_vel.length_squared() > 0.25
		spatial_hash.query_radius(pos, radius_u * 2.5, _neighbor_scratch)
		for other_id in _neighbor_scratch:
			if other_id == uid:
				continue
			var other: Dictionary = get_unit(other_id)
			if other.is_empty() or not other["alive"]:
				continue
			var diff: Vector2 = pos - Vector2(other["pos"])
			var d: float = diff.length()
			var other_r: float = float(other["radius"])
			var is_enemy: bool = str(other["faction"]) != u_faction
			if can_crush and is_enemy and bool(other.get("crushable", false)):
				if moving_fast and d < radius_u + other_r * 0.72:
					other["crushed"] = true
					var vic_pos: Vector2 = other["pos"]
					var vic_fac: String = str(other["faction"])
					if apply_damage(other_id, 9999.0, false):
						award_xp(uid, int(other.get("xp_value", 30)))
						unit_crushed.emit(uid, other_id, vic_pos, vic_fac)
				continue
			if is_crushable_u and is_enemy and bool(other.get("crush_capable", false)):
				continue
			var min_d: float = radius_u + other_r + 0.08
			if d > 0.001 and d < min_d:
				sep += (diff / d) * ((min_d - d) / min_d) * 1.9

		var final_vel: Vector2 = desired_vel + sep
		if final_vel.length() > eff_speed and eff_speed > 0.0:
			final_vel = final_vel.normalized() * eff_speed

		if final_vel.length_squared() > 0.0004:
			var next_pos: Vector2 = pos + final_vel * dt
			var cur_cell := Vector2i(
				clampi(int(round(pos.x)), 0, world.width - 1),
				clampi(int(round(pos.y)), 0, world.height - 1)
			)
			var next_cell := Vector2i(
				clampi(int(round(next_pos.x)), 0, world.width - 1),
				clampi(int(round(next_pos.y)), 0, world.height - 1)
			)
			var walkable: bool = world.is_walkable_cell(next_cell.x, next_cell.y)
			var elev_ok: bool = world.can_step_elevation(cur_cell, next_cell)
			if walkable and elev_ok:
				u["pos"] = next_pos
			else:
				# Smooth X-only / Y-only wall-sliding along cliffs, shorelines, and buildings
				var slide_x := Vector2(next_pos.x, pos.y)
				var sx_cell := Vector2i(
					clampi(int(round(slide_x.x)), 0, world.width - 1),
					clampi(int(round(slide_x.y)), 0, world.height - 1)
				)
				var slide_y := Vector2(pos.x, next_pos.y)
				var sy_cell := Vector2i(
					clampi(int(round(slide_y.x)), 0, world.width - 1),
					clampi(int(round(slide_y.y)), 0, world.height - 1)
				)
				if world.is_walkable_cell(sx_cell.x, sx_cell.y) and world.can_step_elevation(cur_cell, sx_cell):
					u["pos"] = slide_x
				elif world.is_walkable_cell(sy_cell.x, sy_cell.y) and world.can_step_elevation(cur_cell, sy_cell):
					u["pos"] = slide_y
				else:
					u["pos"] = Vector2(
						clampf(pos.x, 0.5, float(world.width) - 1.5),
						clampf(pos.y, 0.5, float(world.height) - 1.5)
					)
			var target_angle: float = final_vel.angle()
			u["facing"] = _rotate_toward(float(u["facing"]), target_angle, float(u.get("hull_turn_rate", u["turn_rate"])) * dt)
			if not bool(u["has_turret"]) or str(u["target_kind"]).is_empty():
				u["turret_angle"] = _rotate_toward(
					float(u["turret_angle"]),
					float(u["facing"]),
					float(u["turn_rate"]) * dt
				)
			u["walk_phase"] = float(u["walk_phase"]) + dt * final_vel.length() * 5.2
		u["vel"] = final_vel


func _assign_path_order(
	u: Dictionary, dest: Vector2, world: WorldManager, is_attack_move: bool
) -> void:
	var path: PackedVector2Array = world.find_path(u["pos"], dest)
	u["path"] = path
	u["path_index"] = 1 if path.size() > 1 else 0
	u["move_goal"] = dest
	u["guard_origin"] = dest
	u["target_kind"] = ""
	u["target_id"] = -1
	u["stuck_timer"] = 0.0
	u["stuck_ref_pos"] = u["pos"]
	u["state"] = "attack_move" if is_attack_move else "move"


func _on_path_complete(u: Dictionary, world: WorldManager) -> void:
	var q: Array = u["queued_orders"]
	if not q.is_empty():
		var next_order: Dictionary = q.pop_front()
		var is_am: bool = str(next_order.get("kind", "move")) == "attack_move"
		_assign_path_order(u, next_order.get("dest", u["pos"]), world, is_am)
		return
	if str(u["state"]) == "move" or str(u["state"]) == "attack_move":
		u["state"] = "guard"
		u["guard_origin"] = u["pos"]


func _rotate_toward(current: float, target: float, max_step: float) -> float:
	var diff: float = wrapf(target - current, -PI, PI)
	if absf(diff) <= max_step:
		return target
	return current + signf(diff) * max_step

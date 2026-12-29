class_name EffectManager
extends Node
## Pooled visual effects manager for muzzle flashes, sparks, explosions, shockwaves,
## smoke puffs, move/attack feedback rings, and ground craters.

const MAX_EFFECTS: int = 224
const MAX_CRATERS: int = 48
const MAX_DEATH_DECALS: int = 48
const DAMAGE_VFX_INTERVAL: float = 0.22
const POOL_PRIORITY_CAP: int = 168

var _effects: Array[Dictionary] = []
var _craters: Array[Dictionary] = []
var _death_decals: Array[Dictionary] = []
var _next_crater_idx: int = 0
var _next_decal_idx: int = 0
var _damage_vfx_timer: float = 0.0
var _damage_vfx_phase: int = 0


func _ready() -> void:
	_effects.clear()
	for i in range(MAX_EFFECTS):
		_effects.append({
			"active": false,
			"kind": "explosion",
			"pos": Vector2.ZERO,
			"age": 0.0,
			"lifetime": 0.5,
			"scale": 1.0,
			"color": Color.ORANGE,
		})
	_craters.clear()
	_death_decals.clear()


func clear() -> void:
	for e in _effects:
		e["active"] = false
	_craters.clear()
	_death_decals.clear()
	_next_crater_idx = 0
	_next_decal_idx = 0
	_damage_vfx_timer = 0.0
	_damage_vfx_phase = 0


func get_effects() -> Array[Dictionary]:
	return _effects


func get_craters() -> Array[Dictionary]:
	return _craters


func get_death_decals() -> Array[Dictionary]:
	return _death_decals


func get_active_effect_count() -> int:
	var count: int = 0
	for e in _effects:
		if bool(e["active"]):
			count += 1
	return count


func spawn_muzzle_flash(pos: Vector2, color: Color) -> void:
	_spawn("muzzle", pos, 0.11, 0.65, color)


func spawn_spark(pos: Vector2, color: Color) -> void:
	_spawn("spark", pos, 0.18, 0.45, color)


func spawn_explosion(pos: Vector2, scale: float, tint: Color = Color(1.0, 0.52, 0.12)) -> void:
	_spawn("explosion", pos, 0.52, scale, tint)
	_spawn("shockwave", pos, 0.42, scale * 1.35, Color(1.0, 0.85, 0.5))
	_spawn("smoke", pos + Vector2(0.0, -0.15), 1.15, scale * 1.1, Color(0.18, 0.18, 0.2))


func spawn_crater(pos: Vector2, scale: float) -> void:
	var crater := {"pos": pos, "scale": scale}
	if _craters.size() < MAX_CRATERS:
		_craters.append(crater)
	else:
		_craters[_next_crater_idx] = crater
		_next_crater_idx = (_next_crater_idx + 1) % MAX_CRATERS


func spawn_death_decal(pos: Vector2, dir_idx: int, is_aegis: bool, crushed: bool) -> void:
	var decal := {
		"pos": pos,
		"dir_idx": dir_idx % 8,
		"is_aegis": is_aegis,
		"crushed": crushed,
		"age": 0.0,
		"lifetime": 18.0,
	}
	if _death_decals.size() < MAX_DEATH_DECALS:
		_death_decals.append(decal)
	else:
		_death_decals[_next_decal_idx] = decal
		_next_decal_idx = (_next_decal_idx + 1) % MAX_DEATH_DECALS


func spawn_crush_puff(pos: Vector2) -> void:
	_spawn("crush_puff", pos, 0.48, 0.68, Color(0.68, 0.18, 0.16, 0.9))


func spawn_damage_fire(pos: Vector2, scale: float) -> void:
	_spawn("fire", pos, 0.62, scale, Color(1.0, 0.56, 0.14))


func spawn_damage_smoke(pos: Vector2, scale: float) -> void:
	_spawn("smoke", pos, 1.35, scale, Color(0.22, 0.22, 0.24))


func spawn_command_ring(pos: Vector2, is_attack: bool) -> void:
	var col: Color = Color(0.95, 0.28, 0.24) if is_attack else Color(0.32, 0.82, 0.98)
	_spawn("order_ring", pos, 0.55, 1.0, col)


func step(dt: float) -> void:
	for e in _effects:
		if not bool(e["active"]):
			continue
		e["age"] = float(e["age"]) + dt
		if float(e["age"]) >= float(e["lifetime"]):
			e["active"] = false
	var i: int = _death_decals.size() - 1
	while i >= 0:
		var d: Dictionary = _death_decals[i]
		d["age"] = float(d["age"]) + dt
		if float(d["age"]) >= float(d["lifetime"]):
			_death_decals.remove_at(i)
			_next_decal_idx = mini(_next_decal_idx, maxi(0, _death_decals.size() - 1))
		i -= 1


func step_damage_vfx(dt: float, units: UnitManager, buildings: BuildingManager) -> void:
	_damage_vfx_timer += dt
	if _damage_vfx_timer < DAMAGE_VFX_INTERVAL:
		return
	_damage_vfx_timer = 0.0
	_damage_vfx_phase += 1
	# Preserve >=25% of the pool for active combat explosions and muzzle flashes
	if get_active_effect_count() >= POOL_PRIORITY_CAP:
		return
	var phase_f: float = float(_damage_vfx_phase % 5) - 2.0
	var drift := Vector2(phase_f * 0.14, -0.18)
	if buildings != null:
		for b in buildings.get_all_buildings():
			if not b["alive"]:
				continue
			var ratio_b: float = float(b["hp"]) / maxf(1.0, float(b["max_hp"]))
			if ratio_b >= 0.55:
				continue
			var bp: Vector2 = Vector2(b["pos"]) + drift
			spawn_damage_smoke(bp + Vector2(0.0, -0.15), 0.72)
			if ratio_b < 0.35:
				spawn_damage_fire(bp + Vector2(-drift.x * 0.5, 0.05), 0.58)
	if units != null:
		for u in units.get_all_units():
			if not u["alive"] or str(u["category"]) != "vehicle":
				continue
			var ratio_u: float = float(u["hp"]) / maxf(1.0, float(u["max_hp"]))
			if ratio_u < 0.45 and ((int(u["id"]) + _damage_vfx_phase) % 2 == 0):
				spawn_damage_smoke(Vector2(u["pos"]) + drift * 0.5, 0.42)


func _spawn(kind: String, pos: Vector2, lifetime: float, scale: float, color: Color) -> void:
	for e in _effects:
		if bool(e["active"]):
			continue
		e["active"] = true
		e["kind"] = kind
		e["pos"] = pos
		e["age"] = 0.0
		e["lifetime"] = lifetime
		e["scale"] = scale
		e["color"] = color
		return

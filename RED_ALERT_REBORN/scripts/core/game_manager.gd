extends Node
## High-level game state controller, speed multiplier, pause state, skirmish config
## (factions, subfactions/nations, independent team colors, starting credits, fog),
## and configurable simulation tick rate (20 / 30 / 60 Hz).

signal state_changed(new_state: GameState)
signal sim_hz_changed(new_hz: int)
signal speed_changed(new_speed: float)

enum GameState {
	ACTIVE,
	PAUSED,
	VICTORY,
	DEFEAT,
}

const ALLOWED_SIM_HZ: Array[int] = [20, 30, 60]
const ALLOWED_SPEEDS: Array[float] = [1.0, 1.5, 2.0]
const ALLOWED_DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]

var state: GameState = GameState.ACTIVE
var sim_hz: int = 30
var game_speed: float = 1.0
var credits: int = 2500
var starting_credits: int = 2500
var fog_enabled: bool = true
var selected_map_id: String = "frontier_crossing"

var player_faction: String = "aegis_alliance"
var enemy_faction: String = "iron_pact"
var player_subfaction: String = "valeria"
var enemy_subfaction: String = "krasnograd"
var player_color_id: String = "blue"
var enemy_color_id: String = "red"
var ai_difficulty: String = "normal"


func set_state(new_state: GameState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func toggle_pause() -> void:
	if state == GameState.VICTORY or state == GameState.DEFEAT:
		return
	if state == GameState.PAUSED:
		set_state(GameState.ACTIVE)
	else:
		set_state(GameState.PAUSED)


func set_sim_hz(new_hz: int) -> void:
	if not ALLOWED_SIM_HZ.has(new_hz):
		return
	if sim_hz == new_hz:
		return
	sim_hz = new_hz
	sim_hz_changed.emit(sim_hz)


func cycle_sim_hz() -> void:
	var idx: int = ALLOWED_SIM_HZ.find(sim_hz)
	var next_idx: int = (idx + 1) % ALLOWED_SIM_HZ.size()
	set_sim_hz(ALLOWED_SIM_HZ[next_idx])


func cycle_speed() -> void:
	var idx: int = ALLOWED_SPEEDS.find(game_speed)
	var next_idx: int = (idx + 1) % ALLOWED_SPEEDS.size()
	game_speed = ALLOWED_SPEEDS[next_idx]
	speed_changed.emit(game_speed)


func set_ai_difficulty(diff: String) -> void:
	var key: String = diff.to_lower()
	if ALLOWED_DIFFICULTIES.has(key):
		ai_difficulty = key


func is_running() -> bool:
	return state == GameState.ACTIVE


func get_subfaction_id_for_faction(faction_id: String) -> String:
	if faction_id == player_faction:
		return player_subfaction
	return enemy_subfaction


func get_team_color_for_faction(faction_id: String) -> Color:
	var reg: Node = get_node_or_null("/root/DataRegistry")
	var cid: String = player_color_id if faction_id == player_faction else enemy_color_id
	if reg != null and reg.has_method("get_team_color_hex"):
		var hex: String = str(reg.call("get_team_color_hex", cid))
		if not hex.is_empty():
			return Color(hex)
	return Color("#2563EB") if faction_id == "aegis_alliance" else Color("#DC2626")


func get_faction_bonus_value(faction_id: String, bonus_key: String, default_val: float = 1.0) -> float:
	var reg: Node = get_node_or_null("/root/DataRegistry")
	if reg == null or not reg.has_method("get_subfaction"):
		return default_val
	var sub_id: String = get_subfaction_id_for_faction(faction_id)
	var sdef: Dictionary = reg.call("get_subfaction", faction_id, sub_id)
	if sdef.is_empty():
		return default_val
	var bonuses: Dictionary = sdef.get("bonuses", {})
	return float(bonuses.get(bonus_key, default_val))


func get_faction_display_name(faction_id: String) -> String:
	var reg: Node = get_node_or_null("/root/DataRegistry")
	if reg != null and reg.has_method("get_subfaction"):
		var sub_id: String = get_subfaction_id_for_faction(faction_id)
		var sdef: Dictionary = reg.call("get_subfaction", faction_id, sub_id)
		if not sdef.is_empty():
			return str(sdef.get("name", faction_id))
	return "Aegis Alliance" if faction_id == "aegis_alliance" else "Iron Pact"

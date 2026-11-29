class_name PlayLog
extends RefCounted
## The local play log for playtests (design/research/playtest-plan.md section 3.2). One line per finished attempt,
## kept on the device (the last MAX lines) and only copied to the clipboard when the tester presses the button.
## Nothing is sent anywhere, and no name or device identifier is stored. If storage fails it stays silent.

const MAX: int = 500
const FIELDS: Array = ["stage", "result", "turns", "hits_left", "barrels_left", "stars", "cards_played",
	"cards_skipped", "previews", "last_shot", "boss_strikes", "seconds", "card_levels_average", "replay"]

static var path: String = "user://playlog.cfg"

# The attempt being played.
var stage: String = ""  # stage number (1-based), or "daily"
var replay: bool = false  # the stage had stars before this attempt
var levels_average: float = 1.0
var cards_played: int = 0
var cards_skipped: int = 0  # turns fired without playing a card
var previews: int = 0
var boss_strikes: int = 0
var _started_msec: int = 0


## True when Settings should show the switch: the web address has ?playtest (or --playtest on the desktop).
static func offered() -> bool:
	if OS.get_cmdline_user_args().has("--playtest"):
		return true
	if OS.has_feature("web"):
		var query: Variant = JavaScriptBridge.eval("window.location.search", true)
		return str(query).trim_prefix("?").split("&").has("playtest")
	return false


static func _load() -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)  # a missing or unreadable file is an empty log
	return cfg


static func is_on() -> bool:
	return bool(_load().get_value("log", "on", false))


static func set_on(on: bool) -> void:
	var cfg := _load()
	cfg.set_value("log", "on", on)
	cfg.save(path)


static func lines() -> PackedStringArray:
	return _load().get_value("log", "lines", PackedStringArray())


static func append(line: String) -> void:
	var cfg := _load()
	var all: PackedStringArray = cfg.get_value("log", "lines", PackedStringArray())
	all.append(line)
	if all.size() > MAX:
		all = all.slice(all.size() - MAX)
	cfg.set_value("log", "lines", all)
	cfg.save(path)


## What the Copy button puts on the clipboard: a header and the lines.
static func export_text() -> String:
	return ",".join(PackedStringArray(FIELDS)) + "\n" + "\n".join(lines())


## Starts following an attempt, or returns null while the log is switched off.
static func start(stage_name: String, battle: Battle, is_replay: bool) -> PlayLog:
	if not is_on():
		return null
	var a := PlayLog.new()
	a.stage = stage_name
	a.replay = is_replay
	var cards: Array = battle.hand + battle.draw_pile + battle.discard
	var total := 0
	for id in cards:
		total += battle.level_of(id)
	a.levels_average = float(total) / maxi(cards.size(), 1)
	a._started_msec = Time.get_ticks_msec()
	return a


## Writes the attempt's line. `result` is "win", "loss" or "quit".
func finish(result: String, battle: Battle) -> void:
	var values: Array = [stage, result, battle.turns, battle.shots_left(), battle.board.count(),
		battle.star_rating(), cards_played, cards_skipped, previews, int(battle.last_shot_used), boss_strikes,
		(Time.get_ticks_msec() - _started_msec) / 1000, "%.2f" % levels_average, int(replay)]
	var parts := PackedStringArray()
	for v in values:
		parts.append(str(v))
	append(",".join(parts))

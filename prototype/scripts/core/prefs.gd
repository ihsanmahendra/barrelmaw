class_name Prefs
extends RefCounted
## Device settings that are not progress: kept apart from the save, so "Reset progress" leaves them alone.

static var path: String = "user://prefs.cfg"
static var _cfg: ConfigFile


static func _file() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(path)  # missing: every setting at its default
	return _cfg


static func get_value(key: String, fallback: Variant) -> Variant:
	return _file().get_value("prefs", key, fallback)


static func set_value(key: String, value: Variant) -> void:
	_file().set_value("prefs", key, value)
	_file().save(path)


## Forgets what is held in memory, so the next read comes from the file (tests, or a changed path).
## (Not called reload(): that name belongs to Script.)
static func forget() -> void:
	_cfg = null


## The "Color symbols" setting (design/accessibility/color-symbols.md), off by default.
static func color_symbols() -> bool:
	return bool(get_value("color_symbols", false))

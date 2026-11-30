class_name Lang
extends RefCounted
## Bahasa Indonesia (design/localization/indonesian.md). The English text in the code is the key; the
## translations live in data/lang_id.json and are registered with Godot's translation server, so a Label or
## Button with a fixed string translates by itself. Text built with % or drawn with draw_string goes through
## t() first. Anything missing from the file stays English.

const FILE: String = "res://data/lang_id.json"
const LANGUAGES: Array = ["en", "id"]

static var _ready_done: bool = false


## Registers the translations and picks the language. Safe to call again.
static func setup() -> void:
	if not _ready_done:
		_ready_done = true
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if data is Dictionary:
			var id := Translation.new()
			id.locale = "id"
			for key in data["strings"]:
				id.add_message(key, str(data["strings"][key]))
			TranslationServer.add_translation(id)
	TranslationServer.set_locale(current())


## The chosen language, or the device's: Indonesian devices get Indonesian, everyone else English.
static func current() -> String:
	var chosen := str(Prefs.get_value("language", ""))
	if chosen in LANGUAGES:
		return chosen
	return "id" if OS.get_locale_language() == "id" else "en"


static func set_language(code: String) -> void:
	Prefs.set_value("language", code)
	setup()


static func t(text: String) -> String:
	return String(TranslationServer.translate(text))


## The English plural ending for n of something; Indonesian has none.
static func s(n: int) -> String:
	return "s" if n != 1 and not TranslationServer.get_locale().begins_with("id") else ""


## A whole number, with a dot between the thousands in Indonesian (2.000).
static func num(n: int) -> String:
	var digits := str(absi(n))
	if TranslationServer.get_locale().begins_with("id"):
		for i in range(digits.length() - 3, 0, -3):
			digits = digits.insert(i, ".")
	return ("-" if n < 0 else "") + digits

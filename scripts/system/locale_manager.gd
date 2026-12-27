class_name LocaleManager
extends RefCounted

const TRANSLATIONS_CSV_PATH := "res://translations/game_translations.csv"
const DEFAULT_LOCALE := "en"

# To add a new language later:
# 1. Add its column (e.g. "de", "es") to res://translations/game_translations.csv
# 2. Append { "code": "de", "label": "Deutsch" } below
# 3. Reimport the CSV in Godot and add the generated .translation file in
#    Project -> Project Settings -> Localization -> Translations
const SUPPORTED_LOCALES := [
	{ "code": "en", "label": "English" },
	{ "code": "ru", "label": "Русский" }
]

static var _csv_fallback_loaded: bool = false

static func get_supported_locales() -> Array:
	return SUPPORTED_LOCALES

static func normalize_locale(raw: String) -> String:
	var clean: String = raw.strip_edges().to_lower().replace("-", "_")
	if clean == "":
		return DEFAULT_LOCALE
	for entry in SUPPORTED_LOCALES:
		var code: String = str(entry.get("code", "")).to_lower()
		if clean == code:
			return code
	var short_code: String = clean.split("_")[0]
	for entry in SUPPORTED_LOCALES:
		var code: String = str(entry.get("code", "")).to_lower()
		if short_code == code:
			return code
	return DEFAULT_LOCALE

static func detect_initial_locale() -> String:
	return normalize_locale(OS.get_locale())

static func ensure_translations_loaded() -> void:
	if _csv_fallback_loaded:
		return
	var loaded: PackedStringArray = TranslationServer.get_loaded_locales()
	var missing_any: bool = false
	for entry in SUPPORTED_LOCALES:
		var code: String = str(entry.get("code", ""))
		if code != "" and not _locale_in_list(code, loaded):
			missing_any = true
			break
	if not missing_any:
		_csv_fallback_loaded = true
		return
	_load_csv_fallback(loaded)
	_csv_fallback_loaded = true

static func apply_locale(raw_code: String) -> String:
	ensure_translations_loaded()
	var norm: String = normalize_locale(raw_code)
	TranslationServer.set_locale(norm)
	return norm

static func _locale_in_list(code: String, list: PackedStringArray) -> bool:
	var target: String = code.to_lower()
	for item in list:
		var norm: String = str(item).to_lower().replace("-", "_")
		if norm == target or norm.begins_with(target + "_"):
			return true
	return false

static func _load_csv_fallback(already_loaded: PackedStringArray) -> void:
	if not FileAccess.file_exists(TRANSLATIONS_CSV_PATH):
		return
	var f := FileAccess.open(TRANSLATIONS_CSV_PATH, FileAccess.READ)
	if f == null:
		return
	var header: PackedStringArray = f.get_csv_line(",")
	if header.size() < 2:
		f.close()
		return
	var col_translations: Dictionary = {} # col_index -> Translation
	for col in range(1, header.size()):
		var loc: String = header[col].strip_edges()
		if loc == "" or _locale_in_list(loc, already_loaded):
			continue
		var tr_res := Translation.new()
		tr_res.locale = loc
		col_translations[col] = tr_res
	if col_translations.is_empty():
		f.close()
		return
	while not f.eof_reached():
		var row: PackedStringArray = f.get_csv_line(",")
		if row.size() < 2:
			continue
		var msg_key: String = row[0]
		if msg_key == "":
			continue
		msg_key = msg_key.replace("\\n", "\n")
		for col in col_translations.keys():
			if col < row.size():
				var val: String = row[col].replace("\\n", "\n")
				if val != "":
					var tr_res: Translation = col_translations[col]
					tr_res.add_message(msg_key, val)
	f.close()
	for tr_res in col_translations.values():
		TranslationServer.add_translation(tr_res)

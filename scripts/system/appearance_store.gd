class_name AppearanceStore
extends RefCounted

const BACKGROUNDS_DIR := "res://assets/textures/backgrounds"
const BG_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg", "bmp"]
const APPEARANCE_CONFIG_PATH := "user://uno_appearance.cfg"
const WEB_STORAGE_KEY := "uno_appearance_settings"

const DEFAULT_BG_PATH := ""
const DEFAULT_BG_COLOR := Color(0.18, 0.21, 0.26, 1.0)
const DEFAULT_BRIGHTNESS := 0.85
const DEFAULT_BLUR := 0.0
const DEFAULT_SFX_VOLUME := 0.8
const DEFAULT_CARD_TILT := true
const DEFAULT_SUPERCARD_PALETTE := "nebula"
const DEFAULT_LOCALE := LocaleManager.DEFAULT_LOCALE

static func load_settings() -> Dictionary:
	var result: Dictionary = {
		"bg_path": DEFAULT_BG_PATH,
		"bg_color": DEFAULT_BG_COLOR,
		"bg_brightness": DEFAULT_BRIGHTNESS,
		"bg_blur": DEFAULT_BLUR,
		"sfx_volume": DEFAULT_SFX_VOLUME,
		"card_tilt_enabled": DEFAULT_CARD_TILT,
		"supercard_palette": DEFAULT_SUPERCARD_PALETTE,
		"locale": DEFAULT_LOCALE
	}
	var loaded_from_web: bool = false
	if OS.has_feature("web"):
		var raw_var: Variant = JavaScriptBridge.eval(
			"(function(){ try { return window.localStorage.getItem(%s) || ''; } catch (e) { return ''; } })()" % JSON.stringify(WEB_STORAGE_KEY),
			true
		)
		if typeof(raw_var) == TYPE_STRING and str(raw_var).strip_edges() != "":
			var parsed: Variant = JSON.parse_string(str(raw_var))
			if typeof(parsed) == TYPE_DICTIONARY:
				var d: Dictionary = parsed
				result["bg_path"] = str(d.get("bg_path", DEFAULT_BG_PATH))
				result["bg_color"] = Color.html(str(d.get("bg_color", DEFAULT_BG_COLOR.to_html(false))))
				result["bg_brightness"] = clampf(float(d.get("bg_brightness", DEFAULT_BRIGHTNESS)), 0.10, 1.0)
				result["bg_blur"] = clampf(float(d.get("bg_blur", DEFAULT_BLUR)), 0.0, 24.0)
				result["sfx_volume"] = clampf(float(d.get("sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
				result["card_tilt_enabled"] = bool(d.get("card_tilt_enabled", DEFAULT_CARD_TILT))
				result["supercard_palette"] = str(d.get("supercard_palette", DEFAULT_SUPERCARD_PALETTE))
				result["locale"] = LocaleManager.normalize_locale(str(d.get("locale", LocaleManager.detect_initial_locale())))
				loaded_from_web = true

	if not loaded_from_web:
		var cfg := ConfigFile.new()
		if cfg.load(APPEARANCE_CONFIG_PATH) == OK:
			result["bg_path"] = str(cfg.get_value("appearance", "bg_path", DEFAULT_BG_PATH))
			result["bg_color"] = Color.html(str(cfg.get_value("appearance", "bg_color", DEFAULT_BG_COLOR.to_html(false))))
			result["bg_brightness"] = clampf(float(cfg.get_value("appearance", "bg_brightness", DEFAULT_BRIGHTNESS)), 0.10, 1.0)
			result["bg_blur"] = clampf(float(cfg.get_value("appearance", "bg_blur", DEFAULT_BLUR)), 0.0, 24.0)
			result["card_tilt_enabled"] = bool(cfg.get_value("appearance", "card_tilt_enabled", DEFAULT_CARD_TILT))
			result["supercard_palette"] = str(cfg.get_value("appearance", "supercard_palette", DEFAULT_SUPERCARD_PALETTE))
			result["sfx_volume"] = clampf(float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
			result["locale"] = LocaleManager.normalize_locale(str(cfg.get_value("general", "locale", LocaleManager.detect_initial_locale())))

	if str(result["bg_path"]) != "" and not ResourceLoader.exists(str(result["bg_path"])):
		result["bg_path"] = DEFAULT_BG_PATH
	return result

static func save_settings(
	bg_path: String,
	bg_color: Color,
	bg_brightness: float,
	bg_blur: float,
	sfx_volume: float,
	card_tilt_enabled: bool,
	supercard_palette: String = DEFAULT_SUPERCARD_PALETTE,
	locale_code: String = DEFAULT_LOCALE
) -> void:
	var norm_locale: String = LocaleManager.normalize_locale(locale_code)
	var data: Dictionary = {
		"bg_path": bg_path,
		"bg_color": bg_color.to_html(false),
		"bg_brightness": bg_brightness,
		"bg_blur": bg_blur,
		"sfx_volume": sfx_volume,
		"card_tilt_enabled": card_tilt_enabled,
		"supercard_palette": supercard_palette,
		"locale": norm_locale
	}
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"try { window.localStorage.setItem(%s, %s); } catch (e) {}" % [
				JSON.stringify(WEB_STORAGE_KEY),
				JSON.stringify(JSON.stringify(data))
			],
			true
		)
	var cfg := ConfigFile.new()
	cfg.set_value("appearance", "bg_path", bg_path)
	cfg.set_value("appearance", "bg_color", bg_color.to_html(false))
	cfg.set_value("appearance", "bg_brightness", bg_brightness)
	cfg.set_value("appearance", "bg_blur", bg_blur)
	cfg.set_value("appearance", "card_tilt_enabled", card_tilt_enabled)
	cfg.set_value("appearance", "supercard_palette", supercard_palette)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("general", "locale", norm_locale)
	cfg.save(APPEARANCE_CONFIG_PATH)

static func scan_background_files() -> Array[String]:
	var files: Array[String] = []
	var seen: Dictionary = {}

	if ResourceLoader.has_method("list_directory"):
		var listed: Variant = ResourceLoader.call("list_directory", BACKGROUNDS_DIR)
		if typeof(listed) == TYPE_PACKED_STRING_ARRAY or typeof(listed) == TYPE_ARRAY:
			for raw_entry in listed:
				_try_add_bg_file(str(raw_entry).get_file(), seen, files)

	var dir := DirAccess.open(BACKGROUNDS_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			if not dir.current_is_dir() and not entry.begins_with("."):
				_try_add_bg_file(entry, seen, files)
			entry = dir.get_next()
		dir.list_dir_end()

	files.sort()
	return files

static func _try_add_bg_file(raw_name: String, seen: Dictionary, out_files: Array[String]) -> void:
	var clean_name: String = raw_name.strip_edges()
	if clean_name == "" or clean_name.begins_with("."):
		return
	if clean_name.ends_with(".import"):
		clean_name = clean_name.left(clean_name.length() - 7)
	elif clean_name.ends_with(".remap"):
		clean_name = clean_name.left(clean_name.length() - 6)
	var ext: String = clean_name.get_extension().to_lower()
	if not (ext in BG_EXTENSIONS):
		return
	var full_path: String = BACKGROUNDS_DIR + "/" + clean_name
	if seen.has(full_path):
		return
	if ResourceLoader.exists(full_path):
		seen[full_path] = true
		out_files.append(clean_name)

class_name SessionPrefsStore
extends RefCounted

const CONFIG_PATH := "user://uno_relay.cfg"

static func generate_session_token() -> String:
	return "%08x%08x%08x" % [randi(), randi(), Time.get_ticks_usec() & 0xFFFFFFFF]

static func normalize_server_url(raw_url: String) -> String:
	var u: String = raw_url.strip_edges().replace(" ", "").replace("\r", "").replace("\n", "").replace("\t", "")
	if u == "":
		return ""
	if u.begins_with("http://"):
		u = "ws://" + u.substr(7)
	elif u.begins_with("https://"):
		u = "wss://" + u.substr(8)
	elif not u.begins_with("ws://") and not u.begins_with("wss://"):
		var has_non_tls_port: bool = u.contains(":") and not u.ends_with(":443") and not u.contains(":443/")
		if u.begins_with("localhost") or u.begins_with("127.") or u.begins_with("0.0.0.0") or u.begins_with("192.168.") or u.begins_with("10.") or u.begins_with("172.") or has_non_tls_port:
			u = "ws://" + u
		else:
			u = "wss://" + u
	if u.begins_with("ws://0.0.0.0"):
		u = u.replace("ws://0.0.0.0", "ws://localhost")
	elif u.begins_with("wss://0.0.0.0"):
		u = u.replace("wss://0.0.0.0", "wss://localhost")
	while u.ends_with("/"):
		u = u.left(u.length() - 1)
	return u

static func load_saved_config(relay: UnoNetworkRelay) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_url: String = str(cfg.get_value("network", "server_url", "")).strip_edges()
		if saved_url != "":
			relay.server_url = saved_url
		var saved_nick: String = str(cfg.get_value("player", "nickname", "")).strip_edges()
		if saved_nick != "":
			relay.my_nickname = saved_nick
		relay.offline_bot_count = clampi(int(cfg.get_value("offline", "bot_count", 1)), 1, 3)
		var saved_rs: Variant = cfg.get_value("offline", "room_settings", {})
		if typeof(saved_rs) == TYPE_DICTIONARY:
			var rs_dict: Dictionary = saved_rs
			if not rs_dict.is_empty():
				relay.room_settings = RoomSettings.from_dict(rs_dict)
		relay.session_token = str(cfg.get_value("session", "token", "")).strip_edges()
		relay.active_room_code = str(cfg.get_value("session", "active_room", "")).strip_edges().to_upper()
		relay.active_match_started = bool(cfg.get_value("session", "active_started", false))

static func save_config(relay: UnoNetworkRelay) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("network", "server_url", relay.server_url.strip_edges())
	cfg.set_value("player", "nickname", relay.my_nickname)
	cfg.set_value("offline", "bot_count", relay.offline_bot_count)
	cfg.set_value("offline", "room_settings", relay.room_settings.to_dict())
	cfg.set_value("session", "token", relay.session_token)
	cfg.set_value("session", "active_room", relay.active_room_code)
	cfg.set_value("session", "active_started", relay.active_match_started)
	cfg.save(CONFIG_PATH)

static func load_active_session(relay: UnoNetworkRelay) -> void:
	if OS.has_feature("web"):
		var web_tok_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_session_token') || ''", true)
		var web_tok: String = str(web_tok_var).strip_edges() if typeof(web_tok_var) == TYPE_STRING else ""
		if web_tok == "":
			web_tok = generate_session_token()
			JavaScriptBridge.eval("window.sessionStorage.setItem('uno_session_token', %s)" % JSON.stringify(web_tok), true)
		relay.session_token = web_tok

		var web_btok_var: Variant = JavaScriptBridge.eval("window.localStorage.getItem('uno_browser_token') || ''", true)
		var web_btok: String = str(web_btok_var).strip_edges() if typeof(web_btok_var) == TYPE_STRING else ""
		if web_btok == "":
			web_btok = generate_session_token()
			JavaScriptBridge.eval("window.localStorage.setItem('uno_browser_token', %s)" % JSON.stringify(web_btok), true)
		relay.browser_token = web_btok

		var web_room_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_active_room') || ''", true)
		var web_room: String = str(web_room_var).strip_edges().to_upper() if typeof(web_room_var) == TYPE_STRING else ""
		var web_started_var: Variant = JavaScriptBridge.eval("window.sessionStorage.getItem('uno_active_started') || ''", true)
		var web_started: String = str(web_started_var).strip_edges() if typeof(web_started_var) == TYPE_STRING else ""
		relay.active_room_code = web_room
		relay.active_match_started = (web_started == "1")
	else:
		if relay.session_token == "":
			relay.session_token = generate_session_token()
			save_config(relay)
		relay.browser_token = relay.session_token

static func save_active_session_to_storage(relay: UnoNetworkRelay) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"window.sessionStorage.setItem('uno_active_room', %s); window.sessionStorage.setItem('uno_active_started', %s);" % [
				JSON.stringify(relay.active_room_code),
				JSON.stringify("1" if relay.active_match_started else "0")
			],
			true
		)
	else:
		save_config(relay)

static func detect_web_params(relay: UnoNetworkRelay) -> void:
	if not OS.has_feature("web"):
		return
	var search_var: Variant = JavaScriptBridge.eval("window.location.search", true)
	if typeof(search_var) == TYPE_STRING:
		var search: String = str(search_var)
		if search != "":
			var query: String = search.trim_prefix("?")
			for pair in query.split("&"):
				var kv: PackedStringArray = pair.split("=", true, 1)
				if kv.size() == 2:
					var k: String = kv[0].uri_decode()
					var v: String = kv[1].uri_decode()
					if k == "room":
						relay.initial_room_code_from_url = v.strip_edges().to_upper()
					elif k == "ws" and v.strip_edges() != "":
						relay.server_url = normalize_server_url(v)
	var proto: String = str(JavaScriptBridge.eval("window.location.protocol", true))
	var host: String = str(JavaScriptBridge.eval("window.location.host", true))
	if relay.server_url == "ws://localhost:3000" and host != "" and not host.begins_with("localhost") and not host.begins_with("127.0.0.1"):
		if not host.contains("itch") and not host.contains("hwcdn"):
			var ws_proto: String = "wss://" if proto == "https:" else "ws://"
			relay.server_url = ws_proto + host

static func get_invite_link(room_code: String) -> String:
	if room_code == "":
		return ""
	if OS.has_feature("web"):
		var base: String = str(JavaScriptBridge.eval("window.location.origin + window.location.pathname", true))
		if base != "" and base != "null":
			return "%s?room=%s" % [base, room_code]
	return room_code

static func copy_text_to_clipboard(text: String) -> bool:
	if text == "":
		return false
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		var escaped: String = JSON.stringify(text)
		var js: String = """
		(function(val) {
			var copied = false;
			try {
				var ta = document.createElement('textarea');
				ta.value = val;
				ta.setAttribute('readonly', '');
				ta.style.position = 'fixed';
				ta.style.left = '-9999px';
				ta.style.top = '0';
				document.body.appendChild(ta);
				ta.focus();
				ta.select();
				copied = document.execCommand('copy');
				document.body.removeChild(ta);
			} catch (e) {}
			try {
				if (navigator.clipboard && navigator.clipboard.writeText) {
					navigator.clipboard.writeText(val).catch(function(){});
				}
			} catch (e) {}
			if (!copied) {
				window.prompt('Copy invite (Ctrl+C):', val);
			}
			return copied;
		})(%s)
		""" % escaped
		var res: Variant = JavaScriptBridge.eval(js, true)
		return bool(res)
	return true

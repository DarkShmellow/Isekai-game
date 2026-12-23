class_name Profile
# Local account, look and settings storage in user://another_world.cfg.
# Accounts live only on this device. There is no server and no email.

const PATH := "user://another_world.cfg"

static func _cfg() -> ConfigFile:
	var c := ConfigFile.new()
	c.load(PATH)
	return c

static func _hash(user: String, pw: String) -> String:
	return (user + ":" + pw).sha256_text()

static func check_name(user: String) -> String:
	if user.length() < 3 or user.length() > 16:
		return "Username must have 3 to 16 characters."
	for i in range(user.length()):
		var ch := user.unicode_at(i)
		var ok: bool = (ch >= 48 and ch <= 57) or (ch >= 65 and ch <= 90) or (ch >= 97 and ch <= 122) or ch == 95
		if not ok:
			return "Use only letters, numbers and _ in the username."
	return ""

static func create_account(user: String, pw: String) -> String:
	var err := check_name(user)
	if err != "":
		return err
	if pw.length() < 4:
		return "Password must have 4 or more characters."
	var c := _cfg()
	if str(c.get_value("users", user, "")) != "":
		return "That username is taken. Tap Log in."
	c.set_value("users", user, _hash(user, pw))
	c.save(PATH)
	return ""

static func login(user: String, pw: String) -> String:
	if user == "" or pw == "":
		return "Type a username and a password."
	var c := _cfg()
	var saved := str(c.get_value("users", user, ""))
	if saved == "":
		return "No account with that username. Tap Create account."
	if saved != _hash(user, pw):
		return "Wrong password. Try again."
	return ""

static func save_look(user: String, look: Dictionary) -> void:
	var c := _cfg()
	c.set_value("looks", user, JSON.stringify(look))
	c.save(PATH)

static func load_look(user: String) -> Dictionary:
	var c := _cfg()
	var s := str(c.get_value("looks", user, ""))
	if s == "":
		return {}
	var d = JSON.parse_string(s)
	if d is Dictionary:
		return d
	return {}

static func load_settings() -> Dictionary:
	var c := _cfg()
	return {
		"sensitivity": clampf(float(c.get_value("settings", "sensitivity", 1.0)), 0.4, 2.0),
		"show_buttons": bool(c.get_value("settings", "show_buttons", true)),
		"fullscreen": bool(c.get_value("settings", "fullscreen", false)),
	}

static func save_settings(d: Dictionary) -> void:
	var c := _cfg()
	c.set_value("settings", "sensitivity", clampf(float(d["sensitivity"]), 0.4, 2.0))
	c.set_value("settings", "show_buttons", bool(d["show_buttons"]))
	c.set_value("settings", "fullscreen", bool(d["fullscreen"]))
	c.save(PATH)

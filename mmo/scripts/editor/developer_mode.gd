class_name DeveloperMode
extends RefCounted
# Developer authorization for the in-game World Editor (Developer Mode).
# The game has no online account system, so the authorized developer account is kept
# in user://developer.cfg (section "developer", key "account"). The project owner
# account is authorized by default. Any other account is not authorized and gets no
# Developer Mode button.
# Extra accounts can be allowed in the same file with the key "extra_accounts" (Array).
# The game only checks the account name here; no password or network call is made.

const OWNER_ACCOUNT := "DarkShmellow"
const CONFIG_PATH := "user://developer.cfg"
const SECTION := "developer"

# The accounts that may open Developer Mode. The owner account is always in this list.
static func authorized_accounts(extra: Array = []) -> Array:
	var out: Array = [OWNER_ACCOUNT]
	for a in extra:
		var name := str(a).strip_edges()
		if name != "" and not out.has(name):
			out.append(name)
	return out

# True when this account name is on the authorized list (owner or an extra account).
static func is_account_authorized(account: String, extra: Array = []) -> bool:
	var key := account.strip_edges().to_lower()
	if key == "":
		return false
	for a in authorized_accounts(extra):
		if str(a).strip_edges().to_lower() == key:
			return true
	return false

static func _read_cfg(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(path)
	return cfg

# The account of this device. Defaults to the project owner account, so the owner
# device is authorized out of the box.
static func current_account(path: String = CONFIG_PATH) -> String:
	var cfg := _read_cfg(path)
	var acc := str(cfg.get_value(SECTION, "account", OWNER_ACCOUNT)).strip_edges()
	return OWNER_ACCOUNT if acc == "" else acc

static func extra_accounts(path: String = CONFIG_PATH) -> Array:
	var cfg := _read_cfg(path)
	var v = cfg.get_value(SECTION, "extra_accounts", [])
	return v if v is Array else []

# True when the current device account may use Developer Mode.
static func is_authorized(path: String = CONFIG_PATH) -> bool:
	return is_account_authorized(current_account(path), extra_accounts(path))

# Save the account name of this device (used to lock or unlock Developer Mode).
static func set_account(account: String, path: String = CONFIG_PATH) -> bool:
	var cfg := _read_cfg(path)
	cfg.set_value(SECTION, "account", account.strip_edges())
	return cfg.save(path) == OK

static func set_extra_accounts(accounts: Array, path: String = CONFIG_PATH) -> bool:
	var cfg := _read_cfg(path)
	cfg.set_value(SECTION, "extra_accounts", accounts)
	return cfg.save(path) == OK

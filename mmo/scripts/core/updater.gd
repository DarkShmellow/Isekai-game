extends Node
# In-game updater for Isekai MMO (autoload "Updater"), same idea as Another World.
# At start it reads mmo/version.json from GitHub. If a newer version is out, it downloads
# one small patch file (.pck), checks its hash, and loads it on the next start.
# With no internet the game starts normally and tries again later.
# A patch cannot change this file or boot.gd, because they are loaded before the patch.

const VERSION_URL := "https://raw.githubusercontent.com/DarkShmellow/Isekai-game/main/mmo/version.json"
const RAW_BASE := "https://raw.githubusercontent.com/DarkShmellow/Isekai-game/main/mmo/"
const UPDATE_DIR := "user://updates"
const STATE_PATH := "user://updater.cfg"
const RETRY_SECONDS := 120.0
# World City Update 001: the old fixed check timer is gone. No request has a fixed
# total time limit, so an update never stops just because a timer runs out before
# the user can start it. The patch download stops only when no new bytes arrive
# for STALL_SECONDS (a dead link), never because of a waiting period.
const STALL_SECONDS := 60.0
const BUILT_VERSION := 13  # version inside this APK. Bump it for every new full APK.

var local_version := BUILT_VERSION
var busy := false
var update_ready := false

var _http: HTTPRequest
var _stage := 0  # 0 = version.json, 1 = patch download
var _remote := {}
var _dest := ""
var _stall_got := 0
var _stall_secs := 0.0

var _layer: CanvasLayer
var _panel: PanelContainer
var _label: Label
var _bar: ProgressBar
var _btn: Button
var _retry: Timer

func _enter_tree() -> void:
	DirAccess.make_dir_recursive_absolute(UPDATE_DIR)
	_load_state()
	_apply_patch()
	_build_ui()

func _ready() -> void:
	_retry = Timer.new()
	_retry.one_shot = true
	_retry.wait_time = RETRY_SECONDS
	_retry.timeout.connect(_start_check)
	add_child(_retry)
	call_deferred("_start_check")

# ---------------- version state ----------------

func _load_state() -> void:
	var c := ConfigFile.new()
	if c.load(STATE_PATH) == OK:
		var applied := int(c.get_value("updater", "applied", 0))
		if applied > local_version:
			local_version = applied

func _save_state() -> void:
	var c := ConfigFile.new()
	c.set_value("updater", "applied", local_version)
	c.save(STATE_PATH)

func _pack_path(v: int) -> String:
	return "%s/v%d.pck" % [UPDATE_DIR, v]

# Load the newest saved patch before the main scene loads. If it is broken, go back to the old one.
func _apply_patch() -> void:
	var v := local_version
	while v > BUILT_VERSION:
		var p := _pack_path(v)
		if FileAccess.file_exists(p) and ProjectSettings.load_resource_pack(p, true):
			return
		v -= 1
	if v != local_version:
		local_version = v
		_save_state()

func _version_url() -> String:
	# Test hook: MMO_UPDATE_URL env var or user://update_test_url.txt (not used on a phone).
	var s := OS.get_environment("MMO_UPDATE_URL")
	if s == "" and FileAccess.file_exists("user://update_test_url.txt"):
		var f := FileAccess.open("user://update_test_url.txt", FileAccess.READ)
		if f != null:
			s = f.get_as_text().strip_edges()
	if s != "":
		return s
	return VERSION_URL

# ---------------- status panel ----------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 20
	add_child(_layer)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_left = -210
	_panel.offset_top = 16
	_panel.offset_right = 210
	_panel.offset_bottom = 150
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.16, 0.92)
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(2)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.visible = false
	_layer.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_panel.add_child(vb)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_label)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(380, 18)
	_bar.show_percentage = false
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.value = 0.0
	vb.add_child(_bar)
	_btn = Button.new()
	_btn.text = "Close game"
	_btn.focus_mode = Control.FOCUS_NONE
	_btn.custom_minimum_size = Vector2(0, 44)
	_btn.add_theme_font_size_override("font_size", 20)
	_btn.add_theme_color_override("font_color", Color.WHITE)
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(0.16, 0.42, 0.62, 0.95)
	bs.set_corner_radius_all(12)
	bs.set_border_width_all(2)
	bs.border_color = Color(1, 1, 1, 0.5)
	_btn.add_theme_stylebox_override("normal", bs)
	_btn.add_theme_stylebox_override("hover", bs)
	_btn.add_theme_stylebox_override("pressed", bs)
	_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	_btn.visible = false
	_btn.pressed.connect(_on_close_pressed)
	vb.add_child(_btn)

func _show_progress(text: String, bar_on: bool) -> void:
	_label.text = text
	_bar.visible = bar_on
	_btn.visible = not bar_on
	_panel.visible = true

func _hide_panel() -> void:
	_panel.visible = false

func _on_close_pressed() -> void:
	get_tree().quit()

# ---------------- check and download ----------------

func _start_check() -> void:
	if busy or update_ready or not is_inside_tree():
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.use_threads = true
		_http.request_completed.connect(_on_request_done)
		add_child(_http)
	# No fixed total time limit (World City Update 001): the old timer is removed.
	_http.timeout = 0.0
	busy = true
	_stage = 0
	var url := _version_url()
	var t := str(int(Time.get_unix_time_from_system()))
	url += ("&" if "?" in url else "?") + "t=" + t
	if _http.request(url, PackedStringArray(["Cache-Control: no-cache"])) != OK:
		_fail(false)

func _fail(retry_later: bool) -> void:
	busy = false
	_stage = 0
	if not update_ready:
		_hide_panel()
	if retry_later and _retry != null:
		_retry.start()

func _on_request_done(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not busy:
		return
	if _stage == 0:
		if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
			_fail(true)
			return
		var d = JSON.parse_string(body.get_string_from_utf8())
		if not (d is Dictionary):
			_fail(true)
			return
		_remote = d
		var ver := int(d.get("version", 0))
		var pck_path := str(d.get("pck", ""))
		if ver <= local_version or pck_path == "":
			_fail(false)
			return
		_dest = _pack_path(ver)
		var tmp := _dest + ".tmp"
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		var pck_url := pck_path
		if not pck_url.begins_with("http"):
			pck_url = RAW_BASE + pck_url
		pck_url += ("&" if "?" in pck_url else "?") + "t=" + str(int(Time.get_unix_time_from_system()))
		_stage = 1
		_stall_got = 0
		_stall_secs = 0.0
		# A patch can be big (tens of MB). A fixed total timeout would cut off slow
		# phones, so the patch request has no total limit; _process stops it only
		# when the download stalls (no new bytes for STALL_SECONDS).
		_http.timeout = 0.0
		_show_progress("Downloading update %d..." % ver, true)
		_bar.value = 0.0
		if _http.request(pck_url, PackedStringArray(["Cache-Control: no-cache"])) != OK:
			_fail(true)
		return
	# Stage 1: the patch file is in body.
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_fail(true)
		return
	var want_sha := str(_remote.get("pck_sha256", "")).to_lower()
	var want_size := int(_remote.get("pck_size", 0))
	if body.size() == 0 or (want_size > 0 and body.size() != want_size):
		_fail(true)
		return
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(body)
	var got_sha := ctx.finish().hex_encode()
	if want_sha == "" or got_sha != want_sha:
		_fail(true)
		return
	var tmp := _dest + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		_fail(true)
		return
	f.store_buffer(body)
	f.close()
	var dir := DirAccess.open(UPDATE_DIR)
	if dir == null:
		_fail(true)
		return
	var tmp_name := tmp.get_file()
	var dest_name := _dest.get_file()
	if FileAccess.file_exists(_dest):
		dir.remove(dest_name)
	if dir.rename(tmp_name, dest_name) != OK:
		_fail(true)
		return
	local_version = int(_remote.get("version", 0))
	_save_state()
	busy = false
	_stage = 0
	update_ready = true
	_show_progress("Update %d is ready.\nClose the game and open it again to use it." % local_version, false)

func _process(_dt: float) -> void:
	if not busy or _stage != 1 or _http == null:
		return
	var total := _http.get_body_size()
	var got := _http.get_downloaded_bytes()
	if got != _stall_got:
		_stall_got = got
		_stall_secs = 0.0
	else:
		_stall_secs += _dt
		if _stall_secs > STALL_SECONDS:
			_stall_secs = 0.0
			_http.cancel_request()
			_fail(true)
			return
	var ver := int(_remote.get("version", 0))
	if total > 0:
		_bar.value = clampf(float(got) / float(total), 0.0, 1.0)
		_label.text = "Downloading update %d... %d%%" % [ver, int(_bar.value * 100.0)]
	else:
		_label.text = "Downloading update %d... %d KB" % [ver, int(got / 1024)]

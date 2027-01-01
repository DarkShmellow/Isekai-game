class_name EditorObjectLibrary
extends RefCounted
# Stores the editable configuration (template) of every buildable object in the
# Developer Mode editor, so edited objects keep their properties and spawn again with
# the saved configuration. Saved as JSON in user://editor_objects.json.
# Nothing is loaded or written in tests that do not ask for it, except the default
# file path that WorldEditor uses.

const SAVE_PATH := "user://editor_objects.json"

var path := SAVE_PATH
var defaults: Dictionary = {}	# def_id -> default config
var templates: Dictionary = {}	# def_id -> current config (defaults + saved edits)

func _init(p_path := SAVE_PATH) -> void:
	path = p_path

func register_default(def_id: String, cfg: Dictionary) -> void:
	defaults[def_id] = EditorProps.copy_config(cfg)
	if not templates.has(def_id):
		templates[def_id] = EditorProps.copy_config(cfg)

func has(def_id: String) -> bool:
	return templates.has(def_id)

func default_config(def_id: String) -> Dictionary:
	if defaults.has(def_id):
		return EditorProps.copy_config(defaults[def_id])
	return {}

func get_config(def_id: String) -> Dictionary:
	if templates.has(def_id):
		return EditorProps.copy_config(templates[def_id])
	return default_config(def_id)

func set_config(def_id: String, cfg: Dictionary) -> void:
	var c := EditorProps.copy_config(cfg)
	c["def_id"] = def_id
	templates[def_id] = c

func reset_config(def_id: String) -> void:
	if defaults.has(def_id):
		templates[def_id] = EditorProps.copy_config(defaults[def_id])

func reset_all() -> void:
	for k in defaults.keys():
		templates[k] = EditorProps.copy_config(defaults[k])

# Load saved templates from disk. Saved values win over the defaults for known items.
func load_saved() -> int:
	var data := read_saved(path)
	var n := 0
	for k in data.keys():
		var did := str(k)
		if not templates.has(did) or not (data[k] is Dictionary):
			continue
		var merged := EditorProps.copy_config(defaults.get(did, {}))
		var saved: Dictionary = data[k]
		for sk in saved.keys():
			merged[str(sk)] = saved[sk]
		templates[did] = merged
		n += 1
	return n

# Write all current templates to disk. Returns true when the file was written.
func save() -> bool:
	return write_saved(path, templates)

static func read_saved(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var txt := FileAccess.get_file_as_string(p)
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		var d: Dictionary = parsed
		if d.has("templates") and d["templates"] is Dictionary:
			return d["templates"]
		return d
	return {}

static func write_saved(p: String, data: Dictionary) -> bool:
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"format": "isekai_editor_objects", "version": 1, "templates": data}, "  "))
	f.close()
	return true

# Reset only the saved file (used by tests).
static func clear_saved(p: String) -> void:
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

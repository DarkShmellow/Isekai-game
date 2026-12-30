class_name PlayerHealthBar
extends Control
# Player health display, drawn in code (no textures): a small bar with
# "HP current / maximum" under the settings button, and a clear DEFEATED message when
# health reaches zero. Listens to the Player's CombatHealth component.

const BAR_POS := Vector2(16.0, 78.0)
const BAR_SIZE := Vector2(250.0, 22.0)
const COLOR_BG := Color(0.05, 0.06, 0.10, 0.72)
const COLOR_EDGE := Color(1.0, 1.0, 1.0, 0.45)
const COLOR_HP := Color(0.86, 0.24, 0.26, 0.96)
const COLOR_HP_LOW := Color(0.95, 0.55, 0.20, 0.96)

var player: Player
var health: CombatHealth

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func bind(p_player: Player) -> void:
	player = p_player
	if player == null:
		return
	health = player.health
	if health != null:
		if not health.changed.is_connected(_on_changed):
			health.changed.connect(_on_changed)
	if not player.defeated.is_connected(_on_defeated):
		player.defeated.connect(_on_defeated)
	if not player.revived.is_connected(_on_revived):
		player.revived.connect(_on_revived)
	queue_redraw()

func bar_rect() -> Rect2:
	return Rect2(BAR_POS, BAR_SIZE)

func _on_changed(_current: float, _maximum: float) -> void:
	queue_redraw()

func _on_defeated() -> void:
	queue_redraw()

func _on_revived() -> void:
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var r := bar_rect()
	draw_rect(r, COLOR_BG, true)
	if health != null:
		var frac := health.frac()
		if frac > 0.0:
			draw_rect(Rect2(r.position, Vector2(r.size.x * frac, r.size.y)),
				COLOR_HP_LOW if frac <= 0.3 else COLOR_HP, true)
	draw_rect(r, COLOR_EDGE, false, 2.0)
	if font == null:
		return
	if health != null:
		var txt := "HP %d / %d" % [int(ceil(health.current)), int(round(health.max_health))]
		var tp := Vector2(r.position.x, r.position.y - 7.0)
		draw_string_outline(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, 4, Color(0, 0, 0, 0.8))
		draw_string(font, tp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1, 1, 1, 0.96))
	if player != null and player.is_defeated:
		var cx := size.x * 0.5
		var cy := size.y * 0.5
		draw_rect(Rect2(0.0, cy - 74.0, size.x, 148.0), Color(0, 0, 0, 0.45), true)
		draw_string_outline(font, Vector2(cx, cy - 6.0), "DEFEATED", HORIZONTAL_ALIGNMENT_CENTER, -1, 74, 10, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(cx, cy - 6.0), "DEFEATED", HORIZONTAL_ALIGNMENT_CENTER, -1, 74, Color(0.98, 0.30, 0.30, 1.0))
		draw_string_outline(font, Vector2(cx, cy + 42.0), "Your health reached zero.", HORIZONTAL_ALIGNMENT_CENTER, -1, 22, 6, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(cx, cy + 42.0), "Your health reached zero.", HORIZONTAL_ALIGNMENT_CENTER, -1, 22, Color(1, 1, 1, 0.94))

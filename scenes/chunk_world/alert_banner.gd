extends PanelContainer
## 主界面顶部居中的三级防线告警横幅：
## - tier 0：黑夜来袭 / 天亮散去提示（不覆盖活跃警报）
## - tier 1：一级警告（哨塔范围内设备受击 / 分领土城墙被击穿）
## - tier 2：二级警告（分基地受击或摧毁 / 哨塔范围内主领土城墙被击穿）
## - tier 3：三级警告（主基地正在遭受攻击）
## 同屏只保留最高优先级的当前有效警报，高阶过期后自动回落显示未过期的低阶警报。

class AlertSlot:
	var message: String = ""
	var remaining: float = 0.0
	var max_duration: float = 1.0


var _label: Label
var _style := StyleBoxFlat.new()
var _slots: Dictionary[int, AlertSlot] = {}
var _flash_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style.bg_color = Color(0.06, 0.08, 0.11, 0.92)
	_style.border_width_left = 1
	_style.border_width_top = 1
	_style.border_width_right = 1
	_style.border_width_bottom = 1
	_style.content_margin_left = 10.0
	_style.content_margin_right = 10.0
	_style.content_margin_top = 4.0
	_style.content_margin_bottom = 4.0
	_style.corner_radius_top_left = 2
	_style.corner_radius_top_right = 2
	_style.corner_radius_bottom_right = 2
	_style.corner_radius_bottom_left = 2
	_style.anti_aliasing = false
	add_theme_stylebox_override("panel", _style)

	_label = Label.new()
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.add_theme_font_size_override("font_size", 11)
	add_child(_label)
	hide()


## 推送一条指定等级（0~3）的告警，默认时长按警报等级递增。
func push_alert(tier: int, message: String) -> void:
	var clean := message.strip_edges()
	if clean.is_empty():
		return
	var clamped_tier := clampi(tier, 0, 3)
	var duration := 3.5
	if clamped_tier == 1:
		duration = 4.5
	elif clamped_tier == 2:
		duration = 5.5
	elif clamped_tier == 3:
		duration = 6.5
	var slot: AlertSlot = _slots.get(clamped_tier)
	if slot == null:
		slot = AlertSlot.new()
		_slots[clamped_tier] = slot
	slot.message = clean
	slot.remaining = duration
	slot.max_duration = duration
	_refresh_display()


func clear_alerts() -> void:
	_slots.clear()
	hide()


func advance(delta: float) -> void:
	if _slots.is_empty():
		return
	_flash_time += delta
	for tier: int in _slots.keys():
		var slot: AlertSlot = _slots[tier]
		slot.remaining -= delta
		if slot.remaining <= 0.0:
			_slots.erase(tier)
	_refresh_display()


func _refresh_display() -> void:
	var active_tier := -1
	for t in [3, 2, 1, 0]:
		if _slots.has(t):
			active_tier = t
			break
	if active_tier < 0:
		hide()
		return
	var slot: AlertSlot = _slots[active_tier]
	_label.text = slot.message
	var border := Color(0.55, 0.50, 0.82, 0.92)
	var text_col := Color(0.84, 0.84, 0.98, 1.0)
	var bg := Color(0.07, 0.08, 0.12, 0.92)
	if active_tier == 1:
		border = Color(0.96, 0.78, 0.24, 0.96)
		text_col = Color(1.0, 0.90, 0.48, 1.0)
		bg = Color(0.12, 0.10, 0.06, 0.94)
	elif active_tier == 2:
		border = Color(0.98, 0.45, 0.20, 0.98)
		text_col = Color(1.0, 0.68, 0.36, 1.0)
		bg = Color(0.14, 0.08, 0.06, 0.95)
	elif active_tier == 3:
		var pulse := 0.72 + 0.28 * absf(sin(_flash_time * 7.0))
		border = Color(1.0, 0.18, 0.22, pulse)
		text_col = Color(1.0, 0.42, 0.44, 1.0)
		bg = Color(0.18, 0.05, 0.06, 0.96)
	_style.bg_color = bg
	_style.border_color = border
	_label.add_theme_color_override("font_color", text_col)
	modulate.a = clampf(slot.remaining / 0.5, 0.0, 1.0) if slot.remaining < 0.5 else 1.0
	show()
